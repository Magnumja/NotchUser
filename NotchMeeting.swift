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

    /// Words written by whoever sent the invitation, kept to one line of their own: no line breaks, nothing
    /// invisible and nothing that turns the text around, so they can't pass for the lines the app writes.
    static func plain(_ text: String, max: Int) -> String {
        let kept = text.unicodeScalars.map { u -> Character in
            // Blank letters (Hangul fillers, empty Braille) count as invisible; an emoji's own selector stays.
            if u.value == 0x2800 || (u.properties.isDefaultIgnorableCodePoint && u.value != 0xFE0F) { return " " }
            // The app puts the title in quotes: it can't close them itself.
            if "\"“”„‟«»".unicodeScalars.contains(u) { return "'" }
            switch u.properties.generalCategory {
            case .control, .format, .lineSeparator, .paragraphSeparator, .privateUse, .surrogate, .unassigned: return " "
            default: return Character(u)
            }
        }
        let line = String(kept).split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return line.count > max ? String(line.prefix(max)) + "…" : line
    }

    /// Who an invitation is from: the address and only that, since a name is whatever the sender typed. nil when
    /// there is none. The domain is never cut, and an address dressed up to look like another shows just its domain.
    static func sender(_ url: URL) -> String? {
        let raw = url.absoluteString
        guard raw.lowercased().hasPrefix("mailto:") else { return nil }
        let coded = raw.dropFirst(7).prefix { $0 != "?" }
        guard let address = String(coded).removingPercentEncoding, let at = address.lastIndex(of: "@") else { return nil }
        let name = address[..<at], domain = String(address[address.index(after: at)...])
        guard !domain.isEmpty, domain.unicodeScalars.allSatisfy({ $0.isASCII && CharacterSet.alphanumerics.contains($0) || $0 == "." || $0 == "-" }) else { return nil }
        let simple = !name.isEmpty && name.unicodeScalars.allSatisfy { $0.isASCII && (CharacterSet.alphanumerics.contains($0) || "._%+-".unicodeScalars.contains($0)) }
        guard simple else { return "…@" + domain }
        return (name.count > 30 ? name.prefix(30) + "…" : name) + "@" + domain
    }

    /// Whole minutes left until the start, rounded up so "1 min" means it is about to begin; nil once it has.
    static func minutesLeft(until start: Date, now: Date) -> Int? {
        let s = start.timeIntervalSince(now)
        return s > 0 ? Int((s / 60).rounded(.up)) : nil
    }
}
