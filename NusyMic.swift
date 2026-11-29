import AVFoundation
import CoreAudio

/// The microphone alone, read straight from the audio device. AVAudioEngine also runs the speakers (and
/// all their processing) just to listen, which kept the Mac's audio service busy all the time.
final class NusyMic {
    private let queue = DispatchQueue(label: "io.github.notchuser.mic", qos: .userInitiated)
    private var device = AudioObjectID(0)        // main thread, like the rest without a note
    private var proc: AudioDeviceIOProcID?
    private let lock = NSLock()
    private var peak: Float = 0                  // guarded by lock
    private var lastAt = Date.distantPast        // guarded by lock
    private var listening: [(AudioObjectID, AudioObjectPropertySelector, AudioObjectPropertyListenerBlock)] = []
    /// About 43 ms at 48 kHz: four times fewer wake-ups than the usual 512. Measured: 4096 gains nothing more.
    private static let frames: UInt32 = 2048
    /// Another microphone, another rate, or it went away (main thread).
    var onChange: () -> Void = {}

    private static func address(_ s: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: s, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }
    private static func get<T>(_ o: AudioObjectID, _ s: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal, _ start: T) -> T? {
        var a = address(s, scope), value = start, size = UInt32(MemoryLayout<T>.size)
        return AudioObjectGetPropertyData(o, &a, 0, nil, &size, &value) == noErr ? value : nil
    }

    /// Main thread; the microphone must already be allowed. `sink` runs on its own queue.
    func start(_ sink: @escaping (AVAudioPCMBuffer) -> Void) -> Bool {
        stop()
        let system = AudioObjectID(kAudioObjectSystemObject)
        guard let d = Self.get(system, kAudioHardwarePropertyDefaultInputDevice, kAudioObjectPropertyScopeGlobal, AudioObjectID(0)), d != 0,
              let f = Self.get(d, kAudioDevicePropertyStreamFormat, kAudioObjectPropertyScopeInput, AudioStreamBasicDescription()),
              f.mSampleRate > 0, f.mChannelsPerFrame > 0, f.mFormatID == kAudioFormatLinearPCM,
              f.mFormatFlags & kAudioFormatFlagIsFloat != 0, f.mBitsPerChannel == 32,
              let mono = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: f.mSampleRate, channels: 1, interleaved: false) else { return false }
        // Only this app's own pace; other apps keep theirs.
        var a = Self.address(kAudioDevicePropertyBufferFrameSize), frames = Self.frames
        AudioObjectSetPropertyData(d, &a, 0, nil, UInt32(MemoryLayout<UInt32>.size), &frames)

        var id: AudioDeviceIOProcID?
        guard AudioDeviceCreateIOProcIDWithBlock(&id, d, queue, { [weak self] _, input, _, _, _ in
            let b = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: input))
            guard let self, let first = b.first, let data = first.mData, first.mNumberChannels > 0 else { return }
            let step = Int(first.mNumberChannels), n = Int(first.mDataByteSize) / 4 / step
            guard n > 0, let out = AVAudioPCMBuffer(pcmFormat: mono, frameCapacity: AVAudioFrameCount(n)), let to = out.floatChannelData?[0] else { return }
            out.frameLength = AVAudioFrameCount(n)
            let from = data.assumingMemoryBound(to: Float.self)
            if step == 1 { to.update(from: from, count: n) } else { for i in 0..<n { to[i] = from[i * step] } }
            var loudest: Float = 0
            for i in stride(from: 0, to: n, by: 4) { loudest = max(loudest, abs(to[i])) }
            self.lock.lock(); self.peak = max(self.peak, loudest); self.lastAt = Date(); self.lock.unlock()
            sink(out)
        }) == noErr, let id else { return false }
        lock.lock(); peak = 0; lastAt = Date(); lock.unlock()
        guard AudioDeviceStart(d, id) == noErr else { AudioDeviceDestroyIOProcID(d, id); return false }
        device = d; proc = id
        for (o, s) in [(system, kAudioHardwarePropertyDefaultInputDevice), (d, kAudioDevicePropertyNominalSampleRate), (d, kAudioDevicePropertyDeviceIsAlive)] {
            let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in if self?.proc != nil { self?.onChange() } }
            var l = Self.address(s)
            if AudioObjectAddPropertyListenerBlock(o, &l, .main, block) == noErr { listening.append((o, s, block)) }
        }
        return true
    }

    func stop() {
        for (o, s, block) in listening { var a = Self.address(s); AudioObjectRemovePropertyListenerBlock(o, &a, .main, block) }
        listening.removeAll()
        guard let id = proc else { return }
        proc = nil
        AudioDeviceStop(device, id)
        AudioDeviceDestroyIOProcID(device, id)
    }

    /// The loudest sample since the last time this was asked, and when audio last came.
    func level() -> (peak: Float, at: Date) {
        lock.lock(); defer { peak = 0; lock.unlock() }
        return (peak, lastAt)
    }
}
