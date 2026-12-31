import Foundation

/// The timer and the volume, asked for in a whole sentence: "timer de 5 minutos", "abaixa o volume para 30".
/// Only reads the words, already folded (no accents, lower case).
enum NusyDeviceIntent: Equatable {
    /// The length, in words a duration can be read from ("1 hora e 30 min").
    case start(String)
    case cancel, left
    case volume(Int)

    private static let noun = "(?:timer|temporizador|cronometro)"
    private static let numbers = ["um": 1, "uma": 1, "one": 1, "an": 1, "un": 1, "una": 1, "dois": 2, "duas": 2, "two": 2, "dos": 2, "tres": 3, "three": 3, "quatro": 4, "four": 4, "cuatro": 4,
                                  "cinco": 5, "five": 5, "seis": 6, "six": 6, "sete": 7, "seven": 7, "siete": 7, "oito": 8, "eight": 8, "ocho": 8, "nove": 9, "nine": 9, "nueve": 9,
                                  "dez": 10, "ten": 10, "diez": 10, "quinze": 15, "fifteen": 15, "quince": 15, "vinte": 20, "twenty": 20, "veinte": 20,
                                  "trinta": 30, "thirty": 30, "treinta": 30, "quarenta": 40, "forty": 40, "cuarenta": 40, "cinquenta": 50, "fifty": 50, "cincuenta": 50]

    private static func match(_ t: String, _ p: String) -> [String]? {
        guard let r = try? NSRegularExpression(pattern: p), let m = r.firstMatch(in: t, range: NSRange(t.startIndex..., in: t)) else { return nil }
        return (0..<m.numberOfRanges).map { Range(m.range(at: $0), in: t).map { String(t[$0]) } ?? "" }
    }

    static func parse(_ folded: String) -> Self? {
        let t = folded.trimmingCharacters(in: CharacterSet(charactersIn: " .!?,"))
        if match(t, #"^(?:quanto(?: tempo)? falta|cuanto(?: tiempo)? falta|how (?:much|long)(?: time)?(?: is)? left) (?:pro|para o|pra o|no|do|para el|en el|al|on the|on my) "# + noun + "(?: acabar| terminar)?$") != nil { return .left }
        if match(t, #"^(?:cancela|cancelar|cancele|para|parar|pare|desliga|desligar|encerra|tira|stop|cancel|turn off|quita|deten) (?:o |meu |the |my |el )?"# + noun + "$") != nil { return .cancel }
        let ask = #"^(?:(?:coloca|coloque|poe|bota|bote|cria|crie|faz|faca|inicia|inicie|comeca|liga|ativa|set|start|pon)\s+)?(?:(?:um|o|an?|the|un|el)\s+)?"#
        let length = match(t, ask + noun + #"\s+(?:(?:de|para|pra|por|for|of|to)\s+)?(.+)$"#)?[1]
            ?? match(t, ask + #"(\d{1,3})[ -](minute|hour|second)s? timer$"#).map { $0[1] + " " + $0[2] }
        if let length, let clean = amount(length) { return .start(clean) }

        let level = #"^(?:(?:turn|bring) (?:the )?volume (?:up|down) to |(?:(?:aumenta|aumentar|abaixa|abaixar|diminui|sobe|coloca|coloque|bota|bote|poe|deixa|ajusta|muda|set|turn|put|sube|baja|pon)\s+)?(?:o |the |el )?(?:volume|volumen)\s+(?:(?:em|para|pra|ate|to|at|no|en|al|a)\s+)?)"#
        if let m = match(t, level + #"(\d{1,3})\s*(?:%|por cento|percent|por ciento)?$"#), let n = Int(m[1]), n <= 100 { return .volume(n) }
        if let m = match(t, level + #"(?:o )?(maximo|max|minimo|min)$"#) { return .volume(m[1].hasPrefix("ma") ? 100 : 0) }
        return nil
    }

    /// How long to keep the Mac awake: "por uma hora", "até as 18h". Nil when it isn't said in a way that's understood.
    static func awake(_ folded: String, now: Date = Date(), calendar c: Calendar = .current, length: (String) -> TimeInterval?) -> TimeInterval? {
        let t = folded.trimmingCharacters(in: CharacterSet(charactersIn: " .!?,"))
        if let m = match(t, #"^(?:ate|until|till|hasta) (?:as |a las |la )?(\d{1,2})(?:\s*(?:h|:|horas?)\s*(\d{2})?)?(?:\s*(am|pm))?$"#), var h = Int(m[1]), h < 24, m[3].isEmpty || (1...12).contains(h), let mi = Int(m[2].isEmpty ? "0" : m[2]), mi < 60 {
            if !m[3].isEmpty { h = h % 12 + (m[3] == "pm" ? 12 : 0) }
            return c.nextDate(after: now, matching: DateComponents(hour: h, minute: mi), matchingPolicy: .nextTime)?.timeIntervalSince(now)
        }
        return amount(t.replacingOccurrences(of: #"^(?:por|for|durante) "#, with: "", options: .regularExpression)).flatMap(length)
    }

    /// "cinco minutos" → "5 minutos", "uma hora e meia" → "1 hora e 30 min". Nil when it isn't a length of time.
    private static func amount(_ s: String) -> String? {
        var t = s.replacingOccurrences(of: #"^(?:meia hora|half an hour|media hora)$"#, with: "30 min", options: .regularExpression)
        t = t.replacingOccurrences(of: #"(horas?|hours?|h) (?:e|y|and) (?:meia|media|a half)$"#, with: "$1 e 30 min", options: .regularExpression)
        t = t.replacingOccurrences(of: #"(minutos?|minutes?|min) (?:e|y|and) (?:meio|medio|a half)$"#, with: "$1 e 30 segundos", options: .regularExpression)
        t = t.split(separator: " ").map { w in numbers[String(w)].map(String.init) ?? String(w) }.joined(separator: " ")
        let one = #"\d{1,4}\s*(?:h(?:oras?|ours?|rs?)?|m(?:in(?:ut[eo]s?|s)?)?|s(?:eg(?:undos?)?|ec(?:onds?|s)?)?)"#
        let whole = "^(?:" + one + #"(?:\s*(?:(?:e|y|and)\s+)?(?:"# + one + #"|\d{1,2}))*|\d{1,4}(?::\d{2})?)$"#
        return t.range(of: whole, options: .regularExpression) == nil ? nil : t
    }
}
