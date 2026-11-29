import Foundation

/// "Cria a rotina estudo: abre o Notion, toca lo-fi e timer de 25 minutos"; later, "modo estudo".
enum NusyRoutineIntent: Equatable {
    case create(name: String, steps: [String])
    case run(String), list, remove(String)

    static let maxSteps = 10, maxRoutines = 20
    static func fold(_ s: String) -> String {
        s.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil).lowercased()
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression).trimmingCharacters(in: CharacterSet(charactersIn: " .,!?:;\"'“”"))
    }
    private static func g(_ t: String, _ p: String) -> [String]? {
        guard let r = try? NSRegularExpression(pattern: p, options: [.caseInsensitive]), let m = r.firstMatch(in: t, range: NSRange(t.startIndex..., in: t)) else { return nil }
        return (1..<m.numberOfRanges).map { Range(m.range(at: $0), in: t).map { String(t[$0]) } ?? "" }
    }

    /// `names`: the ones that exist. Only those can be run, so "modo aleatório" keeps meaning the music's.
    static func parse(_ input: String, names: [String]) -> Self? {
        let t = input.precomposedStringWithCanonicalMapping.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression).trimmingCharacters(in: CharacterSet(charactersIn: " .!?"))
        guard !t.isEmpty, t.count <= 600 else { return nil }
        let word = "(?:rotina|routine|rutina|modo)"
        if let m = g(t, "^(?:cria|crie|criar|faz|faça|salva|salve|guarda|nova|create|make|crea)\\s+(?:a |o |uma |um |the |una )?(?:nova |novo |new )?" + word + #"\s+(?:chamad[ao] |de |do |da |called |llamad[ao] )?(.+?)(?:\s*:\s*|,?\s+(?:que|com|para|with|that|con)\s+|\s*,\s*|\s+[-–]\s+)(.+)$"#) {
            guard let name = name(m[0]) else { return nil }
            let steps = split(m[1])
            return steps.isEmpty ? nil : .create(name: name, steps: steps)
        }
        let f = fold(t)
        if ["minhas rotinas", "quais sao minhas rotinas", "quais sao as minhas rotinas", "mostra minhas rotinas", "lista minhas rotinas", "my routines", "mis rutinas"].contains(f) { return .list }
        func known(_ s: String) -> String? { names.first { fold($0) == fold(s) } }
        if let m = g(f, "^(?:apaga|apagar|exclui|excluir|remove|remover|deleta|delete|borra) (?:a |o |the |la )?" + word + " (?:de |do |da )?(.+)$"), let n = known(m[0]) { return .remove(n) }
        if let m = g(f, "^(?:(?:ativa|ativar|liga|ligar|inicia|iniciar|comeca|comecar|entra(?: em| no)?|entrar no|roda|rodar|executa|start|run|activa) )?(?:a |o |the |la )?" + word + " (?:de |do |da |of )?(.+)$") ?? g(f, "^(?:hora|time) (?:de|do|da|for|to) (.+)$"), let n = known(m[0]) { return .run(n) }
        // English puts it after: "study mode".
        if let m = g(f, "^(?:start |run )?(.+) (?:mode|routine)$"), let n = known(m[0]) { return .run(n) }
        return nil
    }
    static func name(_ raw: String) -> String? {
        let n = raw.trimmingCharacters(in: CharacterSet(charactersIn: " ,.;:\"'“”"))
        return n.isEmpty || n.count > 40 || n.split(separator: " ").count > 4 ? nil : n
    }
    /// One step per comma; "e" only separates when what follows is something to do ("rock e pop" stays together).
    static func split(_ text: String) -> [String] {
        let verb = "(?:abre|abra|abrir|toca|toque|tocar|timer|liga|ligue|ativa|ative|pausa|pause|fecha|feche|volume|aumenta|abaixa|inicia|inicie|começa|comeca|coloca|coloque|põe|poe|bota|mantém|mantem|manter|bloqueia|roda|pesquisa|me lembra|modo|curte|curtir|me diz|me fala|me mostra|qual|que horas|quanto|vai chover|previs[aã]o|como (?:est[aá]|t[aá]|vai)|open|play|start|close|pause|set|abre|cierra|pon)"
        return text.replacingOccurrences(of: #"\s*(?:[,;\n]\s*(?:e |and |y )?(?:depois |então |entao |then |luego )?|\s(?:e |and |y )?(?:depois|then|luego)\s)\s*"#, with: "\u{1}", options: [.regularExpression, .caseInsensitive])
            .replacingOccurrences(of: #"\s+(?:e|and|y)\s+(?=\#(verb)\b)"#, with: "\u{1}", options: [.regularExpression, .caseInsensitive])
            .split(separator: "\u{1}").map { $0.trimmingCharacters(in: CharacterSet(charactersIn: " .,;")) }.filter { !$0.isEmpty }.prefix(maxSteps).map { String($0.prefix(160)) }
    }
}
