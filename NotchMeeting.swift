import Foundation

/// The video call behind a calendar event: the first Meet, Zoom, Teams, Webex or FaceTime link found in its
/// URL, location or notes. Read only to offer "Join"; nothing is kept or sent.
/// Anyone can send an invitation, so only https pages of these services count: never an app's own scheme.
enum MeetingLink {
    private static let patterns = [
        #"https://meet\.google\.com/[a-z]{3,4}-[a-z]{4}-[a-z]{3,4}"#,
        #"https://(?:[a-z0-9-]+\.)?zoom\.us/(?:j|my|w)/[A-Za-z0-9.?=&_-]+"#,
        #"https://teams\.(?:microsoft|live)\.com/(?:l/meetup-join|meet)/[^\s<>"]+"#,
        #"https://[a-z0-9-]+\.webex\.com/[^\s<>"]+"#,
        #"https://facetime\.apple\.com/join[^\s<>"]+"#,
    ]
    private static let regex = try! NSRegularExpression(pattern: patterns.joined(separator: "|"), options: [.caseInsensitive])

    static func find(in fields: [String?]) -> URL? {
        for case let text? in fields where !text.isEmpty {
            let range = NSRange(text.startIndex..., in: text)
            guard let m = regex.firstMatch(in: text, range: range), let r = Range(m.range, in: text) else { continue }
            // A link that ends a sentence keeps its punctuation out.
            let link = String(text[r]).trimmingCharacters(in: CharacterSet(charactersIn: ".,;:)]>'\""))
            if let url = URL(string: link), trusted(url) { return url }
        }
        return nil
    }

    /// Asked again right before opening: https, no name or port slipped in, and one of the services' own hosts.
    static func trusted(_ url: URL) -> Bool {
        guard url.scheme?.lowercased() == "https", url.user == nil, url.password == nil, url.port == nil,
              let host = url.host?.lowercased() else { return false }
        return ["meet.google.com", "zoom.us", "teams.microsoft.com", "teams.live.com", "facetime.apple.com"].contains(host)
            || host.hasSuffix(".zoom.us") || host.hasSuffix(".webex.com")
    }

    /// Which call "join" means: not over yet, and already on or about to be; of those, the one whose start is nearest.
    /// `invited` are invitations not answered yet. Anyone can send one, so it never goes ahead of a call that is yours.
    static func pick(_ calls: [(start: Date, end: Date)], invited: Set<Int> = [], now: Date) -> Int? {
        let on = calls.indices.filter { calls[$0].end > now && calls[$0].start <= now.addingTimeInterval(15 * 60) }
        let yours = on.filter { !invited.contains($0) }
        return (yours.isEmpty ? on : yours)
            .min { abs(calls[$0].start.timeIntervalSince(now)) < abs(calls[$1].start.timeIntervalSince(now)) }
    }

    /// Whole minutes left until the start, rounded up so "1 min" means it is about to begin; nil once it has.
    static func minutesLeft(until start: Date, now: Date) -> Int? {
        let s = start.timeIntervalSince(now)
        return s > 0 ? Int((s / 60).rounded(.up)) : nil
    }
}
