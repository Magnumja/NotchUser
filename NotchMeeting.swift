import Foundation

/// The video call behind a calendar event: the first Meet, Zoom, Teams, Webex or FaceTime link found in its
/// URL, location or notes. Read only to offer "Join"; nothing is kept or sent.
enum MeetingLink {
    private static let patterns = [
        #"https://meet\.google\.com/[a-z]{3,4}-[a-z]{4}-[a-z]{3,4}"#,
        #"https://(?:[a-z0-9-]+\.)?zoom\.us/(?:j|my|w)/[A-Za-z0-9.?=&_-]+"#,
        #"zoommtg://[^\s<>"]+"#,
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
            if let url = URL(string: link) { return url }
        }
        return nil
    }

    /// Whole minutes left until the start, rounded up so "1 min" means it is about to begin; nil once it has.
    static func minutesLeft(until start: Date, now: Date) -> Int? {
        let s = start.timeIntervalSince(now)
        return s > 0 ? Int((s / 60).rounded(.up)) : nil
    }
}
