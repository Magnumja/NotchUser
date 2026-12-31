import Foundation

/// Reminders and the calendar, from what was said. Only reading the words here: nothing of the calendar itself.
enum NusyAgendaIntent: Equatable {
    /// A moment: with an hour, or a whole day. `ends` only when an end was said ("das 15h às 16h").
    struct When: Equatable { var date: Date; var hasTime: Bool; var repeats: Repeat? = nil; var ends: Date? = nil }
    /// "Todo dia", "toda segunda", "a cada 2 semanas".
    enum Repeat: Equatable { case days(Int), weeks(Int), months(Int), workdays }
    case remind(String, When?)
    /// "Lembra de comprar pão": could be a question ("do you remember…?"), so it's asked before a reminder is made.
    case confirmRemind(String, When?)
    case event(String, When)
    /// What's on, from one moment to another; `name` is the day as it was asked ("", for the next thing only).
    case agenda(from: Date, to: Date)
    case next
    case reminders
    /// "Marca comprar pão como feito": a reminder of macOS's, found by its name, checked off.
    case complete(String)
    /// "Entra na reunião": the call that is on, or about to start.
    case join
    /// "Cancela a reunião de amanhã", "adia a reunião para as 16h" (no `Move`: it wasn't said to when).
    case cancelEvent(Which)
    case moveEvent(Which, Move?)
    /// Every few hours or minutes: macOS's reminders don't do that, and a wrong one would be worse than none.
    case tooOften

    private static func fold(_ s: String) -> String {
        s.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil).lowercased()
    }
    private static func matches(_ t: String, _ p: String) -> [String]? {
        guard let r = try? NSRegularExpression(pattern: p), let m = r.firstMatch(in: t, range: NSRange(t.startIndex..., in: t)) else { return nil }
        return (0..<m.numberOfRanges).map { Range(m.range(at: $0), in: t).map { String(t[$0]) } ?? "" }
    }

    static func parse(_ input: String, now: Date = Date(), calendar: Calendar = .current) -> Self? {
        // One letter for one letter, so what's found in the folded words can be cut from the real ones.
        let text = input.precomposedStringWithCanonicalMapping.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: " .!?,"))
        let t = fold(text)
        guard !t.isEmpty, t.count == text.count, t.count <= 300 else { return nil }
        if matches(t, #"^(?:(?:me )?(?:mostra|mostre|lista|liste|listar|le|leia|ver|quais (?:sao )?)\s*)?(?:os )?meus lembretes$|^quais lembretes (?:eu )?tenho$|^(?:mostra|lista|listar|ver) (?:os )?lembretes$|^(?:o que (?:eu )?tenho|o que falta) (?:pra|para) fazer$|^(?:show |list )?my reminders$|^(?:muestra )?mis recordatorios$"#) != nil { return .reminders }
        if matches(t, #"^(?:entra|entre|entrar|me coloca) (?:na|em|no) (?:minha |uma )?(?:proxima )?(?:reuniao|call|chamada|videochamada)(?: agora)?$|^join (?:my |the )?(?:next )?(?:meeting|call)(?: now)?$|^(?:entra|entrar|unete|unirme|unirse) (?:a|en) (?:la |mi )?(?:proxima )?(?:reunion|llamada|videollamada)(?: ahora)?$"#) != nil { return .join }
        for p in [#"^(?:marca|marque|marcar)\s+(?:o lembrete\s+(?:de\s+)?)?(.+?)\s+como\s+(?:feit[oa]|concluid[oa]|pront[oa]|resolvid[oa]|hech[oa]|completad[oa]|terminad[oa])$"#,
                  #"^(?:conclui|concluir|completa|completar|risca|riscar|finaliza|finalizar)\s+o lembrete\s+(?:de\s+)?(.+)$"#,
                  #"^mark\s+(?:the reminder\s+)?(.+?)\s+as\s+(?:done|complete|completed|finished)$"#,
                  #"^(?:check|tick) off\s+(?:the reminder\s+)?(.+)$"#] {
            guard let m = matches(t, p), let r = t.range(of: m[1]) else { continue }
            let start = t.distance(from: t.startIndex, to: r.lowerBound)
            let name = String(text.dropFirst(start).prefix(m[1].count)).trimmingCharacters(in: .whitespaces)
            if !name.isEmpty { return .complete(name) }
        }
        if matches(t, #"^(?:qual (?:e )?(?:o )?)?(?:meu )?proximo compromisso$|^(?:qual (?:e )?|quando (?:e |vai ser )?)?(?:a |o )?(?:minha |meu )?proxim[ao] (?:reuniao|compromisso|evento|call)$|^(?:what's |whats |when is |when's )?my next (?:event|meeting|appointment|call)$|^(?:cual es )?mi proxima? (?:cita|evento)$"#) != nil { return .next }
        if let change = change(text, now, calendar) { return change }
        if let day = agendaDay(t) { return agenda(day, now, calendar) }

        // "Lembra de comprar pão", "não me deixa esquecer de ligar pro João": a reminder, once confirmed. Only with
        // something to do (a verb like "comprar"): "lembra de ontem?" is a question, and stays one.
        if let m = matches(t, #"^(lembra|lembrar|lembre|nao (?:me )?deix[ae] (?:eu )?esquecer|remember) (?:de |to )([a-z]+(?:ar|er|ir|or)|buy|call|pay|send|take|bring|get|book|check)(?= |$)"#),
           !text.hasSuffix("?"), !input.trimmingCharacters(in: .whitespaces).hasSuffix("?"),
           case .remind(let title, let when)? = parse("me lembra de " + String(text.dropFirst(m[1].count + 4)), now: now, calendar: calendar) {
            return .confirmRemind(title, when)
        }
        // "Me lembra de…", "cria um lembrete para…", "me avisa em 10 minutos…"
        // "Amanhã às 9 me lembra da prova": when comes first.
        if let m = matches(t, #"^(.{2,50}?),?\s+(me (?:re)?lemb(?:ra|re|rar)|me (?:avisa|avise)|remind me)(?=\s|$)"#) {
            let lead = split(String(text.prefix(m[1].count)), now, calendar)
            if lead.0.isEmpty, lead.1 != nil {
                return parse(String(text.dropFirst(m[0].count - m[2].count)) + " " + String(text.prefix(m[1].count)), now: now, calendar: calendar)
            }
        }
        let remind = #"^(?:me (?:re)?lemb(?:ra|re|rar)|(?:re)?lemb(?:ra|re)[- ]me|(?:cria|crie|criar|adiciona|adicione|coloca|coloque|faz|faca|bota|poe|novo|anota)?\s*(?:um )?(?:novo )?lembrete|remind me|set a reminder|recuerdame|crea un recordatorio)(?=\s|:|,|$)[:,]?\s*"#
        let warn = #"^(?:me (?:avisa|avise|avisar|chama|chame)|avis(?:a|e)[- ]me|let me know|avisame)(?=\s|,|$)[:,]?\s*"#
        // Waking up is in the morning: "me acorda às 7".
        if let head = matches(t, #"^(?:me acord[ae]|wake me up|despiertame)(?=\s|,|$)[:,]?\s*"#)?.first {
            let (_, when) = split(String(text.dropFirst(head.count)), now, calendar, morning: true)
            if let when, when.hasTime { return .remind(t.hasPrefix("wake") ? "Wake up" : t.hasPrefix("desp") ? "Despertar" : "Acordar", when) }
        }
        // "Alarme 7:30" is a time of the day, not a length: "alarme 10 min" is the timer's.
        if let m = matches(t, #"^(?:(?:coloca|coloque|poe|bota|cria|crie|marca|set|create|pon)\s+)?(?:(?:um|o|an?|the|una?)\s+)?(alarme|alarm|alarma|despertador)\s+(?:(?:para|pra|for|at)\s+)?(?=(?:as |a las |at )?\d)"#) {
            let rest = String(text.dropFirst(m[0].count)), f = fold(rest)
            for s in [rest, "às " + rest] where matches(f, #"^\d{1,3}(?:\s*(?:min|m\b|s\b|seg|sec|hora|hour)|$)"#) == nil {
                let (left, when) = split(s, now, calendar, morning: true)
                if left.isEmpty, let when, when.hasTime { return .remind(m[1] == "alarm" ? "Alarm" : m[1] == "alarma" ? "Alarma" : "Alarme", when) }
            }
        }
        for (pattern, needsTime) in [(remind, false), (warn, true)] {
            guard let head = matches(t, pattern)?.first else { continue }
            let body = fold(String(text.dropFirst(head.count)))
            // A question ("me lembra o que é LFA"), or something to watch for ("me avisa se chover"), isn't a reminder.
            if matches(body, #"^(?:de |do |da )?(?:o que|oque|quem|qual|quais|quando|quanto|como|onde|por que|porque|se|caso|what|who|when|how|where|if|cuando|como|quien|ontem|yesterday|ayer)\b"#) != nil { return nil }
            if matches(body, oftenPattern) != nil { return .tooOften }
            let (title, when) = split(String(text.dropFirst(head.count)), now, calendar)
            if when == nil && (needsTime || title.isEmpty) { continue }
            // An hour or a day that doesn't exist ("às 25h", "31 de fevereiro"): not a reminder called that.
            if when == nil, matches(fold(title), #"^(?:as|a|dia|at|a las)\s+\d"#) != nil { return nil }
            return .remind(title, when)
        }
        // "Marca dentista sexta às 10h", "põe reunião na agenda amanhã às 15h"
        let inAgenda = #"\s*\b(?:na|no|em|a|to|en|in)\s+(?:minha\s+|meu\s+|my\s+|mi\s+|the\s+|la\s+)?(?:agenda|calendario|calendar)\b"#
        if let head = matches(t, #"^(?:marca|marque|marcar|agenda|agende|agendar|schedule|agendame)\s+(?:(?:pra|para) mim\s+)?"#)?.first
            ?? (t.range(of: inAgenda, options: .regularExpression) != nil ? matches(t, #"^(?:poe|ponha|coloca|coloque|bota|bote|adiciona|adicione|anota|anote|marca|cria|crie|add|put|pon)\s+"#)?.first : nil) {
            var rest = String(text.dropFirst(head.count))
            if let r = fold(rest).range(of: inAgenda, options: .regularExpression), fold(rest).count == rest.count {
                let f = fold(rest), a = f.distance(from: f.startIndex, to: r.lowerBound), b = f.distance(from: f.startIndex, to: r.upperBound)
                rest = String(rest.prefix(a)) + String(rest.dropFirst(b))
            }
            rest = rest.replacingOccurrences(of: #"^(?:um|uma|o|a)\s+(?:evento|compromisso)\s*(?:de|para|pra|chamado)?\s+"#, with: "", options: [.regularExpression, .caseInsensitive])
            // "De 10 a 15 de janeiro" is several days, which isn't made here: better nothing than the wrong day.
            if matches(fold(rest), #"\b\d{1,2} (?:a|ate|to) (?:o dia )?\d{1,2} de [a-z]{3}"#) != nil { return nil }
            let (said, minutes) = lasting(rest)
            if matches(fold(said), oftenPattern) != nil { return .tooOften }
            let (raw, start) = splitEvent(said, now, calendar)
            var when = start
            if let minutes, let s = start, s.hasTime { when?.ends = s.date.addingTimeInterval(Double(minutes) * 60) }
            let bare = raw.replacingOccurrences(of: #"^(?:o|a|os|as|um|uma|the|an?|el|la|una?)\s+"#, with: "", options: [.regularExpression, .caseInsensitive])
            let title = bare.prefix(1).uppercased() + bare.dropFirst()
            if let when, !title.isEmpty { return .event(title, when) }
        }
        return nil
    }

    /// "Das 15h às 16h30", "por 2 horas": the start stays in the words, how long it takes comes out, in minutes.
    private static func lasting(_ s: String) -> (String, Int?) {
        let t = fold(s)
        guard t.count == s.count else { return (s, nil) }
        func cut(_ whole: String, _ with: String) -> String {
            guard let r = t.range(of: whole) else { return s }
            let a = t.distance(from: t.startIndex, to: r.lowerBound)
            return String(s.prefix(a)) + with + String(s.dropFirst(a + whole.count))
        }
        let period = #"(?:\s*(am|pm|(?:da|de la|in the) (?:manha|manana|tarde|noite|noche|morning|afternoon|evening)))?"#
        let hour = #"(\d{1,2})(?:\s*(?:h(?:rs?|oras?)?|:)\s*(\d{2})?)?(?!\d)"# + period
        if let m = matches(t, #"(?<![a-z0-9])(?:das?|de|from|entre)\s+(?:as\s+|las\s+)?"# + hour + #"\s+(?:as|a|ate as|ate|a las|hasta las|to|until|till|e)\s+"# + hour + #"(?![a-z0-9/])"#),
           let h1 = Int(m[1]), let h2 = Int(m[4]), h1 <= 24, h2 <= 24, let m1 = Int(m[2].isEmpty ? "0" : m[2]), let m2 = Int(m[5].isEmpty ? "0" : m[5]), m1 < 60, m2 < 60,
           // "Capítulos de 3 a 5" has no hour in it; "das 3 às 5" has.
           m[0].hasPrefix("das") || matches(m[0], #"\d\s*(?:h|:)|\b(?:am|pm|manha|manana|tarde|noite|noche|morning|afternoon|evening)\b|\dpm|\dam"#) != nil {
            // "Das 9 às 11 da noite": the night is of both.
            let first = m[3].isEmpty && !m[6].isEmpty && h1 < 12 && h1 < h2 ? m[6] : m[3]
            func minutes(_ h: Int, _ mi: Int, _ p: String) -> Int {
                let late = p == "pm" || ["tarde", "noite", "noche", "afternoon", "evening"].contains { p.hasSuffix($0) }
                return (late && h < 12 ? h + 12 : h) * 60 + mi
            }
            var long = minutes(h2, m2, m[6]) - minutes(h1, m1, first)
            while long <= 0 { long += 12 * 60 }
            let start = "às " + m[1] + (m[2].isEmpty ? (h1 > 12 || h1 == 0 || t.contains(m[1] + "h") ? "h" : "") : ":" + m[2]) + (first.isEmpty ? "" : " " + first)
            return (cut(m[0], start), long)
        }
        if let m = matches(t, #"(?:^|\s)(?:por|durante|com duracao de|for|de)\s+(?:(meia hora|half an hour|media hora)|("# + n + #")\s*(minutos?|mins?|minutes?|horas?|hours?|h)(?:\s+(?:e|and|y)\s+(meia|media|a half|\d{1,2})(?:\s*(?:minutos?|min))?)?)(?=\s|$)(?!\s+em\s)"#) {
            if !m[1].isEmpty { return (cut(m[0], ""), 30) }
            guard let k = number(m[2]), k > 0 else { return (s, nil) }
            let long = m[3].hasPrefix("m") ? k : k * 60 + (m[4].isEmpty ? 0 : Int(m[4]) ?? 30)
            return long <= 24 * 60 ? (cut(m[0], ""), long) : (s, nil)
        }
        return (s, nil)
    }
    /// "Hoje às 18h com o time", "sexta com a Ana às 10h": the people go to the title, and the moment is read from both sides.
    private static func splitEvent(_ s: String, _ now: Date, _ c: Calendar) -> (String, When?) {
        let t = fold(s)
        guard t.count == s.count, let m = matches(t, #"^(.+?)(\s(?:com|with|con)\s)(.+)$"#) else { return split(s, now, c) }
        let link = String(s.dropFirst(m[1].count).prefix(m[2].count)), after = String(s.dropFirst(m[1].count + m[2].count))
        let who = split(after, now, c).0
        guard !who.isEmpty, fold(after).hasPrefix(fold(who)) else { return split(s, now, c) }
        let (title, when) = split(String(s.prefix(m[1].count)) + " " + after.dropFirst(who.count), now, c)
        guard when != nil, !title.isEmpty else { return split(s, now, c) }
        return (title + link + after.prefix(who.count), when)
    }

    // MARK: "O que tenho amanhã?"

    private static let dayWords = #"hoje|amanha|depois de amanha|dia \d{1,2}|dia|(?:n?a )?(?:semana que vem|proxima semana)|next week|la proxima semana|(?:essa |esta |nessa |nesta |na |this |minha )?semana|(?:n[ao] )?(?:proxima )?(?:segunda|terca|quarta|quinta|sexta|sabado|domingo)(?:[- ]feira)?|today|tomorrow|(?:on )?(?:monday|tuesday|wednesday|thursday|friday|saturday|sunday)|hoy|manana|(?:el )?(?:lunes|martes|miercoles|jueves|viernes)"#
    /// "E amanhã?", "e na sexta?", said right after the agenda was read: the agenda of that day.
    static func follow(_ input: String, now: Date = Date(), calendar: Calendar = .current) -> Self? {
        let t = fold(input.precomposedStringWithCanonicalMapping.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: " .!?,")))
        guard t.count <= 60, let m = matches(t, #"^(?:e|and|y)\s+(?:(?:para|pra|pro|no|na|de|do|da|for|on)\s+)?("# + dayWords + ")$") else { return nil }
        return agenda(m[1] == "dia" ? "hoje" : m[1], now, calendar)
    }
    private static func agendaDay(_ t: String) -> String? {
        let opens = #"(?:o que (?:e que )?(?:eu )?tenho(?: marcado| na agenda| de compromissos?| pra fazer| para fazer)?|(?:quais (?:sao )?(?:os )?)?(?:meus )?compromissos|(?:qual (?:e )?(?:a )?|mostra (?:a )?|ver (?:a )?|abre (?:a )?)?minha agenda|(?:mostra |ver )?(?:a )?agenda|como (?:esta|ta) (?:a )?minha agenda|qual (?:e )?(?:a )?agenda|(?:quais (?:sao )?(?:os )?)?compromissos|(?:eu )?tenho (?:algo|algum compromisso|alguma coisa|compromissos?|reuniao|reunioes)(?: marcad[ao]s?)?|what do i have|what's on(?: my calendar)?|my (?:calendar|agenda|schedule)|que tengo|mi agenda)"#
        guard let m = matches(t, "^" + opens + #"(?:\s+(?:para|pra|de|do|da|no|for|on|para el))?(?:\s+("# + dayWords + #"))?(?:\s+(?:de manha|a tarde|de tarde|a noite|de noite))?(?:\s+(?:na|no|in|en) (?:minha |meu |my |mi )?(?:agenda|calendario|calendar))?$"#) else { return nil }
        // "Agenda" alone is asked about today; "o que tenho" alone means nothing yet.
        if m[1].isEmpty, matches(t, "agenda|compromissos|calendar|schedule") == nil { return nil }
        return m[1].isEmpty || m[1] == "dia" ? "hoje" : m[1]
    }
    private static func agenda(_ day: String, _ now: Date, _ c: Calendar) -> Self? {
        let today = c.startOfDay(for: now)
        // Next week begins on its Monday.
        if day.hasSuffix("semana que vem") || day.hasSuffix("proxima semana") || day == "next week" {
            let toMonday = (9 - c.component(.weekday, from: now)) % 7
            guard let from = c.date(byAdding: .day, value: toMonday == 0 ? 7 : toMonday, to: today), let to = c.date(byAdding: .day, value: 7, to: from) else { return nil }
            return .agenda(from: from, to: to)
        }
        if day.hasPrefix("dia "), let when = split(day, now, c).1, let end = c.date(byAdding: .day, value: 1, to: when.date) { return .agenda(from: when.date, to: end) }
        if day.hasSuffix("semana") || day.hasSuffix("this week") {
            return c.date(byAdding: .day, value: 7, to: today).map { .agenda(from: now, to: $0) }
        }
        guard let start = self.day(day, now, c), let end = c.date(byAdding: .day, value: 1, to: start) else { return nil }
        return .agenda(from: start, to: end)
    }

    // MARK: The moment, cut out of what was said

    private static let weekdays: [(String, Int)] = [("domingo", 1), ("segunda", 2), ("terca", 3), ("quarta", 4), ("quinta", 5), ("sexta", 6), ("sabado", 7),
        ("sunday", 1), ("monday", 2), ("tuesday", 3), ("wednesday", 4), ("thursday", 5), ("friday", 6), ("saturday", 7),
        ("lunes", 2), ("martes", 3), ("miercoles", 4), ("jueves", 5), ("viernes", 6)]
    private static let months: [(String, Int)] = [("jan", 1), ("fev", 2), ("feb", 2), ("mar", 3), ("abr", 4), ("apr", 4), ("mai", 5), ("may", 5), ("jun", 6), ("jul", 7), ("ago", 8), ("aug", 8), ("set", 9), ("sep", 9), ("out", 10), ("oct", 10), ("nov", 11), ("dez", 12), ("dec", 12), ("dic", 12), ("ene", 1)]
    private static let numbers: [String: Int] = ["um": 1, "uma": 1, "a": 1, "an": 1, "one": 1, "un": 1, "una": 1, "dois": 2, "duas": 2, "two": 2, "dos": 2, "tres": 3, "three": 3, "quatro": 4, "four": 4, "cuatro": 4, "cinco": 5, "five": 5, "seis": 6, "six": 6, "sete": 7, "oito": 8, "nove": 9, "dez": 10, "ten": 10, "diez": 10, "onze": 11, "doze": 12, "quinze": 15, "fifteen": 15, "quince": 15, "vinte": 20, "twenty": 20, "veinte": 20, "trinta": 30, "thirty": 30, "treinta": 30, "quarenta": 40, "forty": 40, "cinquenta": 50, "fifty": 50]
    private static func number(_ s: String) -> Int? { Int(s) ?? numbers[s] }
    private static let n = #"\d{1,3}|um|uma|a|an|one|un|una|dois|duas|two|dos|tres|three|quatro|four|cuatro|cinco|five|seis|six|sete|oito|nove|dez|ten|diez|onze|doze|quinze|fifteen|quince|vinte|twenty|veinte|trinta|thirty|treinta|quarenta|forty|cinquenta|fifty"#
    private static var relative: String { #"(?:em|daqui a|daqui|dentro de|in|en|dentro de)\s+(?:(meia hora|half an hour|media hora)|("# + n + #")\s*(minutos?|mins?|minutes?|horas?|hours?|h|dias?|days?|semanas?|weeks?)(?:\s+(?:e|and|y)\s+(meia|media|half|a half|\d{1,2})(?:\s*(?:minutos?|min|minutes?))?)?)"# }
    private static let clock = #"(?:(?:la pelas|por volta d?as|as|a las|las|a|at|pelas)\s+(\d{1,2})(?!\d)(?:\s*(?:h(?:rs?|oras?)?|:)\s*(\d{2})?(?!\d))?(?:\s+e\s+(meia|quinze|\d{2}))?(?:\s*(?:horas?))?|(\d{1,2})(?:\s*h(?:rs?|oras?)?\s*(\d{2})?|:(\d{2}))(?!\d))(?:\s*(am|pm|a\.m|p\.m|(?:da|de la|in the|por la) (?:manha|manana|tarde|noite|noche|madrugada|morning|afternoon|evening)))?"#
    private static let noon = #"(?:ao |a |as |at )?(meio[- ]dia(?: e meia)?|meia[- ]noite|noon|midnight|mediodia|medianoche)"#
    private static let part = #"(?:(?:de|da|a|pela|na|in the|por la|en la|esta|essa|this)\s+(manha|tarde|noite|morning|afternoon|evening|noche)|(tonight))"#
    private static let dayPattern = #"(?:(?:para|pra|pro|on|for)\s+)?(?:(depois de amanha|hoje|amanha|day after tomorrow|today|tomorrow|hoy|pasado manana|manana)|(?:n[ao]\s+|nest[ae]\s+|est[ae]\s+|ess[ae]\s+|el\s+|next\s+)?(?:proxim[ao]\s+)?(segunda|terca|quarta|quinta|sexta|sabado|domingo|monday|tuesday|wednesday|thursday|friday|saturday|sunday|lunes|martes|miercoles|jueves|viernes)(?:[- ]feira)?(?:\s+que vem)?|(?:no |o |el )?dia\s+(\d{1,2})(?:(?:\s+de\s+|/)((?:jan|fev|feb|mar|abr|apr|mai|may|jun|jul|ago|aug|set|sep|out|oct|nov|dez|dec|dic|ene)(?:eiro|ereiro|co|il|o|ho|osto|embro|ubro|ro|e)?(?![a-z])|\d{1,2}))?|(?:em |no dia )?(\d{1,2})/(\d{1,2})(?:/(\d{2,4}))?|(?:em )?(\d{1,2}) de ((?:jan|fev|feb|mar|abr|apr|mai|may|jun|jul|ago|aug|set|sep|out|oct|nov|dez|dec|dic|ene)[a-z]{0,7}))"#

    private static let oftenPattern = #"\bde\s+(?:"# + n + #"|meia|hora)\s+em\s+(?:(?:"# + n + #"|meia)\s+)?(?:horas?|minutos?|min)\b|\b(?:a cada|cada|every|de)\s+(?:(?:\d{1,3}|um|uma|dois|duas|tres|quatro|cinco|dez|quinze|vinte|trinta|two|three|five|ten|thirty|meia)\s+)?(?:horas?|minutos?|min|hours?|minutes?)\b(?:\s+em\s+(?:\d{1,3}\s+)?(?:horas?|minutos?|hora))?"#
    private static let again = #"(?:(todo (?:santo )?dia util|todos os dias uteis|(?:de )?segunda a sexta(?:[- ]feira)?|every weekday|on weekdays)|(todo (?:santo )?dia|todos os dias|diariamente|every day|daily|todos los dias|cada dia)|(toda semana|todas as semanas|semanalmente|every week|weekly|cada semana)|(todo mes|todos os meses|mensalmente|every month|monthly|cada mes)|(?:todas?|todos?|every|cada|todos los)(?:\s+[ao]s?)?\s+(segunda|terca|quarta|quinta|sexta|sabado|domingo|monday|tuesday|wednesday|thursday|friday|saturday|sunday|lunes|martes|miercoles|jueves|viernes)s?(?:[- ]feiras?)?|(?:a cada|cada|every)\s+(\d{1,2}|dois|duas|tres|quatro|two|three|four)\s+(dias|semanas|meses|days|weeks|months))"#
    private struct Found { var offset: TimeInterval?, day: Date?, hour: Int?, minute = 0, bare = false, repeats: Repeat?, weekday: Int? }

    /// The title, and the moment when there is one. Time words are only taken from the beginning or the end:
    /// those in the middle belong to the sentence.
    private static func split(_ raw: String, _ now: Date, _ c: Calendar, morning: Bool = false) -> (String, When?) {
        let (s, f) = cutting(raw, now, c)
        return (s, resolve(f, now, c, morning))
    }
    private static func cutting(_ raw: String, _ now: Date, _ c: Calendar) -> (String, Found) {
        var s = raw.trimmingCharacters(in: CharacterSet(charactersIn: " ,:;"))
        var f = Found()
        for _ in 0..<5 {
            let t = fold(s)
            guard t.count == s.count else { break }
            var cut = false
            // What repeats first: "toda segunda" isn't only the next Monday.
            for kind in [5, 0, 1, 2, 3, 4] {
                let p = [relative, clock, noon, part, dayPattern, again][kind]
                for (pattern, atEnd) in [("^(?:" + p + #")(?=$|[\s,])"#, false), (#"(?:^|[\s,])(?:"# + p + ")$", true)] {
                    guard let m = matches(t, pattern) else { continue }
                    let rest = atEnd ? String(s.dropLast(m[0].count)) : String(s.dropFirst(m[0].count))
                    // "o trabalho de segunda", "até sexta": part of the sentence, not when to remind.
                    if atEnd, matches(fold(rest), #"\b(?:d[eoa]s?|ate|until|of|desde|hasta|e|sera)$"#) != nil { continue }
                    guard take(kind, m, &f, now, c) else { continue }
                    s = rest.trimmingCharacters(in: CharacterSet(charactersIn: " ,:;"))
                    cut = true
                    break
                }
                if cut { break }
            }
            if !cut { break }
        }
        s = s.replacingOccurrences(of: #"^(?:(?:de|d[ao]s?|que|pra|para|to|that|about|of|sobre)\s+)+(?:eu (?:tenho que|preciso|devo)\s+)?"#, with: "", options: [.regularExpression, .caseInsensitive])
            .trimmingCharacters(in: CharacterSet(charactersIn: " ,:;."))
        return (String(s.prefix(1).uppercased() + s.dropFirst()).prefix(200).description, f)
    }

    private static func take(_ kind: Int, _ m: [String], _ f: inout Found, _ now: Date, _ c: Calendar) -> Bool {
        switch kind {
        case 0:
            guard f.offset == nil, f.hour == nil, f.day == nil else { return false }
            if !m[1].isEmpty { f.offset = 1800; return true }
            guard let k = number(m[2]), k > 0 else { return false }
            let u = m[3], unit: Double = u.hasPrefix("m") ? 60 : u.hasPrefix("h") ? 3600 : u.hasPrefix("d") ? 86400 : 604800
            var v = Double(k) * unit
            if !m[4].isEmpty { v += Int(m[4]).map { Double($0) * 60 } ?? unit / 2 }
            guard v <= 400 * 86400 else { return false }
            f.offset = v
            return true
        case 1:
            guard f.offset == nil, f.hour == nil else { return false }
            guard var h = Int(m[1].isEmpty ? m[4] : m[1]) else { return false }
            let minutes = [m[2], m[5], m[6]].first { !$0.isEmpty } ?? ""
            var mi = Int(minutes) ?? 0
            if !m[3].isEmpty { mi = m[3] == "meia" ? 30 : m[3] == "quinze" ? 15 : Int(m[3]) ?? 0 }
            guard h <= 24, mi < 60 else { return false }
            let period = m[7]
            let afternoon = ["pm", "p.m"].contains(period) || ["tarde", "noite", "noche", "afternoon", "evening"].contains { period.hasSuffix($0) }
            if afternoon, h < 12 { h += 12 }
            if ["am", "a.m"].contains(period) || period.hasSuffix("madrugada"), h == 12 { h = 0 }
            f.hour = h % 24; f.minute = mi
            // "às 3" with nothing else could be either; "15h", "3 da tarde" and "03:00" can't.
            f.bare = period.isEmpty && minutes.isEmpty && h >= 1 && h <= 12 && !m[0].contains("h")
            return true
        case 2:
            guard f.offset == nil, f.hour == nil else { return false }
            f.hour = m[1].contains("noite") || ["midnight", "medianoche"].contains(m[1]) ? 0 : 12
            f.minute = m[1].hasSuffix("e meia") ? 30 : 0
            return true
        case 3:
            guard f.offset == nil else { return false }
            let w = m[1].isEmpty ? "evening" : m[1]
            let evening = ["noite", "evening", "noche"].contains(w), noon = ["tarde", "afternoon"].contains(w)
            // "às 8, à noite": which eight it is.
            if let h = f.hour { if f.bare { if (evening || noon), h < 12 { f.hour = h + 12 }; f.bare = false; return true }; return false }
            f.hour = evening ? 20 : noon ? 15 : 9; f.minute = 0
            return true
        case 5:
            guard f.repeats == nil, f.offset == nil else { return false }
            if !m[1].isEmpty { f.repeats = .workdays }
            else if !m[2].isEmpty { f.repeats = .days(1) }
            else if !m[3].isEmpty { f.repeats = .weeks(1) }
            else if !m[4].isEmpty { f.repeats = .months(1) }
            else if !m[5].isEmpty { f.repeats = .weeks(1); f.weekday = weekdays.first { m[5].hasPrefix($0.0) }?.1 }
            else if let k = number(m[6]), (1...60).contains(k) { f.repeats = m[7].hasPrefix("d") ? .days(k) : m[7].hasPrefix("s") || m[7].hasPrefix("w") ? .weeks(k) : .months(k) }
            else { return false }
            return true
        default:
            guard f.offset == nil, f.day == nil else { return false }
            if !m[1].isEmpty || !m[2].isEmpty { f.day = day(m[1].isEmpty ? m[2] : m[1], now, c); return f.day != nil }
            let d = [m[3], m[5], m[8]].first { !$0.isEmpty } ?? "", mo = [m[4], m[6], m[9]].first { !$0.isEmpty } ?? ""
            guard let dd = Int(d), (1...31).contains(dd) else { return false }
            var parts = c.dateComponents([.year, .month], from: now)
            var moved = false
            if !mo.isEmpty {
                guard let k = Int(mo) ?? months.first(where: { mo.hasPrefix($0.0) })?.1, (1...12).contains(k) else { return false }
                parts.month = k; moved = true
            }
            if let y = Int(m[7]) { parts.year = y < 100 ? 2000 + y : y }
            parts.day = dd
            let today = c.startOfDay(for: now)
            // A day already gone is next month's, or next year's.
            for _ in 0..<13 {
                if let date = c.date(from: parts), c.component(.day, from: date) == dd, date >= today { f.day = date; return true }
                if !m[7].isEmpty { return false }
                if moved { parts.year = (parts.year ?? 2026) + 1 }
                else { parts.month = (parts.month ?? 1) + 1; if parts.month! > 12 { parts.month = 1; parts.year = (parts.year ?? 2026) + 1 } }
            }
            return false
        }
    }
    private static func day(_ raw: String, _ now: Date, _ c: Calendar) -> Date? {
        let today = c.startOfDay(for: now)
        let w = raw.replacingOccurrences(of: #"^(?:n[ao] |on |el )?(?:proxima )?"#, with: "", options: .regularExpression)
        let ahead: Int
        switch w {
        case "hoje", "today", "hoy": ahead = 0
        case "amanha", "tomorrow", "manana": ahead = 1
        case "depois de amanha", "day after tomorrow", "pasado manana": ahead = 2
        default:
            guard let k = weekdays.first(where: { w.hasPrefix($0.0) })?.1 else { return nil }
            // On a Monday, "segunda" is the next one.
            let d = (k - c.component(.weekday, from: now) + 7) % 7
            ahead = d == 0 ? 7 : d
        }
        return c.date(byAdding: .day, value: ahead, to: today)
    }
    private static func resolve(_ f: Found, _ now: Date, _ c: Calendar, _ morning: Bool) -> When? {
        if let o = f.offset {
            // A number of days keeps the hour of now; minutes are exact.
            return When(date: now.addingTimeInterval(o), hasTime: true)
        }
        let today = c.startOfDay(for: now)
        /// The days it may first fall on, nearest first.
        func days() -> [Date] {
            if let d = f.day { return [d] }
            return (0..<8).compactMap { c.date(byAdding: .day, value: $0, to: today) }.filter { d in
                let w = c.component(.weekday, from: d)
                if let k = f.weekday { return w == k }
                return f.repeats == .workdays ? (2...6).contains(w) : true
            }
        }
        guard var h = f.hour else {
            if f.day == nil, f.repeats == nil { return nil }
            return days().first.map { When(date: $0, hasTime: false, repeats: f.repeats) }
        }
        // "às 3" nobody means three in the morning.
        if f.bare, h <= 6, !morning { h += 12 }
        func at(_ hour: Int, _ d: Date) -> Date? { c.date(bySettingHour: hour, minute: f.minute, second: 0, of: d) }
        for base in days() {
            guard var date = at(h, base) else { continue }
            // Midnight of a day is when that day ends.
            if f.hour == 0, f.minute == 0, !f.bare, f.day != nil, let next = c.date(byAdding: .day, value: 1, to: date) { date = next }
            // Said of today, the hour that is still to come; "todo dia às 8" is eight in the morning.
            if date <= now, f.bare, h < 12, !morning, f.repeats == nil, let later = at(h + 12, base), later > now { date = later }
            if date > now { return When(date: date, hasTime: true, repeats: f.repeats) }
        }
        return nil
    }
}

extension NusyAgendaIntent {
    /// Which of these reminders the name means: the same name first, else the ones whose name holds it (or that it holds).
    static func pick(_ name: String, among titles: [String]) -> [Int] {
        func plain(_ s: String) -> String {
            fold(s).replacingOccurrences(of: #"^(?:o|a|os|as|de|the|el|la)\s+"#, with: "", options: .regularExpression)
                .trimmingCharacters(in: CharacterSet(charactersIn: " .!?,"))
        }
        let q = plain(name)
        guard q.count >= 2 else { return [] }
        let all = titles.map(plain)
        let same = all.indices.filter { all[$0] == q }
        if !same.isEmpty { return same }
        return all.indices.filter { all[$0].count >= 3 && (all[$0].contains(q) || q.contains(all[$0])) }
    }
}

// MARK: "Cancela a reunião de amanhã", "adia para as 16h"

extension NusyAgendaIntent {
    /// The event that was meant: its name, and the day and the minute of the day when they were said.
    struct Which: Equatable {
        var name: String; var day: Date? = nil; var minutes: Int? = nil
        /// "Às 3": of the night or of the afternoon.
        var bare = false
        func fits(_ start: Date, calendar c: Calendar) -> Bool {
            if let day, !c.isDate(start, inSameDayAs: day) { return false }
            guard let minutes else { return true }
            let at = c.component(.hour, from: start) * 60 + c.component(.minute, from: start)
            return at == minutes || bare && at == (minutes + 720) % 1440
        }
    }
    /// Where it goes: another day, another hour, or so many minutes later.
    struct Move: Equatable {
        var day: Date? = nil; var minutes: Int? = nil; var bare = false; var shift: Int? = nil
        /// Nil when that moment is already gone.
        func applied(to start: Date, now: Date, calendar c: Calendar) -> Date? {
            var options: [Date?]
            if let shift {
                options = [shift % 1440 == 0 ? c.date(byAdding: .day, value: shift / 1440, to: start) : start.addingTimeInterval(Double(shift) * 60)]
            } else {
                let was = c.component(.hour, from: start) * 60 + c.component(.minute, from: start), to = minutes ?? was
                func at(_ m: Int) -> Date? { c.date(bySettingHour: m / 60, minute: m % 60, second: 0, of: day ?? start) }
                options = [at(to)]
                // "Para as 4", of something at 15h: 16h, the nearer of the two.
                if bare, to <= 720 { options = [to % 720, to % 720 + 720].sorted { abs($0 - was) < abs($1 - was) }.map(at) }
            }
            return options.compactMap { $0 }.first { $0 > now }
        }
    }

    private static let meetings = "reuniao|reunioes|compromisso|evento|call|chamada|videochamada|meeting|appointment|event|reunion|cita|llamada|videollamada"
    private static let nouns = "(?:" + meetings + "|consulta|aula|encontro|entrevista|almoco|jantar|dentista|medico|class|lunch|dinner|interview|dentist|doctor|clase)"
    /// Things with a "cancel" of their own, or that aren't on a calendar.
    private static let others = #"^(?:lembretes?|alarme|despertador|timer|temporizador|cronometro|rotina|musica|playlist|download|arquivo|pasta|volume|idioma|reminder|alarm|routine|song|file|folder|recordatorio)\b"#

    /// Replaces each piece found in the folded words, in the real ones.
    private static func swap(_ s: String, _ pattern: String, _ with: String) -> String {
        var s = s
        for _ in 0..<4 {
            let t = fold(s)
            guard t.count == s.count, let r = t.range(of: pattern, options: .regularExpression) else { break }
            let a = t.distance(from: t.startIndex, to: r.lowerBound), b = t.distance(from: t.startIndex, to: r.upperBound)
            s = String(s.prefix(a)) + with + String(s.dropFirst(b))
        }
        return s
    }

    private static func which(_ said: String, _ now: Date, _ c: Calendar) -> Which? {
        var s = swap(said, #"\s+(?:da|na|do|no|from|on|de|en)\s+(?:minha\s+|meu\s+|my\s+|mi\s+|the\s+|la\s+)?(?:agenda|calendario|calendar)$"#, "")
        guard matches(fold(s), #"\.[a-z0-9]{2,5}$"#) == nil else { return nil }
        // Here "a reunião de amanhã" says when it is, so its "de" goes and the day is read.
        s = swap(s, #"\s+(?:das|de las)\s+(?=\d)"#, " às ")
        s = swap(s, #"\s+(?:de|da|do|deste|desta|del|of)\s+(?=(?:hoje|amanha|depois de amanha|segunda|terca|quarta|quinta|sexta|sabado|domingo|proxim[ao]|dia \d|manha$|tarde$|noite$|today|tomorrow|monday|tuesday|wednesday|thursday|friday|saturday|sunday|hoy|manana|lunes|martes|miercoles|jueves|viernes)\b)"#, " ")
        s = swap(s, #"(?<=\S)\s+(?:manha|tarde|noite)$"#, "")
        let hour = matches(fold(s), clock) != nil || matches(fold(s), noon) != nil
        let (title, f) = cutting(s, now, c)
        guard f.offset == nil, f.repeats == nil else { return nil }
        let name = swap(title, #"^(?:o|a|os|as|meu|minha|the|my|el|la|mi)(?:\s+|$)"#, "")
        guard matches(fold(name), others) == nil, !name.isEmpty || f.hour != nil else { return nil }
        // Its own capitals, not the one a title is given.
        let own = s.range(of: name, options: .caseInsensitive).map { String(s[$0]) } ?? name
        return Which(name: own, day: f.day, minutes: hour ? f.hour.map { $0 * 60 + f.minute } : nil, bare: hour && f.bare)
    }

    private static func destination(_ said: String, _ now: Date, _ c: Calendar) -> Move? {
        let t = fold(said)
        if matches(t, #"^(?:a |la )?(?:semana que vem|proxima semana|next week|semana que viene)$"#) != nil { return Move(shift: 7 * 1440) }
        let plain = swap(said, #"^(?:a|o|la|el)\s+(?=[a-z])"#, "")
        for s in [plain, "às " + plain] {
            let (left, f) = cutting(s, now, c)
            guard left.isEmpty, f.repeats == nil else { continue }
            if let o = f.offset {
                let at = now.addingTimeInterval(o)
                return Move(day: c.startOfDay(for: at), minutes: c.component(.hour, from: at) * 60 + c.component(.minute, from: at))
            }
            if f.day != nil || f.hour != nil { return Move(day: f.day, minutes: f.hour.map { $0 * 60 + f.minute }, bare: f.bare) }
        }
        return nil
    }

    /// "Tomorrow's meeting", "my 3 pm meeting": when it is comes first in English, and goes to the end here.
    private static func whenLast(_ text: String) -> String {
        let days = "today|tomorrow|monday|tuesday|wednesday|thursday|friday|saturday|sunday"
        let head = #"^(\w+ )(?:the |my )?"#, tail = #" (.+?)((?: back)? (?:to|by|until|till) .+| back .+)?$"#
        for (when, joint) in [("(" + days + ")['’]s", " "), (#"(\d{1,2}(?::\d{2})? ?(?:am|pm))"#, " at ")] {
            guard let r = try? NSRegularExpression(pattern: head + when + tail, options: [.caseInsensitive]) else { continue }
            let all = NSRange(text.startIndex..., in: text)
            if r.firstMatch(in: text, range: all) != nil { return r.stringByReplacingMatches(in: text, range: all, withTemplate: "$1$3" + joint + "$2$4") }
        }
        return text
    }

    fileprivate static func change(_ said: String, _ now: Date, _ c: Calendar) -> Self? {
        let text = whenLast(said), t = fold(text)
        guard t.count == text.count else { return nil }
        let article = #"(?:(?:o|a|os|as|meu|minha|the|my|el|la|mi)\s+)?"#
        // "My dentist appointment", "the team meeting": in English the word that says what it is comes last.
        let english = #"(?:[a-z]+ ){1,2}(?:meeting|appointment|interview|class|lunch|dinner)"#
        let known = "^" + article + "(?:" + nouns + "|" + english + #")(?=\s|$)"#
        func after(_ head: String) -> String { String(text.dropFirst(head.count)) }
        if let m = matches(t, #"^(?:(desmarca|desmarcar|desmarque)|(cancela|cancelar|cancele|cancel)|(?:apaga|apagar|apague|exclui|excluir|remove|remover|delete|elimina|borra))\s+"#) {
            guard let w = which(after(m[0]), now, c) else { return nil }
            let named = matches(fold(after(m[0])), known) != nil
            // "Cancela a assinatura" isn't about the calendar; "cancela o futebol de sexta" is.
            return named || !m[1].isEmpty || !m[2].isEmpty && (w.day != nil || w.minutes != nil) ? .cancelEvent(w) : nil
        }
        guard let m = matches(t, #"^(?:(adia|adiar|adie|remarca|remarcar|remarque|reagenda|reagendar|antecipa|antecipar|antecipe|reschedule|postpone|pospone|aplaza|delay)|push|muda|mudar|mude|move|mover|passa|passar|transfere|transferir|cambia|mueve)\s+"#) else { return nil }
        let rest = after(m[0]), r = fold(rest), strong = !m[1].isEmpty
        let named = matches(r, known) != nil
        // "Em 30 minutos", "por uma hora": so much later, or sooner.
        let length = "(?:(meia hora|half an hour|media hora)|(" + n + #")\s*(minutos?|mins?|minutes?|horas?|hours?|h|dias?|days?|semanas?|weeks?))"#
        // "Postpone the meeting an hour": only when no word before it leads to an hour ("para as 16h") or belongs to the name.
        let bare = "^(" + article + #"(?:(?!(?:para|pra|pro|to|until|till|hasta|al?|as|las|at|das|de|da|do|of|back)\s)\S+\s+)+?)(?:back\s+)?"#
        for (pattern, first) in [(#"^(.+?)\s+(?:back\s+)?(?:em|por|for|by|en)\s+"# + length + "$", false), (bare + length + "$", false), (#"^(?:(?:em|por|for|by|en)\s+)?"# + length + #"\s+(.+)$"#, true)] {
            guard strong || named && t.hasPrefix("push "), let k = matches(r, pattern) else { continue }
            let half = k[first ? 1 : 2], count = k[first ? 2 : 3], unit = k[first ? 3 : 4], name = k[first ? 4 : 1]
            let minutes = !half.isEmpty ? 30 : (number(count) ?? 0) * (unit.hasPrefix("m") ? 1 : unit.hasPrefix("h") ? 60 : unit.hasPrefix("d") ? 1440 : 7 * 1440)
            guard minutes > 0, let w = which(first ? String(rest.suffix(name.count)) : String(rest.prefix(name.count)), now, c) else { continue }
            return .moveEvent(w, Move(shift: m[1].hasPrefix("antecip") ? -minutes : minutes))
        }
        // "Mueve la reunión al viernes", "a las 16": in Spanish an "a" is enough.
        let k = matches(r, #"^(.+)\s+(?:para|pra|pro|(?:back )?to|until|till|hasta)\s+(.+)$"#)
            ?? (matches(t, "^(?:pospone|aplaza|cambia|mueve) ") == nil ? nil : matches(r, #"^(.+?)\s+(?:al\s+|(?=a las? \d))(.+)$"#))
        if let k, let to = destination(String(rest.suffix(k[2].count)), now, c) {
            guard let w = which(String(rest.prefix(k[1].count)), now, c), named || strong else { return nil }
            return .moveEvent(w, to)
        }
        guard strong, named, let w = which(rest, now, c) else { return nil }
        return .moveEvent(w, nil)
    }

    /// Which of these events the name means. Whole words: "Ana" isn't "Mariana". "Compromisso" alone can be any of them.
    static func choose(_ name: String, among titles: [String]) -> [Int] {
        func words(_ s: String) -> Set<String> {
            Set(fold(s).split { !$0.isLetter && !$0.isNumber }.map(String.init)).subtracting(["o", "a", "os", "as", "de", "da", "do", "com", "e", "the", "with", "of", "el", "la", "con", "my", "meu", "minha"])
        }
        let all = titles.map(words), q = words(name)
        let whole = all.indices.filter { !q.isEmpty && q.isSubset(of: all[$0]) }
        if !whole.isEmpty { return whole }
        let own = q.subtracting(meetings.split(separator: "|").map(String.init))
        return own.isEmpty ? Array(all.indices) : all.indices.filter { own.isSubset(of: all[$0]) }
    }
}
