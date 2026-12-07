import Foundation

/// The last finished answer, kept so it can be read again: in memory only, for a quarter of an hour.
/// Only what was shown (its words and the sites it came from), never what made it: no command,
/// no button and no approval comes back with it, so reading it again can never do anything twice.
struct NusyRecall<Source> {
    /// The same quarter of an hour the recent conversation lasts (`NusyAIContext.life`).
    static var life: TimeInterval { 900 }

    struct Entry {
        let text: String
        let sources: [Source]
        /// When it was finished. Reading it again doesn't move this.
        let at: Date
        /// The presentation it came from, to take it back if it turns out to be a question.
        let token: UUID
    }
    enum Lookup { case ready(Entry), expired, none }

    private(set) var latest: Entry?
    private var replaced: Entry?

    /// A finished answer replaces the one before it. Empty text isn't an answer.
    mutating func concluded(_ text: String, sources: [Source], token: UUID, at now: Date) {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        replaced = latest
        latest = Entry(text: text, sources: sources, at: now, token: token)
    }

    /// The answer turned out to be waiting for a yes ("Move 12 files? Confirm"): it isn't a result,
    /// so the one before it comes back.
    mutating func withdraw(token: UUID) {
        guard latest?.token == token else { return }
        latest = replaced
        replaced = nil
    }

    func lookup(at now: Date) -> Lookup {
        guard let latest else { return .none }
        let age = now.timeIntervalSince(latest.at)
        return age >= 0 && age < Self.life ? .ready(latest) : .expired
    }

    func available(at now: Date) -> Bool {
        if case .ready = lookup(at: now) { return true }
        return false
    }

    mutating func clear() { latest = nil; replaced = nil }
}

/// "Mostra a última resposta", "show the last answer", "muestra la última respuesta": read locally, no AI.
/// "Repete" alone keeps meaning the music.
enum NusyRecallPhrase: Equatable {
    case show, hide

    private static let subjects = [
        "ultima resposta", "resposta anterior", "ultima coisa que voce disse", "ultima coisa que voce falou",
        "last answer", "last reply", "last response", "previous answer", "previous reply", "previous response",
        "ultima respuesta", "respuesta anterior", "ultima cosa que dijiste",
    ]
    /// The whole sentence, nothing more: "o que você disse sobre o clima?" is a new question.
    private static let whole: Set<String> = [
        "o que voce disse", "o que voce falou", "o que voce respondeu", "que voce disse",
        "what did you say", "what did you just say", "what was your answer", "what was that again",
        "que dijiste", "que has dicho", "que me dijiste", "que respondiste",
    ]
    private static let hideVerbs: Set<String> = [
        "fecha", "fechar", "feche", "esconde", "esconder", "esconda", "oculta", "ocultar", "tira", "some", "sumir",
        "close", "hide", "dismiss",
        "cierra", "cerrar", "cierre", "quita", "quitar",
    ]
    /// "Fechar resposta", "close the answer": only these, so "fecha o Spotify" stays what it was.
    private static let shortSubjects: Set<String> = ["resposta", "answer", "reply", "respuesta"]

    static func parse(_ said: String) -> NusyRecallPhrase? {
        let t = fold(said)
        guard !t.isEmpty, t.count <= 80 else { return nil }
        let words = t.split(separator: " ").map(String.init)
        let hides = words.first.map(hideVerbs.contains) ?? false
        if subjects.contains(where: { contains(t, $0) }) { return hides ? .hide : .show }
        if hides, words.count <= 4, words.dropFirst().contains(where: shortSubjects.contains) { return .hide }
        return whole.contains(t) ? .show : nil
    }

    /// Lowercase, no accents, no punctuation, single spaces.
    static func fold(_ s: String) -> String {
        let plain = s.folding(options: [.diacriticInsensitive, .caseInsensitive, .widthInsensitive], locale: Locale(identifier: "en_US_POSIX"))
        let kept = plain.unicodeScalars.map { CharacterSet.alphanumerics.contains($0) ? Character($0) : " " }
        return String(kept).split(separator: " ").joined(separator: " ")
    }

    private static func contains(_ text: String, _ phrase: String) -> Bool {
        (" " + text + " ").contains(" " + phrase + " ")
    }
}
