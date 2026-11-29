import AVFoundation

/// Native format conversion, owned by a worker queue. No speech gating or nonlinear gain.
final class NusyAudioPreprocessor {
    static let format = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 16000, channels: 1, interleaved: false)!
    private let converter: AVAudioConverter
    private let input: AVAudioFormat
    init?(input: AVAudioFormat) {
        guard input.sampleRate > 0, input.channelCount > 0,
              let converter = AVAudioConverter(from: input, to: Self.format) else { return nil }
        self.input = input; self.converter = converter
    }
    func reset() { converter.reset() }
    func process(_ buffer: AVAudioPCMBuffer) -> AVAudioPCMBuffer? {
        guard buffer.format == input else { return nil }
        let capacity = AVAudioFrameCount(ceil(Double(buffer.frameLength) * 16000 / input.sampleRate)) + 64
        guard let output = AVAudioPCMBuffer(pcmFormat: Self.format, frameCapacity: capacity) else { return nil }
        var supplied = false, error: NSError?
        let result = converter.convert(to: output, error: &error) { _, status in
            if supplied { status.pointee = .noDataNow; return nil }
            supplied = true; status.pointee = .haveData; return buffer
        }
        return result == .error || error != nil || output.frameLength == 0 ? nil : output
    }
}
