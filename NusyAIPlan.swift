import Foundation

/// Where an answer came from.
struct NusySource: Equatable, Sendable {
    let host: String, url: URL
    init?(_ address: String) {
        guard let u = URL(string: address), u.scheme == "https" || u.scheme == "http", let h = u.host, !h.isEmpty else { return nil }
        url = u
        host = h.hasPrefix("www.") ? String(h.dropFirst(4)) : h
    }
    /// The first few, one per site.
    static func few(_ all: [NusySource]) -> [NusySource] {
        var seen = Set<String>()
        return Array(all.filter { seen.insert($0.host).inserted }.prefix(3))
    }
}

/// Model output is data. It never becomes an arbitrary command or executable code.
struct NusyAIPlan: Equatable, Sendable {
    enum Route: String, CaseIterable, Sendable {
        case reply, clarify, weatherToday, weatherTomorrow, weatherWeek, weatherWeekend, health, calculate
        case openApp, webSearch, youtubeSearch, spotifySearch, spotifyPlay
    }
    let route: Route
    let value: String
    var sources: [NusySource] = []
    init(route: Route, value: String) { self.route = route; self.value = value }
    private static let actionWords = #"\b(abrir|abra|abre|abram|iniciar|inicie|inicia|entrar|acesse|acessar|open|launch|pesquise|pesquisa|pesquisar|busque|busca|buscar|search|find|toca|toque|tocar|reproduza|reproduzir|reproduz|coloca|coloque|ponha|play|reproduce)\b"#
    private static let openingWords = #"\b(abrir|abra|abre|abram|iniciar|inicie|inicia|entrar|acesse|acessar|open|launch)\b"#
    private static func fold(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            .replacingOccurrences(of: #"[^\p{L}\p{N}]+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
    private static func permitsAction(_ text: String) -> Bool {
        guard text.range(of: #"\b(nao|not|never|nunca|nem|dont|don t|avoid|evite|evitar)\b"#, options: .regularExpression) == nil,
              text.range(of: #"^(como|how|por que|why|explique|explain)\b"#, options: .regularExpression) == nil,
              let action = text.range(of: actionWords, options: .regularExpression) else { return false }
        // Spanish "no abrir" negates a request. Portuguese "abrir ... no Mac" does not.
        return String(text[..<action.lowerBound]).range(of: #"\bno\b"#, options: .regularExpression) == nil &&
            text.range(of: #"\bno$|\bno lo hagas\b"#, options: .regularExpression) == nil
    }
    /// "Quanto é 12 vezes 8", but not "quanto é o dólar hoje".
    static func isArithmetic(_ text: String) -> Bool {
        let t = fold(text)
        guard t.range(of: #"\b(dolar|dolares|euro|euros|libra|bitcoin|ethereum|cotacao|preco|custa|salario|populacao|habitantes|dollar|dollars|price|reais)\b"#, options: .regularExpression) == nil else { return false }
        return t.range(of: #"\d|\b(um|dois|duas|tres|quatro|cinco|seis|sete|oito|nove|dez|onze|doze|treze|quatorze|catorze|quinze|dezesseis|dezessete|dezoito|dezenove|vinte|trinta|quarenta|cinquenta|sessenta|setenta|oitenta|noventa|cem|cento|mil|metade|dobro|raiz|vezes|one|two|three|four|five|six|seven|eight|nine|ten|times)\b"#, options: .regularExpression) != nil
    }
    /// Asked to open something, in so many words.
    static func asksToOpen(_ text: String) -> Bool { fold(text).range(of: openingWords, options: .regularExpression) != nil }
    static func appCandidates(for request: String, installed: [String]) -> [String] {
        let text = fold(request)
        guard permitsAction(text), text.range(of: openingWords, options: .regularExpression) != nil else { return [] }
        var seen = Set<String>()
        var result: [String] = []
        for name in installed where !name.isEmpty && name.count <= 80 && seen.insert(name).inserted {
            result.append(name)
            if result.count == 60 { break }
        }
        return result
    }
    static func checked(route: String, value: String) -> Self? {
        guard let kind = Route(rawValue: route), value.count <= 800,
              !value.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) && $0 != "\n" }) else { return nil }
        let text = value.trimmingCharacters(in: .whitespacesAndNewlines)
        switch kind {
        case .health, .spotifyPlay, .calculate: return Self(route: kind, value: "")
        case .weatherToday, .weatherTomorrow, .weatherWeek, .weatherWeekend:
            guard text.count <= 120 else { return nil }
        case .openApp:
            guard !text.isEmpty, text.count <= 80,
                  text.rangeOfCharacter(from: CharacterSet(charactersIn: "/\\;|&<>:.\n")) == nil else { return nil }
        case .webSearch, .youtubeSearch, .spotifySearch:
            guard !text.isEmpty, text.count <= 240 else { return nil }
        case .reply, .clarify: guard !text.isEmpty else { return nil }
        }
        return Self(route: kind, value: text)
    }

    func grounded(request: String, previous: [String]) -> Self? {
        func fold(_ text: String) -> String { Self.fold(text) }
        if route == .reply && fold(request).range(of: #"^(?:calcula|calcule|calcular|calculate|quanto (?:fica|da|e))\b"#, options: .regularExpression) != nil,
           Self.isArithmetic(request) {
            return Self(route: .calculate, value: "")
        }
        if [.weatherToday, .weatherTomorrow, .weatherWeek, .weatherWeekend].contains(route) {
            let city = fold(value)
            let requests = [request] + previous.map { $0.components(separatedBy: "\nNusy:").first ?? "" }
            let mentioned = !city.isEmpty && requests.contains { (" " + fold($0) + " ").contains(" " + city + " ") }
            // A missing city means the saved city, not the model's default location.
            return Self(route: route, value: mentioned ? value : "")
        }
        if [.openApp, .webSearch, .youtubeSearch, .spotifySearch, .spotifyPlay].contains(route) {
            let text = fold(request)
            guard Self.permitsAction(text) else { return nil }
        }
        return self
    }
}

enum NusyAIAvailability: String {
    case available, off, olderSystem, incompatible, notEnabled, downloading, unsupportedLanguage, needsKey
}

protocol NusyAIBackend {
    func availability(language: String) -> NusyAIAvailability
    func generate(_ input: String, language: String, context: [String], apps: [String], preference: String) async throws -> NusyAIPlan
}

struct NusyAIContext {
    /// A conversation, not a record: in memory only, and gone after a quarter of an hour without talking.
    static let life: TimeInterval = 900, most = 8
    private var turns: [(date: Date, text: String)] = []
    mutating func remember(_ input: String, at now: Date = Date()) {
        turns = live(now)
        turns.append((now, String(input.prefix(700))))
        turns = Array(turns.suffix(Self.most))
    }
    func recent(at now: Date = Date()) -> [String] {
        live(now).map(\.text)
    }
    /// Still the same conversation while the last thing said is recent: its beginning doesn't fall off midway.
    private func live(_ now: Date) -> [(date: Date, text: String)] {
        guard let last = turns.last?.date, now.timeIntervalSince(last) < Self.life else { return [] }
        return turns
    }
    mutating func clear() { turns.removeAll() }
}
