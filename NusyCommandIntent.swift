import Foundation

/// Explicit supported compositions; query text stays data, including accents and conjunctions.
enum NusyCommandIntent: Equatable {
    case convert(String), randomNumber(Int, Int), coinFlip
    case openGoogle, openSpotify, openYouTube, youtubeMusic(String?), openApp(String)
    case webSearch(String), spotifySearch(String), youtubeSearch(String), spotifyPlay, calculate(String), help, unsupported
    case music(Music)

    /// "Toca músicas do The Weeknd".
    struct Music: Equatable {
        enum Kind: Equatable { case any, artist, song, album, playlist }
        let query: String, kind: Kind
        /// "Abre o Spotify e toca…": then it comes to the front too.
        var opens = false
    }

    static func normalized(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil).lowercased()
    }
    private static func elsewhere(_ rest: String, but service: String) -> Bool {
        let named = normalized(rest).range(of: #"\b(?:no|na|on|en|in)\s+(?:o\s+|a\s+)?(youtube|google|spotify)\b"#, options: .regularExpression)
        return named.map { !normalized(rest)[$0].hasSuffix(service) } ?? false
    }
    private static func capture(_ text: String, _ pattern: String) -> String? {
        let regex = try! NSRegularExpression(pattern: pattern, options: [.caseInsensitive])
        guard let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let range = Range(match.range(at: 1), in: text) else { return nil }
        return String(text[range]).trimmingCharacters(in: .whitespacesAndNewlines)
    }
    static func prepared(_ input: String) -> String {
        var text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        // Spanish opens questions and exclamations: "¿qué hora es?" is "qué hora es".
        text = text.replacingOccurrences(of: #"^[¿¡]+\s*"#, with: "", options: .regularExpression)
        text = text.replacingOccurrences(of: #"^(?:(?:nusy|nuzi|nuse|ah|ahh|hum|ok)[,\s]+)+"#, with: "", options: [.regularExpression, .caseInsensitive])
        text = text.replacingOccurrences(of: #"^(?:(?:por favor|voce pode|você pode|pode|poderia|eu quero que|quero que|eu queria que|queria que|gostaria que)(?:\s+(?:voce|você))?\s+)+"#, with: "", options: [.regularExpression, .caseInsensitive])
        text = text.replacingOccurrences(of: #",?\s+por favor[.!?]*$"#, with: "", options: [.regularExpression, .caseInsensitive])
        // As it's typed in a hurry or written by dictation.
        text = text.replacingOccurrences(of: #"\b(?:e?spot[iy]f[iy]?|spotfy|spotfi|spotifai|spotifay|espotifai|espotefai|spotefy|spottify|spotifiy)\b"#, with: "Spotify", options: [.regularExpression, .caseInsensitive])
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: #"[.!?]+$"#, with: "", options: .regularExpression)
    }
    static func parse(_ input: String) -> Self? {
        let text = prepared(input)
        let folded = normalized(text)
        if ["cara ou coroa", "jogar moeda", "jogue uma moeda", "flip a coin"].contains(folded) { return .coinFlip }
        if let conversion = NusyConversion.parse(text) { _ = conversion; return .convert(text) }
        if let range = capture(folded, #"^(?:sortear|sorteia|sorteie)\s+(?:um\s+)?n[uú]mero\s+(?:de|entre)\s+(-?\d+\s+(?:a|e|ate)\s+-?\d+)$"#) {
            let limits = range.components(separatedBy: .whitespaces).compactMap(Int.init)
            guard limits.count == 2, limits[0] <= limits[1], limits.allSatisfy({ abs(Double($0)) <= 1_000_000_000 }) else { return .unsupported }
            return .randomNumber(limits[0], limits[1])
        }
        // Money changes every day: that's a question, not a fixed conversion.
        let money = folded.range(of: #"\b(dolar|dolares|real|reais|euro|euros|libras? esterlinas?|iene|ienes|peso|pesos|bitcoin|dollars?)\b"#, options: .regularExpression) != nil
        if !money, folded.hasPrefix("converter ") || folded.hasPrefix("converta ") || folded.hasPrefix("converte ") { return .unsupported }
        if ["ajuda", "help", "exemplos", "o que posso pedir", "o que voce faz", "como usar", "ayuda"].contains(folded) { return .help }
        if folded.range(of: #"^(?:(?:da|dar|de)\s+(?:o\s+)?play|play|toca|tocar|reproduz|reproduzir|retoma|retomar|continua|continuar)\s+(?:a\s+musica\s+)?(?:(?:no|o|on|en)\s+)?spotify$"#, options: .regularExpression) != nil { return .spotifyPlay }
        if let math = capture(text, #"^(?:calcula|calcular|calcule|quanto [eé] que [eé]|quanto [eé]|fa[çc]a uma conta(?: de)?|faz uma conta(?: de)?|calcule a conta(?: de)?|calculate|what(?:['’]s| is)|how much is)\s+(.+)$"#), !["quanto", "what", "how"].contains(where: folded.hasPrefix) || NusyAIPlan.isArithmetic(math) { return .calculate(math) }
        if folded.range(of: #"^[0-9\s.,()+*/%×÷−xX^√²³-]+$"#, options: .regularExpression) != nil,
           folded.contains(where: \.isNumber), folded.contains(where: { "+-*/%×÷−xX^√²³".contains($0) }) { return .calculate(text) }
        // "200 menos 15%", "12 vezes 8": the whole of it, nothing else around.
        if folded.range(of: #"^-?[0-9.,]+\s*%?(?:\s+(?:mais|menos|vezes|x|dividido por|multiplicado por|plus|minus|times|divided by)\s+-?[0-9.,]+\s*%?)+$"#, options: .regularExpression) != nil { return .calculate(text) }
        // "Raiz quadrada de 144", "2 elevado a 10", "9 ao quadrado": arithmetic said in words.
        if folded.range(of: #"^(?:a )?(?:raiz quadrada|raiz|square root|raiz cuadrada)(?: de| of)? [0-9(]|^[0-9.,]+ (?:elevad[oa] a|elevad[oa] ao|ao quadrado$|ao cubo$|squared$|cubed$|to the power of)"#, options: .regularExpression) != nil { return .calculate(text) }
        let open = #"(?:abre|abrir|abra|open|inicia|iniciar)\s+(?:(?:o|a)\s+)?"#
        // YouTube Music has no way to be told to play: its own search opens, with the song in it.
        if folded.range(of: "^" + open + "youtube music$", options: .regularExpression) != nil { return .youtubeMusic(nil) }
        if let query = capture(text, #"^(?:toca|tocar|toque|play|reproduz|reproduzir|pon|poe|p[oõ]e|bota|coloca|pesquisa|pesquisar|pesquise|busca|busque|procura|procure|search(?: for)?)\s+(.+?)\s+(?:no|on|en)\s+(?:o\s+)?youtube music$"#) { return .youtubeMusic(query) }
        if let m = music(text) { return .music(m) }
        if normalized(text).range(of: "^" + open + "google$", options: .regularExpression) != nil { return .openGoogle }
        if normalized(text).range(of: "^" + open + "spotify$", options: .regularExpression) != nil { return .openSpotify }
        let search = #"(?:pesquisa|pesquisar|pesquise|procura|procurar|procure|busca|buscar|busque|search)(?:\s+por)?\s+"#
        if let query = capture(text, "^" + search + #"(.+?)\s+(?:no|na|on|en)\s+spotify$"#) { return .spotifySearch(query) }
        if let query = capture(text, #"^(?:toca|tocar|reproduz|reproduzir|play)\s+(.+?)\s+(?:no|on|en)\s+spotify$"#) { return .spotifySearch(query) }
        if let query = capture(text, "^" + search + #"(.+?)\s+(?:no|on|en)\s+youtube$"#) { return .youtubeSearch(query) }
        if let query = capture(text, #"^(?:pesquisa|pesquisar|pesquise|busca|busque|procura|procure|search)\s+(?:no|on|en)\s+youtube\s+(?:por\s+)?(.+)$"#) { return .youtubeSearch(query) }
        if let query = capture(text, #"^(?:pesquisa|pesquisar|pesquise|busca|busque|procura|procure|search)\s+(?:no|on|en)\s+google\s+(?:por\s+)?(.+)$"#) { return .webSearch(query) }
        if let query = capture(text, "^youtube[:, ]+" + search + "(.+)$") { return .youtubeSearch(query) }
        if let rest = capture(text, "^" + open + #"youtube\s+(?:e|and|y)\s+(.+)$"#) {
            // "Abre o Youtube e pesquisa no YouTube…" names somewhere else: better to ask than search the wrong place.
            if elsewhere(rest, but: "youtube") { return .unsupported }
            if let query = capture(rest, "^" + search + "(.+)$") { return .youtubeSearch(query) }
            return .unsupported
        }
        if folded.range(of: "^" + open + "youtube$", options: .regularExpression) != nil { return .openYouTube }

        if let rest = capture(text, "^" + open + #"google\s+(?:e|and|y)\s+(.+)$"#) {
            // "Abre o Google e pesquisa no YouTube…" names somewhere else: better to ask than search the wrong place.
            if elsewhere(rest, but: "google") { return .unsupported }
            if let query = capture(rest, "^" + search + "(.+)$") { return .webSearch(query) }
            return .unsupported
        }
        if let rest = capture(text, "^" + open + #"spotify\s+(?:e|and|y)\s+(.+)$"#) {
            // "Abre o Spotify e pesquisa no YouTube…" names somewhere else: better to ask than search the wrong place.
            if elsewhere(rest, but: "spotify") { return .unsupported }
            let play: Set<String> = ["play", "dar play", "da play", "dar o play", "da o play", "play musica", "dar play na musica", "da play na musica", "tocar", "toca", "tocar musica", "tocar a musica", "reproduzir", "reproduzir a musica", "play music"]
            if play.contains(normalized(rest)) { return .spotifyPlay }
            if let query = capture(rest, "^" + search + #"(.+?)(?:\s+(?:no|on|en)\s+spotify)?$"#) { return .spotifySearch(query) }
            if let query = capture(rest, #"^(?:dar\s+play|d[aá]\s+play|tocar|toca|reproduzir|play|abrir|abre)(?:\s+(?:a|na))?(?:\s+m[uú]sica)?(?:\s+(?:do|de|da))?\s+(.+)$"#),
               !["musica", "a musica", "na musica"].contains(normalized(query)) { return .spotifySearch(query) }
            return .unsupported
        }
        // A trailing joiner is unfinished; do not degrade it to opening an app.
        if normalized(text).range(of: "^" + open + #"(?:spotify|google|youtube)\s+(?:e|and|y)(?:\s|$)"#, options: .regularExpression) != nil { return .unsupported }
        if let app = capture(text, "^" + open + "(.+)$") {
            let name = app.replacingOccurrences(of: #"^(?:app|aplicativo|aplica[çc][aã]o)\s+"#, with: "", options: [.regularExpression, .caseInsensitive])
            return name.isEmpty ? .unsupported : .openApp(name)
        }
        return nil
    }
    private static func music(_ text: String) -> Music? {
        let lead = #"^(?:((?:abre|abrir|abra|open|inicia|inicie|iniciar)\s+(?:(?:o|a|no|el|the)\s+)?spotify)\s*(?:,|\be\b|\band\b|\by\b|\bpara\b|\bpra\b)*\s*)?"#
        let want = #"(?:(?:eu\s+)?(?:quero|queria|gostaria de|vamos|posso|want to|quiero)\s+)?(?:me\s+)?"#
        let strong = "toca|toque|tocar|tocando|play|reproduz|reproduza|reproduzir|ouvir|ouve|escutar|escuta|listen to|pon|reproduce"
        let weak = "bota|bote|botar|coloca|coloque|colocar|p[oõ]e|ponha|solta|solte|manda|d[aá] (?:o )?play(?: em| na| no| nas| nos)?|dar (?:o )?play(?: em| na| no| nas| nos)?|abr(?:e|ir|a) (?:em|na|no)"
        let pattern = lead + want + "(?:(\(strong))|(\(weak)))" + #"(?:\s+(?:(?:pra|para)\s+(?:tocar|mim|n[oó]s|eu ouvir)|a[ií]|agora))?\s+(.+?)(?:\s+(?:no|na|on|en|pelo|in)\s+spotify)?$"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
              let m = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
        func group(_ i: Int) -> String { Range(m.range(at: i), in: text).map { String(text[$0]) } ?? "" }
        let opens = !group(1).isEmpty, isWeak = !group(3).isEmpty
        var rest = group(4).trimmingCharacters(in: CharacterSet(charactersIn: " ,.!?\"“”'"))
        let saysSpotify = normalized(text).contains("spotify")
        var kind = Music.Kind.any, thing = false
        // What kind of thing, and whether it's by someone.
        let article = #"(?:(?:a|as|o|os|uma|umas|um|uns|algumas?|alguns|todas|todos|the|some|la|las|el|minha|meu)\s+)*"#
        if let t = try? NSRegularExpression(pattern: "^" + article + #"(m[uú]sicas?|can[cç][aã]o|can[cç][oõ]es|som|sons|songs?|hits?|sucessos?|canci[oó]n(?:es)?|[aá]lbum|disco|banda|cantora?|artista|grupo|playlist|algo|alguma coisa|something)\b\s*((?:chamad[ao]|d[aeo]s?|by|from|com)\b)?\s*(.*)$"#, options: [.caseInsensitive]),
           let q = t.firstMatch(in: rest, range: NSRange(rest.startIndex..., in: rest)) {
            func part(_ i: Int) -> String { Range(q.range(at: i), in: rest).map { String(rest[$0]) } ?? "" }
            let word = normalized(part(1)), link = normalized(part(2)), by = !link.isEmpty && !link.hasPrefix("chamad"), after = part(3)
            // "Toca uma música" is just play.
            guard !after.isEmpty else { return nil }
            thing = true
            switch word {
            case "album", "disco": kind = .album
            case "banda", "cantor", "cantora", "artista", "grupo": kind = .artist
            case "playlist": kind = .playlist
            case "algo", "alguma coisa", "something": guard by else { return nil }; kind = .artist
            default: kind = by ? .artist : .song
            }
            rest = after
        } else {
            rest = rest.replacingOccurrences(of: #"^(?:o|a|os|as)\s+(?=(?:novo|nova)\s)"#, with: "", options: [.regularExpression, .caseInsensitive])
        }
        guard !isWeak || thing || opens || saysSpotify else { return nil }
        let f = normalized(rest)
        guard !f.isEmpty, f.count <= 120,
              f.range(of: #"^(?:(?:a|o|as|os)\s+)?(?:proxim[ao]|anterior|musicas?|de novo|novamente|outra vez|mais (?:alto|baixo)|iss[oa]|ess[ea]|est[ea]|aleatori[ao]|campainha|alarme|timer|volume|som|spotify|youtube|tudo|agora|again|next|previous|it|this)\b"#, options: .regularExpression) == nil,
              f.range(of: #"\b(?:no|na|do|en|on)\s+(?:youtube|apple music|deezer|netflix|safari|chrome|tv|alexa)$"#, options: .regularExpression) == nil else { return nil }
        // A style isn't an artist: Spotify's own search knows its playlists.
        if f.range(of: #"^(?:rock|pop|sertanejo|funk|mpb|samba|pagode|forro|lo ?-?fi|jazz|blues|classica|eletronica|trap|rap|hip ?-?hop|gospel|reggae|axe|metal|indie|piseiro|bossa nova|k-?pop|house|techno|calma|animada|relaxante|para (?:estudar|dormir|treinar))\b(?!\s+\w+\s+\w)"#, options: .regularExpression) != nil { kind = .playlist }
        // "Blinding Lights do The Weeknd": the words are enough to find it.
        return Music(query: rest, kind: kind, opens: opens)
    }

    static func youtubeMusicURL(_ query: String?) -> URL {
        var url = URLComponents(string: "https://music.youtube.com/")!
        if let query { url.path = "/search"; url.queryItems = [.init(name: "q", value: query)] }
        return url.url!
    }
    static func youtubeURL(_ query: String) -> URL {
        var url = URLComponents(string: "https://www.youtube.com/results")!
        url.queryItems = [.init(name: "search_query", value: query)]
        return url.url!
    }
    static func webURL(_ query: String) -> URL {
        var url = URLComponents(string: "https://www.google.com/search")!
        url.queryItems = [.init(name: "q", value: query)]
        return url.url!
    }
    static func spotifyWebURL(_ query: String) -> URL {
        URL(string: "https://open.spotify.com/search/" + query.addingPercentEncoding(withAllowedCharacters: .alphanumerics)!)!
    }
    static func spotifyURL(_ query: String) -> URL {
        let encoded = query.addingPercentEncoding(withAllowedCharacters: .alphanumerics)!
        return URL(string: "spotify:search:" + encoded)!
    }
}
