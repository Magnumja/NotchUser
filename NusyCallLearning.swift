import Foundation

/// Learns, on this Mac only, how the recognizer writes the person's own "Ei, Nusy" when it misses it: a short
/// "Ei, …" that wasn't taken for the name, and right after it the name heard properly. Seen twice like that,
/// the way it was written becomes one more taught form (listed, and removable, in Settings).
struct NusyCallLearning {
    struct Guess: Codable, Equatable { var times: Int; var last: Date }
    private(set) var guesses: [String: Guess] = [:]
    private var missed: (form: String, at: Date)?
    /// Twice, on different occasions, before it counts.
    static let needed = 2
    static let window: TimeInterval = 10, forget: TimeInterval = 14 * 86400

    init(guesses: [String: Guess] = [:]) { self.guesses = guesses }

    private static func fold(_ s: String) -> String {
        s.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil).lowercased()
    }
    /// What could have been the name: after a greeting, one or two words, and nothing else said.
    static func guess(_ text: String, known: Set<String>, everyday: Set<String>) -> String? {
        let words = fold(text).split { !$0.isLetter && !$0.isNumber }.map(String.init)
        guard words.count >= 2, words.count <= 3, ["ei", "hey", "hei", "ey", "oi"].contains(words[0]) else { return nil }
        let rest = Array(words.dropFirst())
        guard rest.allSatisfy({ $0.count >= 2 && $0.allSatisfy(\.isLetter) }), rest.joined().count >= 3 else { return nil }
        let form = rest.joined(separator: " ")
        // Never a word that's said all the time, nor what's already understood as the name.
        guard !known.contains(form), !rest.contains(where: everyday.contains),
              !["voce", "tu", "ai", "la", "aqui", "cara", "mano", "amor", "gente", "pessoal", "galera", "mae", "pai", "siri", "alexa", "google"].contains(form) else { return nil }
        return form
    }

    /// A sentence ended without the name in it.
    mutating func missed(_ form: String?, at now: Date) { missed = form.map { ($0, now) } }

    /// The name was heard. Returns a form to learn, once it has been seen enough.
    mutating func called(at now: Date) -> String? {
        guesses = guesses.filter { now.timeIntervalSince($0.value.last) < Self.forget }
        defer { missed = nil }
        guard let m = missed, now.timeIntervalSince(m.at) <= Self.window, now >= m.at else { return nil }
        var g = guesses[m.form] ?? Guess(times: 0, last: .distantPast)
        // The same occasion repeated in a few seconds counts once.
        if now.timeIntervalSince(g.last) > 60 { g.times += 1 }
        g.last = now
        guesses[m.form] = g
        guard g.times >= Self.needed else { return nil }
        guesses[m.form] = nil
        return m.form
    }
}
