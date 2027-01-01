import Foundation
import CoreGraphics

/// How the music player is laid out in the open notch. Independent of the style (the material) and the
/// backdrop (what's behind it): the same Studio works in Basic, Elevated and Glass.
enum PlayerLayout: String, CaseIterable, Identifiable {
    /// The cover beside the title, a wave for progress, compact controls. The default.
    case studio
    /// A wide picture made from the cover, a big title, the play button on a disc.
    case cinematic
    /// The player as it was before these two.
    case classic

    var id: String { rawValue }
    static let fallback: PlayerLayout = .studio
    static let key = "playerLayout"

    /// What was stored, or Studio when nothing (or something unknown) was.
    static func stored(_ raw: String?) -> PlayerLayout {
        raw.flatMap(PlayerLayout.init(rawValue:)) ?? fallback
    }

    /// Height of the music section in the open notch: the panel, the pages and the hover zones all read it.
    var mediaHeight: CGFloat {
        switch self {
        case .classic: return 124
        case .studio: return 122
        case .cinematic: return 142
        }
    }
    /// Studio's cover: as tall as the column beside it.
    static let studioCover: CGFloat = 104
}

/// Times under the player. Over an hour they show the hours; an unknown length shows dashes, not "0:00".
enum PlayerClock {
    static func label(_ seconds: Double) -> String {
        guard seconds.isFinite else { return "--:--" }
        let t = max(0, Int(seconds.rounded(.down)))
        if t >= 3600 { return String(format: "%d:%02d:%02d", t / 3600, t % 3600 / 60, t % 60) }
        return String(format: "%d:%02d", t / 60, t % 60)
    }
    static func remaining(position: Double, duration: Double) -> String {
        guard duration > 0, duration.isFinite else { return "--:--" }
        return "-" + label(max(duration - position, 0))
    }
    /// 0...1 of the way through; 0 when the length isn't known.
    static func fraction(position: Double, duration: Double) -> Double {
        guard duration > 0, duration.isFinite, position.isFinite else { return 0 }
        return min(max(position / duration, 0), 1)
    }
    /// What VoiceOver reads: "2:12 of 6:21".
    static func spoken(position: Double, duration: Double, of: String) -> String {
        duration > 0 ? "\(label(position)) \(of) \(label(duration))" : label(position)
    }
}

/// Studio's progress bars. Not the song's real loudness (no app hands that over, and NotchUser doesn't
/// listen to the audio): a fixed pattern drawn from the song's name, the same every time it plays.
enum WaveBars {
    static let bar: CGFloat = 2.4
    static let gap: CGFloat = 2.3

    /// As many as fit, between 40 and 70.
    static func count(for width: CGFloat) -> Int {
        guard width.isFinite, width > 0 else { return 40 }
        return min(70, max(40, Int((width + gap) / (bar + gap))))
    }

    /// FNV-1a over the bytes: stable between launches (Swift's hashValue isn't).
    static func seed(_ s: String) -> UInt64 {
        var h: UInt64 = 0xcbf29ce484222325
        for b in s.utf8 { h ^= UInt64(b); h = h &* 0x100000001b3 }
        return h
    }

    private static var cached: (key: String, heights: [CGFloat])?
    /// Heights from 0.18 to 1, built once per song and width (kept for the last one asked).
    static func heights(for track: String, count: Int) -> [CGFloat] {
        let key = "\(count)|" + track
        if let c = cached, c.key == key { return c.heights }
        let h = heights(seed: seed(track), count: count)
        cached = (key, h)
        return h
    }

    static func heights(seed: UInt64, count: Int) -> [CGFloat] {
        guard count > 0 else { return [] }
        var x = seed == 0 ? 0x9e3779b97f4a7c15 : seed
        func next() -> Double {
            x ^= x << 13; x ^= x >> 7; x ^= x << 17
            return Double(x % 10_000) / 10_000
        }
        // A slow swell (verses and choruses) under quick variation, then softened with its neighbours.
        let phase = next() * .pi * 2, slow = 1.6 + next() * 1.8
        let raw = (0..<count).map { i -> Double in
            let t = Double(i) / Double(max(1, count - 1))
            let swell = 0.55 + 0.3 * sin(phase + t * .pi * slow)
            return swell * (0.45 + 0.75 * next())
        }
        return raw.indices.map { i in
            let a = raw[max(0, i - 1)], b = raw[i], c = raw[min(count - 1, i + 1)]
            return CGFloat(min(1, max(0.18, (a + 2 * b + c) / 4)))
        }
    }

    /// Where along the bars a point falls, 0...1.
    static func fraction(x: CGFloat, width: CGFloat) -> Double {
        guard width > 0, x.isFinite else { return 0 }
        return Double(min(max(x / width, 0), 1))
    }
}

/// What the preview in Settings plays when nothing is: made up, never sent to a real player.
enum DemoTrack {
    static let title = "Notch Sessions"
    static let artist = "NotchUser"
    static let duration: Double = 251
    static let position: Double = 132
    /// How long the preview stays open.
    static let seconds: Double = 3.5
}

/// Which cover is on screen. Spotify takes its cover away and sends the very same one again at every pause
/// and play: the same picture must not fade in a second time, and only one that stays away is let go.
struct CoverKeeper {
    private var shown: String?
    private var wait = 0
    private var waiting = false
    /// No cover right now. The number is for asking, a moment later, whether that lasted.
    mutating func gone() -> Int { wait += 1; waiting = true; return wait }
    /// A cover came (told by its bytes): true when it isn't the one already there.
    mutating func arrived(_ bytes: String) -> Bool {
        waiting = false
        guard bytes != shown else { return false }
        shown = bytes
        return true
    }
    /// True if none came since: the old one goes.
    mutating func expired(_ n: Int) -> Bool {
        guard waiting, n == wait else { return false }
        waiting = false; shown = nil
        return true
    }
}
