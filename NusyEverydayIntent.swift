import Foundation

enum NusyEverydayIntent: Equatable {
    struct Weather: Equatable {
        enum Day: Equatable {
            case today, tomorrow
            /// So many days from now; a weekday (1 is Sunday, as in Calendar); this or next weekend; the days from today; next Monday to Sunday.
            case ahead(Int), weekday(Int, next: Bool), weekend, days(Int), nextWeek
            static let week = Day.days(7)
        }
        enum Kind { case temperature, rain, forecast }
        let day: Day
        let kind: Kind
        let city: String?
    }
    case greeting, identity, callingName, goodbye
    case rememberCity(String), weather(Weather)
    private static func fold(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil).lowercased()
    }
    static func parse(_ input: String) -> Self? {
        var text = input.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression).trimmingCharacters(in: .whitespacesAndNewlines)
        text = text.replacingOccurrences(of: #"[.!?]+$"#, with: "", options: .regularExpression)
        let greeting = #"^(?:(?:oi|ol[aá]|hello|hi|hey|hola|bom dia|boa tarde|boa noite)[,!\s]+)+"#
        let folded = fold(text)
        if ["oi", "ola", "hello", "hi", "hey", "hola", "bom dia", "boa tarde", "boa noite"].contains(folded) { return .greeting }
        text = text.replacingOccurrences(of: greeting, with: "", options: [.regularExpression, .caseInsensitive])
        text = text.replacingOccurrences(of: #"^tudo (?:bem|bom)[,!?\s]+(?:e\s+)?(?=.+)"#, with: "", options: [.regularExpression, .caseInsensitive])
        let words = fold(text)
        if ["qual seu nome", "qual e seu nome", "qual e o seu nome", "qual o seu nome", "quem e voce", "como voce se chama", "what is your name", "who are you", "como te llamas"].contains(words) { return .identity }
        if ["como posso te chamar", "como devo te chamar", "posso te chamar de que", "como posso chamar voce", "what should i call you", "como puedo llamarte"].contains(words) { return .callingName }
        if ["tchau", "ate mais", "ate depois", "boa noite nusy", "goodbye", "bye", "adios"].contains(words) { return .goodbye }
        let remember = try! NSRegularExpression(pattern: #"^(?:minha cidade [eé]|usar cidade|use a cidade|my city is|mi ciudad es)\s+(.+)$"#, options: .caseInsensitive)
        if let match = remember.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)), let range = Range(match.range(at: 1), in: text) {
            let city = String(text[range]).trimmingCharacters(in: .whitespacesAndNewlines)
            if !city.isEmpty && city.count <= 120 { return .rememberCity(city) }
        }
        return weatherRequest(text)
    }

    /// Parse complete weather questions, rather than matching a weather word inside any command.
    private static func weatherRequest(_ text: String) -> Self? {
        func replace(_ input: String, _ pattern: String, _ value: String = "") -> String {
            input.replacingOccurrences(of: pattern, with: value, options: [.regularExpression, .caseInsensitive])
        }
        func clean(_ input: String) -> String {
            replace(input, #"\s+"#, " ").trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
        }
        let folded = fold(text)
        // Whole words protect computer questions without rejecting Macapá, Macaé or Macau.
        guard folded.range(of: #"\b(?:mac|macbook|imac|computador|computer|pc)\b"#, options: .regularExpression) == nil else { return nil }
        // The present and what comes: the past isn't a forecast.
        guard folded.range(of: #"\b(?:ontem|anteontem|yesterday|ayer|semana passada|mes passado|last (?:week|month))\b"#, options: .regularExpression) == nil,
              folded.range(of: #"^o que (?:e|significa|quer dizer)\b|^what (?:is|does) (?:a )?(?:climate|mean)"#, options: .regularExpression) == nil else { return nil }
        // When, taken out before looking for where: “clima em Recife amanhã” keeps Recife, and “para essa semana” isn't a place.
        guard let (day, left) = when(text) else { return nil }
        var phrase = clean(left)
        phrase = clean(replace(phrase, #"[,\s]+(?:por favor|por gentileza|please|pra mim)$"#))
        phrase = clean(replace(phrase, #"\s+(?:onde (?:eu )?(?:moro|estou|vivo|to)|where i (?:live|am)|donde (?:vivo|estoy))$"#))
        var city: String?
        let location = try! NSRegularExpression(pattern: #"\s+(?:em|no|na|in|en|para)\s+(.+)$"#, options: .caseInsensitive)
        if let match = location.firstMatch(in: phrase, range: NSRange(phrase.startIndex..., in: phrase)),
           let range = Range(match.range(at: 1), in: phrase), let prefix = Range(match.range, in: phrase) {
            city = clean(String(phrase[range]))
            phrase = clean(String(phrase[..<prefix.lowerBound]))
            if let c = city {
                switch place(c) { case .here: city = nil; case .nowhere: return nil; case .named(let n): city = n }
            }
        }
        guard city?.isEmpty != true, (city?.count ?? 0) <= 120 else { return nil }
        if let city, fold(city).range(of: #"\b(?:e (?:abrir|abre|tocar|toque|pesquisar|pesquise)|executar|execute)\b"#, options: .regularExpression) != nil { return nil }
        var base = fold(phrase).replacingOccurrences(of: "’", with: "'")
        let polite = #"^(?:(?:por favor|por gentileza|sera que|sabe(?:ria)? me dizer|me (?:diga|diz|fala|fale|mostra|mostre|informa|informe)|(?:voce )?(?:pode|poderia|consegue) (?:me )?(?:dizer|falar|mostrar|informar))[,\s]+)+"#
        base = clean(replace(base, polite))
        base = clean(replace(base, #"\s+(?:por aqui|por ai|aqui|ai)$"#))
        base = replace(base, #"\bta\b"#, "esta")
        base = replace(base, #"guarda[- ]chuva"#, "guarda chuva")
        func matches(_ pattern: String) -> Bool { base.range(of: pattern, options: .regularExpression) != nil }
        let kind: Weather.Kind
        if matches(#"^(?:(?:qual(?: e)?(?: a)?|a) )?temperatura(?: (?:maxima|minima))?$"#)
            || matches(#"^quantos graus(?: (?:esta|estao|faz|vai fazer|esta fazendo))?$"#)
            || matches(#"^(?:esta|vai estar|esta fazendo|vai fazer) quantos graus$"#)
            || matches(#"^(?:(?:qual(?: e)?(?: a)?|a) )?(?:maxima|minima)(?: e (?:a )?(?:maxima|minima))?$"#)
            || ["esta quantos graus", "esta frio", "esta calor", "esta quente", "faz frio", "faz calor", "vai fazer frio", "vai fazer calor", "what is the temperature", "what's the temperature", "cual es la temperatura"].contains(base) {
            kind = .temperature
        } else if ["vai chover", "chove", "pode chover", "vai cair chuva", "vai ter chuva", "tem chuva", "previsao de chuva", "tem previsao de chuva", "tem chance de chuva", "ha chance de chuva", "qual a chance de chuva", "qual e a chance de chuva", "qual a chance de chover", "chance de chuva", "preciso levar guarda chuva", "preciso de guarda chuva", "precisa de guarda chuva", "precisa levar guarda chuva", "vou levar guarda chuva", "levo guarda chuva", "do i need an umbrella", "should i bring an umbrella", "necesito paraguas", "vou precisar de guarda chuva", "vou precisar levar guarda chuva", "will it rain", "va a llover"].contains(base) {
            kind = .rain
        } else if matches(#"^(?:(?:qual(?: e)?(?: [ao])?|[ao]) )?(?:clima|tempo|previsao(?: do tempo| meteorologica)?)$"#)
            || matches(#"^como (?:esta|vai estar|vai ficar|fica|ficara|vai ser|sera) o (?:tempo|clima)$"#)
            || ["como esta la fora", "weather", "weather forecast", "how is the weather", "what is the weather", "what's the weather", "what is the weather like", "what's the weather like", "pronostico del tiempo", "como esta el clima", "como esta el tiempo"].contains(base) {
            kind = .forecast
        } else if let k = vocabulary(base) { kind = k
        } else { return nil }
        // "Quando vai chover?" asks about the days to come.
        let asksWhen = base.range(of: #"\b(?:quando|que dia|quais dias|que dias|when|cuando)\b"#, options: .regularExpression) != nil
        return .weather(.init(day: day ?? (asksWhen ? .week : .today), kind: kind, city: city))
    }

    /// "E amanhã?", "e no fim de semana em Dourados?", said right after a forecast: what changes of it.
    static func follow(_ text: String, after last: Weather) -> Weather? {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
        guard let r = t.range(of: #"^(?:e|and|y)\s+"#, options: [.regularExpression, .caseInsensitive]), t.count <= 80 else { return nil }
        let rest = String(t[r.upperBound...])
        guard case .weather(let asked)? = parse("previsão " + (rest.range(of: #"^(?:em|no|na|para|pra|hoje|amanh|depois|segunda|ter|quarta|quinta|sexta|s[áa]bado|domingo|in|for|on|tomorrow|today|the|essa|esta|nessa|nesta|fim|final|semana|pr[óo]xim)"#, options: [.regularExpression, .caseInsensitive]) == nil ? "?!" : rest)) else { return nil }
        let saysWhen = when(rest)?.0 != nil
        guard saysWhen || asked.city != nil else { return nil }
        return Weather(day: saysWhen ? asked.day : last.day, kind: last.kind, city: asked.city ?? last.city)
    }

    // MARK: When

    private static let weekdays = ["domingo": 1, "segunda": 2, "terca": 3, "quarta": 4, "quinta": 5, "sexta": 6, "sabado": 7, "sunday": 1, "monday": 2, "tuesday": 3, "wednesday": 4, "thursday": 5, "friday": 6, "saturday": 7,
                                   "lunes": 2, "martes": 3, "miercoles": 4, "jueves": 5, "viernes": 6]
    private static let counts = ["dois": 2, "two": 2, "dos": 2, "tres": 3, "three": 3, "quatro": 4, "four": 4, "cuatro": 4, "cinco": 5, "five": 5, "seis": 6, "six": 6, "sete": 7, "seven": 7, "siete": 7, "dez": 10, "ten": 10, "diez": 10, "quinze": 15]
    /// The day or days asked about, and the sentence without those words. nil when two different ones are asked at once.
    private static func when(_ text: String) -> (Weather.Day?, String)? {
        let source = text.precomposedStringWithCanonicalMapping
        var t = fold(source)
        guard t.count == source.count else { return (nil, text) }
        var kept = Array(source), found: [Weather.Day] = []
        let lead = #"(?:(?:d[aeo]s?|para|pra|pro|n[ao]s?|em|durante|for|on|of|in|during|el|en)\s+)?(?:(?:a|o|as|os|the|la|el|los)\s+)?"#
        func take(_ pattern: String, _ day: (([String]) -> Weather.Day?)) {
            let r = try! NSRegularExpression(pattern: #"(?<![\p{L}\p{N}])"# + lead + "(?:" + pattern + #")(?![\p{L}\p{N}])"#)
            while let m = r.firstMatch(in: t, range: NSRange(t.startIndex..., in: t)), let range = Range(m.range, in: t) {
                let groups = (0..<m.numberOfRanges).map { Range(m.range(at: $0), in: t).map { String(t[$0]) } ?? "" }
                let from = t.distance(from: t.startIndex, to: range.lowerBound), n = t.distance(from: range.lowerBound, to: range.upperBound)
                for i in from..<(from + n) { kept[i] = " " }
                var chars = Array(t); for i in from..<(from + n) { chars[i] = " " }; t = String(chars)
                if let d = day(groups) { if !found.contains(d) { found.append(d) } }
            }
        }
        take(#"(?:proxima semana|semana que vem|semana proxima|outra semana|next week|proxima semana)"#) { _ in .nextWeek }
        take(#"(?:(?:esse|este|desse|deste|nesse|neste|proximo|this|next) )?(?:fim de semana|final de semana|fds|fin de semana|finde|weekend)(?: que vem| agora)?"#) { _ in .weekend }
        take(#"(?:(?:toda |resto d[ae] )?(?:essa|esta|dessa|desta|nessa|nesta|this|est[ae]|toda a|minha) )?(?:resto da )?(?:semana(?: toda| inteira| atual)?|week)"#) { _ in .week }
        take(#"(?:proximos|proximas|next)\s+(\d{1,2}|dois|two|dos|tres|three|quatro|four|cuatro|cinco|five|seis|six|sete|seven|siete|dez|ten|diez|quinze)\s+(?:dias|days)"#) { g in (Int(g[1]) ?? counts[g[1]]).map { .days(max(2, min(15, $0))) } }
        take(#"(\d{1,2})\s+(?:dias|days)"#) { g in Int(g[1]).map { .days(max(2, min(15, $0))) } }
        take(#"(?:proximos|next|outros) (?:dias|days)"#) { _ in .week }
        take(#"(?:depois de amanha|day after tomorrow|pasado manana)"#) { _ in .ahead(2) }
        take(#"(?:(proxim[ao]|next|this|esta|essa) )?(domingo|segunda|terca|quarta|quinta|sexta|sabado|sunday|monday|tuesday|wednesday|thursday|friday|saturday|lunes|martes|miercoles|jueves|viernes)(?:[- ]feira)?( que vem)?"#) { g in
            weekdays[g[2]].map { .weekday($0, next: g[1].hasPrefix("prox") || g[1] == "next" || !g[3].isEmpty) } }
        take(#"(?:amanha|tomorrow|manana)"#) { _ in .tomorrow }
        take(#"(?:hoje|agora|neste momento|nesse momento|today|now|right now|hoy|ahora|tonight)"#) { _ in .today }
        // Part of a day: the day is what's known.
        take(#"(?:(?:a|de|pela|n[ao]|da) )?(?:noite|tarde|manha|madrugada|tardinha|noitinha)|mais tarde|mais cedo|at night|in the (?:morning|afternoon|evening)|por la (?:noche|tarde|manana)"#) { _ in nil }
        guard found.count <= 1 || (found.count == 2 && found.contains(.today) && found.contains(.week)) else { return nil }
        return (found.contains(.week) ? .week : found.first, String(kept))
    }

    // MARK: Where

    private enum Where { case here, nowhere, named(String) }
    /// A place has a name: words that only point at something ("essa semana", "o mês que vem") never are one.
    private static func place(_ raw: String) -> Where {
        let name = raw.replacingOccurrences(of: #"^(?:a |o )?(?:cidade|city|ciudad|municipio|capital) (?:de |do |da |of )(?=\S)"#, with: "", options: [.regularExpression, .caseInsensitive])
        let words = fold(name).split { !$0.isLetter && !$0.isNumber }.map(String.init)
        guard !words.isEmpty else { return .nowhere }
        let here: Set<String> = ["minha", "nossa", "meu", "aqui", "ca", "cidade", "regiao", "bairro", "casa", "local", "lugar", "onde", "eu", "moro", "estou", "to", "estamos", "atual", "mesma", "mesmo", "salva", "configurada", "dos", "ajustes", "my", "city", "here", "home", "mi", "ciudad", "nos", "a", "o", "da", "de", "do", "que", "em", "por", "perto", "mim"]
        if words.allSatisfy(here.contains) { return .here }
        let time: Set<String> = ["essa", "esse", "esta", "este", "isso", "isto", "aquilo", "ele", "ela", "semana", "mes", "ano", "meses", "dia", "dias", "hora", "horas", "agora", "depois", "mais", "tarde", "cedo", "noite", "manha", "que", "vem", "proximo", "proxima", "proximos", "proximas", "fim", "final", "inicio", "comeco", "meio", "resto", "feriado", "feriados", "natal", "carnaval", "pascoa", "verao", "inverno", "outono", "primavera", "ferias", "prova", "todo", "toda", "inteiro", "inteira", "de", "do", "da", "dos", "das", "o", "a", "os", "as", "no", "na",
            "janeiro", "fevereiro", "marco", "abril", "maio", "junho", "julho", "agosto", "setembro", "outubro", "novembro", "dezembro", "month", "year", "this", "next", "the", "christmas", "summer", "winter"]
        return words.allSatisfy(time.contains) ? .nowhere : .named(name)
    }

    /// Only words about the weather, and small ones around them: asked in any order, it's still that question.
    private static func vocabulary(_ base: String) -> Weather.Kind? {
        let rain: Set<String> = ["chuva", "chuvas", "chover", "chove", "chovendo", "choveu", "temporal", "tempestade", "rain", "raining", "rainy", "umbrella", "lluvia", "llover", "llueve"]
        let heat: Set<String> = ["temperatura", "temperaturas", "graus", "frio", "calor", "quente", "esfriar", "esquentar", "esfria", "esquenta", "maxima", "minima", "casaco", "blusa", "agasalho", "temperature", "degrees", "hot", "cold", "warm", "jacket", "grados"]
        let sky: Set<String> = ["previsao", "tempo", "clima", "sol", "ensolarado", "nublado", "meteorologica", "meteorologia", "weather", "forecast", "sunny", "cloudy", "tiempo", "pronostico"]
        let small: Set<String> = ["qual", "quais", "e", "eh", "a", "o", "as", "os", "do", "da", "de", "dos", "das", "um", "uma", "como", "vai", "vao", "estar", "esta", "estao", "ta", "fica", "ficar", "ficara", "sera", "ser", "fazer", "faz", "fazendo", "ter", "tem", "tera", "ha", "vou", "preciso", "precisar", "precisarei", "levar", "quantos", "para", "pra", "me", "mim", "diz", "diga", "fala", "fale", "mostra", "mostre", "ver", "saber", "quero", "queria", "gostaria", "chance", "chances", "possibilidade", "probabilidade", "risco", "vem", "cair", "pode", "la", "fora", "que", "quando", "dia", "dias", "eu", "sobre", "com", "guarda", "muito", "muita", "bom", "boa", "ruim", "melhor", "mais", "se", "sera", "nusy", "em", "no", "na", "completa", "geral", "media", "alguma", "algum",
            "what", "whats", "s", "is", "the", "will", "it", "be", "like", "how", "for", "gonna", "going", "to", "there", "does", "look", "tell", "show", "when", "do", "i", "need", "an", "cual", "el", "los", "hace", "va", "hara", "esta", "cuando"]
        let words = base.split { !$0.isLetter && !$0.isNumber }.map(String.init)
        guard (1...16).contains(words.count), words.allSatisfy({ rain.contains($0) || heat.contains($0) || sky.contains($0) || small.contains($0) || Int($0) != nil }) else { return nil }
        // "Que dia bom", "um tempo": a weather word that is only small talk isn't enough by itself.
        if words.contains(where: rain.contains) { return .rain }
        if words.contains(where: heat.contains) { return words.filter { $0 != "que" && $0 != "muito" }.count < 2 ? nil : .temperature }
        guard words.contains(where: sky.contains), words != ["sol"], words != ["tiempo"], !words.contains("um"), !words.contains("uma") else { return nil }
        return .forecast
    }
}
