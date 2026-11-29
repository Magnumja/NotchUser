import Foundation

/// "Me traz o arquivo X que está em Downloads", "abre a pasta Y", "o que está rodando no terminal":
/// read here, done on this Mac, with no AI involved.
enum NusyFileIntent: Equatable {
    struct Place: Equatable { var name: String }
    case bring(query: String, place: Place?)
    case openFolder(String)
    case terminal
    /// "Abre o pdf de LFA"; and the ones left out of the last answer ("traz o outro").
    case openFile(query: String, place: Place?), others
    /// Tidying a folder: first only what it would do; then, said on purpose, doing it or undoing it.
    case organize(String, by: [NusyTidy.Group], deep: Bool), confirm, undo
    /// "Cria a pasta Faculdade em Documentos com subpastas LFA e Cálculo"
    case create(names: [String], inside: String?, subs: [String])
    /// "Move os pdfs de LFA para a pasta Faculdade/LFA"; "renomeia a pasta X para Y"
    case move(what: String, from: String?, to: String), rename(what: String, to: String, folder: Bool)
    /// "O que está ocupando espaço em Downloads"; "o que tem na pasta X"
    case large(String?), list(String)
    /// "Acha os arquivos repetidos em Downloads"; "manda pro lixo os instaladores de Downloads"
    case duplicates(String), trash(what: String, from: String?)

    /// What it was said to be called, when it's a thing to look for.
    var named: String? {
        switch self {
        case .bring(let q, _), .openFile(let q, _), .openFolder(let q), .list(let q): return q
        case .trash(let w, _): return w
        default: return nil
        }
    }
    private static func fold(_ s: String) -> String {
        s.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: " ,.!?"))
    }
    private static func groups(_ text: String, _ pattern: String) -> [String]? {
        let r = try! NSRegularExpression(pattern: pattern)
        guard let m = r.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
        return (1..<m.numberOfRanges).map { Range(m.range(at: $0), in: text).map { String(text[$0]) } ?? "" }
    }

    private static let verbs = "traz|traga|trazer|trouxe|pega|pegue|pegar|busca|busque|buscar|acha|ache|achar|encontra|encontre|encontrar|procura|procure|procurar|coloca|coloque|bota|localiza|localize|separa|separe|bring|get|fetch|find|trae|traeme|trae me|encuentra"
    /// Wanting only counts with the kind of thing said ("quero o pdf…"): "quero um café" isn't a file.
    private static let wanting = "quero|queria|preciso|preciso de|manda|mande|mandar|da|de|passa|passe|mostra|mostre|cade|onde (?:esta|ta|ficou|foi parar)|tem|need|want|show|give|where is|where's|donde esta|quiero|necesito|muestra"
    private static let opening = "abre|abra|abrir|open|abreme"
    private static let things = "arquivo|arquivos|documento|documentos|file|files|document|archivo|foto|fotos|imagem|imagens|print|captura|planilha|planilhas|apresentacao|slides|slide|video|audio|gravacao|pdf|pdfs|word|docx?|excel|xlsx?|csv|powerpoint|pptx?|zip|txt|png|jpe?g|photo|image|spreadsheet|presentation"
    /// Said without any verb, these can only be files.
    private static let plain = "arquivo|arquivos|documento|documentos|planilha|planilhas|apresentacao|slides|pdf|pdfs|word|docx?|excel|xlsx?|csv|powerpoint|pptx?|file|files|document|spreadsheet|presentation"
    private static let shelf = #"(?:na|pra|para a|pra a|no|on the|to the|en la|a la) (?:prateleira|bandeja|shelf|estante)"#
    private static let articles = "(?:(?:o|a|os|as|um|uma|the|my|el|la|meu|minha|meus|minhas|mi|do|da|de|aquele|aquela|esse|essa|algum|alguma) )*"

    static func parse(_ input: String) -> Self? {
        var t = fold(input)
        guard !t.isEmpty, t.count <= 200,
              t.range(of: #"^(?:nao|no|nunca|never|don t|dont|don't)\b"#, options: .regularExpression) == nil else { return nil }
        if let tidy = tidy(input) { return tidy }
        // Spoken names: "relatorio ponto pdf".
        t = t.replacingOccurrences(of: #" ponto (?=[a-z0-9]{2,5}\b)"#, with: ".", options: .regularExpression)

        if t.range(of: #"^(?:o que (?:esta|ta) rodando|o que (?:esta|ta) acontecendo no terminal|como (?:esta|ta|estao|tao) (?:o terminal|meu terminal|os builds|o build|meus agentes|os agentes)|(?:status|monitora|monitore|monitorar|olha|olhe) (?:do |o |no )?(?:meu )?terminal|o que (?:os|meus) agentes (?:estao|tao) fazendo|what's running|whats running|what is running|terminal status|que se esta ejecutando)(?: no terminal| in the terminal| no mac)?$"#,
                   options: .regularExpression) != nil { return .terminal }

        if t.range(of: #"^(?:confirma|confirmo|confirmar|confirm|confirmado|sim|yes|si|ok|okay|pode|pode sim|isso|manda ver|vai|faz isso|faca isso|go ahead|adelante|sim,? (?:pode )?(?:organiza|organizar|mover)|pode (?:organizar|mover|fazer)|(?:confirma|confirmar) a organizacao|puedes organizar)$"#, options: .regularExpression) != nil { return .confirm }
        if t.range(of: #"^(?:desfaz|desfaca|desfazer|undo|deshacer|deshaz)(?: (?:a organizacao|a arrumacao|isso|the tidying|la organizacion))?$"#, options: .regularExpression) != nil { return .undo }
        if let o = organize(t) { return o }

        if let g = groups(t, #"^(?:abre|abra|abrir|open|mostra|mostre|abreme) (?:a |o |the |la )?(?:pasta|folder|carpeta) (?:de |do |da |dos |das )?(.+)$"#) { return .openFolder(g[0]) }

        let verb = "(?:\(verbs)|\(wanting)|\(opening))"
        if t.range(of: "^(?:me )?(?:\(verbs)|\(wanting)) (?:pra mim |me )?(?:o outro|a outra|os outros|as outras|os demais|the other|the others|el otro|los otros|todos|all)$", options: .regularExpression) != nil { return .others }

        // What surrounds the request, at both ends.
        t = t.replacingOccurrences(of: #"^(?:(?:ei|hey|oi|ola|nusy|nuzi|por favor|please|voce|tu|pode|poderia|consegue|can you|could you|puedes|eu)[ ,]+)+"#, with: "", options: .regularExpression)
        let onShelf = t.range(of: shelf + "$", options: .regularExpression) != nil
        if onShelf { t = fold(t.replacingOccurrences(of: ",? ?" + shelf + "$", with: "", options: .regularExpression)) }
        t = fold(t.replacingOccurrences(of: #"(?:,? (?:por favor|please|por gentileza|pra mim|para mim|for me|aqui|ai|agora|now|(?:d?o|n?o) (?:meu )?mac))+$"#, with: "", options: .regularExpression))
        // "o trabalho de redes em pdf"
        var trailing = ""
        if let g = groups(t, "^(.+?) (?:em|no formato|in|en|como) (?:formato )?(pdf|word|docx?|excel|xlsx?|csv|powerpoint|pptx?|zip|txt|png|jpe?g)$") { t = g[0]; trailing = g[1] }

        let name = "(?:(?:chamado|chamada|que se chama|com (?:o )?nome(?: de)?|de nome|sobre|do|da|dos|das|de|called|named|about|of|llamado|para|pra|com) )?"
        let spoken = groups(t, "^(?:me )?(\(verb)) (?:pra mim |para mim |me |for me )?" + articles + "(?:(\(things)) )?" + name + articles + "(.+)$")
        let bare = spoken == nil || spoken![1].isEmpty ? groups(t, "^(arquivo|planilha|apresentacao|slides|pdf|docx?|xlsx?|pptx?|file) (?:do|da|de|dos|das|sobre|chamado|of|about|del) " + articles + "(.+)$") : nil
        guard let g = bare.map({ ["", $0[0], $0[1]] }) ?? spoken else { return nil }
        var thing = g[1]
        if !trailing.isEmpty, thing.isEmpty || thing.hasPrefix("arquivo") || thing.hasPrefix("file") || thing.hasPrefix("documento") { thing = trailing }
        let rest = g[2]
        func said(_ list: String) -> Bool { g[0].range(of: "^(?:" + list + ")$", options: .regularExpression) != nil }
        // Without "arquivo", "na prateleira" or a file name ("nota.pdf"), it may be a web search or something else.
        let looksLikeFile = rest.range(of: #"\.[a-z0-9]{2,5}\b"#, options: .regularExpression) != nil
        guard !thing.isEmpty || (onShelf && said(verbs)) || (looksLikeFile && !said(opening)) else { return nil }
        // "Quero um vídeo de gatos" and "abre o Photo Booth" aren't about this Mac's files.
        let document = thing.range(of: "^(?:\(plain)|foto|imagem)$", options: .regularExpression) != nil && !(said(opening) && ["word", "excel", "powerpoint"].contains(thing))
        if said(wanting) && thing.range(of: "^(?:\(plain))$", options: .regularExpression) == nil && !looksLikeFile { return nil }
        if said(opening) && !document { return nil }
        // "pesquisa … no youtube" and the like are never a place on this Mac.
        guard rest.range(of: #" (?:no|na|on|en|in) (?:youtube|google|spotify|internet|web|safari|chrome|drive|dropbox)$"#, options: .regularExpression) == nil else { return nil }

        var query = rest, place: Place?
        let where_ = #"^(.+?),? (?:que (?:esta|ta|fica|ficou|eu deixei|deixei) |that is |that's |que esta )?(?:(?:na|da|in|from|en|de|em) (?:minha |my |mi )?(?:pasta|folder|the folder|la carpeta|carpeta) (?:de |do |da |dos |das )?|(?:em|no|na|nos|nas|dos|do|da|de|in|from|en) (?:meus |minha |meu |minhas |my |mis )?(?=(?:downloads?|transferencias|documentos|documents|desktop|mesa|area de trabalho|escritorio|imagens|fotos|pictures|filmes|videos|movies|musicas|musica|music)$))(.+)$"#
        if let p = groups(query, where_) { query = p[0]; place = Place(name: p[1]) }
        // The kind helps to find it ("arquivo" says nothing).
        if !thing.isEmpty, !["arquivo", "arquivos", "file", "files", "archivo"].contains(thing), !query.split(separator: " ").contains(Substring(thing)) { query += " " + thing }
        query = fold(query)
        guard !query.isEmpty, !NusyFileMatch(query).words.isEmpty else { return nil }
        return said(opening) ? .openFile(query: query, place: place) : .bring(query: query, place: place)
    }

    /// Folders everyone has, as people write them (typed in a hurry too: "dowloads").
    static let folders = ["downloads", "download", "transferencias", "descargas", "documentos", "documents", "desktop", "mesa", "area de trabalho", "escritorio", "imagens", "fotos", "pictures"]
    static func known(_ name: String) -> String? {
        let n = fold(name)
        if folders.contains(n) { return n == "download" ? "downloads" : n }
        guard n.count >= 7 else { return nil }
        return folders.filter { $0.count >= 8 }.map { ($0, distance(n, $0)) }.filter { $0.1 <= 2 }.min { $0.1 < $1.1 }.map { $0.0 == "download" ? "downloads" : $0.0 }
    }
    private static func distance(_ a: String, _ b: String) -> Int {
        let a = Array(a), b = Array(b)
        var row = Array(0...b.count)
        for i in 1...max(1, a.count) where i <= a.count {
            var last = row[0]; row[0] = i
            for j in 1...b.count {
                let now = min(row[j] + 1, row[j - 1] + 1, last + (a[i - 1] == b[j - 1] ? 0 : 1))
                last = row[j]; row[j] = now
            }
        }
        return row[b.count]
    }

    // MARK: Folders. Read from the words as they were written: names keep their capitals and accents.

    private static func tidy(_ input: String) -> Self? {
        let t = input.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: " ,.!?"))
            .replacingOccurrences(of: #"^(?:(?:ei|hey|nusy|nuzi|por favor|please|você|voce|pode|poderia|consegue|can you|could you|puedes|eu|quero que(?: você| voce)?|preciso que(?: você| voce)?)[ ,]+)+"#, with: "", options: [.regularExpression, .caseInsensitive])
            .replacingOccurrences(of: #"(?:,? (?:por favor|please|pra mim|para mim|for me|no meu mac|no mac))+$"#, with: "", options: [.regularExpression, .caseInsensitive])
        guard !t.isEmpty, t.count <= 300 else { return nil }
        func g(_ pattern: String) -> [String]? {
            guard let r = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
                  let m = r.firstMatch(in: t, range: NSRange(t.startIndex..., in: t)) else { return nil }
            return (1..<m.numberOfRanges).map { Range(m.range(at: $0), in: t).map { String(t[$0]) } ?? "" }
        }
        let the = "(?:(?:a|o|as|os|uma|um|duas|dois|três|tres|minha|meu|minhas|meus|nova|novas|novo|the|my|new|two|three|la|el|mi|una|un) )*"

        // Creating
        if let m = g("^(?:cria|crie|criar|faz|faça|faca|fazer|create|make|crea|crear) " + the + "((?:sub[- ]?)?(?:pastas?|folders?|carpetas?)) (?:chamadas? |com (?:o )?nomes? (?:de )?|de nome |called |named |llamadas? |nova )?(.+)$") {
            let plural = m[0].lowercased().hasSuffix("s")
            var rest = m[1], subs: [String] = [], inside: String?
            if let c = split(rest, #"^(.+?),? (?:com|contendo|e dentro (?:dela|delas)|with|con) (?:as |os |the )?(?:(?:sub[- ]?)?(?:pastas?|folders?|carpetas?)|subfolders?)(?: chamadas?| named)? (.+)$"#) {
                rest = c[0]
                // "…com subpastas A e B em Documentos"
                var tail = c[1]
                if let q = place(tail) { tail = q.0; inside = q.1 }
                subs = NusyTidy.names(tail)
                guard !subs.isEmpty else { return nil }
            }
            if inside == nil, let q = place(rest) { rest = q.0; inside = q.1 }
            let names = plural ? NusyTidy.names(rest) : (NusyTidy.parts(rest).map { [$0.joined(separator: "/")] } ?? [])
            guard !names.isEmpty, names.count <= 20, subs.count <= 30 else { return nil }
            return .create(names: names, inside: inside, subs: subs)
        }
        // Renaming
        if let m = g("^(?:renomeia|renomeie|renomear|muda o nome d[aeo]|mude o nome d[aeo]|mudar o nome d[aeo]|troca o nome d[aeo]|rename|renombra) " + the + "((?:sub)?pasta|folder|carpeta|arquivo|file|documento|pdf|planilha|foto|archivo)?(?: (?:chamad[ao] |d[aeo] ))? ?(.+?) (?:para|pra|to|como|as|por) (.+)$"),
           !m[1].isEmpty, let to = NusyTidy.name(m[2]) {
            let kind = fold(m[0])
            return .rename(what: kind == "pdf" ? m[1] + " pdf" : m[1], to: to, folder: ["pasta", "subpasta", "folder", "carpeta"].contains(kind))
        }
        // Moving: only to a folder that is said to be one, or one everybody has.
        let move = "^(?:move|mova|mover|coloca|coloque|colocar|joga|jogue|bota|bote|põe|poe|ponha|leva|leve|guarda|guarde|guardar|transfere|transfira|put|mueve|mover|pon) "
        if let m = g(move + #"(.+) (?:para|pra|na|no|nas|nos|em|dentro d[aeo]s?|to|into|in|en|a(?= (?:la|mi|el) )) (?:a |o |as |os |minha |meu |the |my |la |mi )*(?:(?:sub[- ]?)?(?:pasta|folder|carpeta)) (?:d[aeo]s? |chamada |de nome |called )?(.+)$"#) {
            return moving(m[0], m[1])
        }
        if let m = g(move + #"(.+) (?:para|pra|na|no|nas|nos|em|to|into|in|en|a(?= (?:la|mi|el) )) (?:a |o |as |os |minha |meu |meus |the |my |la |mi |mis )*(.+)$"#), known(m[1].split(separator: "/").first.map(String.init) ?? "") != nil {
            return moving(m[0], m[1])
        }
        // To the Trash: copies, or what was said. Never everything at once.
        let trash = #"(?:(?:pro|para o|pra|para a|no|na|à|a|to the|in the|into the|a la|en la) (?:lixo|lixeira|trash|bin|papelera))"#
        let away = "(?:manda|mande|mandar|joga|jogue|jogar|move|mova|mover|coloca|coloque|bota|bote|põe|poe|ponha|leva|leve|send|put|throw|tira|mueve|manda) "
        let erase = "(?:apaga|apague|apagar|exclui|exclua|excluir|deleta|delete|deletar|remove|remova|remover|elimina|elimine|eliminar|limpa|limpe|limpar|joga fora|jogue fora|borra)"
        let copies = #"(?:arquivos? |files? |archivos? |itens )?(?:duplicad[oa]s?|repetid[oa]s?|duplicates?|(?:em )?duplicidade)(?: files?)?"#
        let somewhere = #"(?: (?:(?:que (?:estão|estao|tão|tao) )?(?:em|na|no|nos|nas|d[aeo]s?|in|from|on|en) )?(?:a |o |minha |meu |meus |my |the )*(?:(?:pasta|folder|carpeta) (?:d[aeo]s? )?)?(.+?))?"#
        if let m = g("^(?:" + away + "|" + erase + " |(?:acha|ache|achar|procura|procure|procurar|encontra|encontre|mostra|mostre|busca|lista|find|show|encuentra|tem|tenho|quais são os|quais sao os) )(?:me )?(?:" + trash + " )?(?:(?:os|as|o|a|meus|the|my|los|algum|alguns|quais) )*" + copies + "(?: " + trash + ")?" + somewhere + "(?: " + trash + ")?$") {
            return .duplicates(m[0].isEmpty ? "downloads" : m[0])
        }
        if let m = g("^" + away + "(.+) " + trash + "$") ?? g("^" + away + trash + " (.+)$"), case .move(let what, let from, _)? = moving(m[0], ""), !what.isEmpty { return .trash(what: what, from: from) }
        // "Apaga" alone could be about anything: only with the kind of thing, or a place everybody has.
        if let m = g("^" + erase + " (.+)$"), case .move(let what, let from, _)? = moving(m[0], ""), !what.isEmpty,
           fold(m[0]).range(of: "^(?:o |a |os |as |meus |minhas |the |my )*(?:(?:todos|todas) (?:os|as) )?(?:\(things)|prints|capturas|instaladores|compactados|zips)\\b", options: .regularExpression) != nil || from.map({ known($0) != nil }) == true {
            return .trash(what: what, from: from)
        }
        // Looking
        if let m = g(#"^(?:o que (?:é que )?(?:está |esta |tá |ta )?ocupa(?:ndo)?(?: mais)?(?: muito)? espaço|o que (?:é que )?(?:está |esta |tá |ta )?ocupa(?:ndo)?(?: mais)? espaco|(?:mostra |mostre |acha |ache |encontra |lista |quais (?:são |sao )?)?(?:os )?(?:maiores arquivos|arquivos (?:mais )?(?:grandes|pesados))|what(?:'s| is) taking (?:up )?space|(?:show |find )?(?:the )?(?:largest|biggest|large) files)(?: (?:no meu mac|no mac|on my mac))?(?: (?:em|na|no|nos|da|do|de|in) (?:a |minha |meus |my )*(?:pasta (?:d[aeo]s? )?|folder )?(.+))?$"#) {
            return .large(m[0].isEmpty ? nil : m[0])
        }
        if let m = g(#"^(?:o que (?:tem|há|ha|existe)|lista|liste|mostra o que tem|what(?:'s| is)) (?:dentro d[aeo]|em|na|no|nos|da|do|in) (?:a |minha |meus |my |the )*(?:(?:pasta|folder|carpeta) (?:d[aeo]s? )?(.+)|(downloads?|documentos|documents|desktop|mesa|área de trabalho|area de trabalho))$"#) {
            return .list(m[0].isEmpty ? m[1] : m[0])
        }
        return nil
    }
    private static func split(_ text: String, _ pattern: String) -> [String]? {
        guard let r = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
              let m = r.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
        return (1..<m.numberOfRanges).map { Range(m.range(at: $0), in: text).map { String(text[$0]) } ?? "" }
    }
    /// "Provas dentro de Faculdade", "Provas em Documentos": what, and where.
    private static func place(_ text: String) -> (String, String)? {
        if let m = split(text, #"^(.+?),? (?:dentro d[aeo]s?|inside|dentro de|d?entro da pasta|n[ao] pasta|em uma pasta|in the folder|en la carpeta) (?:a |o |minha |meus |my |the )*(?:(?:pasta|folder|carpeta) )?(?:d[aeo]s? )?(.+)$"#) { return (m[0], m[1]) }
        if let m = split(text, #"^(.+),? (?:em|na|no|nos|nas|in|on|en) (?:a |o |os |minha |meu |meus |my |the |mis )*(.+)$"#), known(m[1].split(separator: "/").first.map(String.init) ?? "") != nil { return (m[0], m[1]) }
        return nil
    }
    private static func moving(_ raw: String, _ to: String) -> Self? {
        var what = raw, from: String?
        if let m = split(what, #"^(.*?),? ?(?:que (?:estão|estao|tão|tao|está|esta) (?:em|na|no|nos|nas)|d[ao]s?|de|em|n[ao]s?|from|in) (?:a |o |minha |meus |my |the )*(?:(?:pasta|folder|carpeta) (?:d[aeo]s? )?(.+)|(downloads?|dowloads|documentos|documents|desktop|mesa|área de trabalho|area de trabalho|imagens|fotos))$"#) {
            what = m[0]; from = m[1].isEmpty ? m[2] : m[1]
        }
        what = what.replacingOccurrences(of: #"^(?:(?:todos|todas|tudo|todo|all|everything|os|as|o|a|meus|minhas|meu|minha|the|my|arquivos?|files?|chamad[oa]s?|de|do|da|of) ?)+(?= |$|\b)"#, with: "", options: [.regularExpression, .caseInsensitive]).trimmingCharacters(in: .whitespaces)
        // Everything there, only when it's said where.
        guard !what.isEmpty || from != nil else { return nil }
        return .move(what: what, from: from, to: to)
    }

    /// "…por tipo e mês", "as subpastas de…": how, then which folder.
    private static func organize(_ text: String) -> Self? {
        var t = text, by: [NusyTidy.Group] = [], deep = false
        // Either may come last.
        for _ in 0..<2 {
            if let m = groups(t, #"^(.+?),? (?:(?:separando|separad[oa]s?|dividid[oa]s?|agrupad[oa]s?|com subpastas|em subpastas|criando subpastas|em pastas|grouped|sorted) )?(?:por|pelo|pela|by) ((?:o |a |cada )?(?:tipos?|formato|extensao|mes|meses|data|ano|anos|assuntos?|materias?|temas?|nome|projeto|type|kind|month|date|year|subject|topic)(?:(?:,| e| and| depois| y)(?: por| by)? (?:tipos?|formato|mes|data|ano|assuntos?|materias?|temas?|nome|type|month|year|subject))?)$"#) {
                t = m[0]; by = NusyTidy.groups(m[1])
            }
            if let m = groups(t, #"^(.+?),? (?:(?:e|incluindo|inclusive|com|and|including) (?:(?:todas )?as |todas |the )?(?:sub[- ]?pastas?|subfolders)(?: dela| tambem| too)?)$"#) { t = m[0]; deep = true }
        }
        if let m = groups(t, #"^(.+?) (?:as |todas as |the )?(?:sub[- ]?pastas|subfolders) (?:d[aeo]s?|of|in) (?:a |minha |meus |the |my )*(?:(?:pasta|folder) (?:d[aeo]s? )?)?(.+)$"#) { t = m[0] + " a pasta " + m[1]; deep = true }
        guard let name = organizeTarget(t) else { return nil }
        return .organize(name, by: by, deep: deep)
    }

    /// "Organiza a área de downloads do meu mac", "dá uma arrumada na minha mesa", "arruma a pasta Trabalho".
    private static func organizeTarget(_ text: String) -> String? {
        let t = text.replacingOccurrences(of: #",? (?:(?:d?o|n?o|on|of|from|in|de|en) (?:meu |my |mi |the )?(?:mac|macbook|computador|computer|notebook|ordenador)|pra mim|para mim|for me|por favor|please|por tipo|by type|em pastas|into folders)$"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #",? (?:(?:d?o|n?o|on|of|from|in|de|en) (?:meu |my |mi |the )?(?:mac|macbook|computador|computer|notebook|ordenador)|pra mim|para mim|for me|por favor|please)$"#, with: "", options: .regularExpression)
        let lead = #"^(?:por favor,? )?(?:(?:voce |tu )?(?:pode|consegue|poderia|can you|could you|puedes) |(?:eu )?(?:quero|queria|preciso)(?: que (?:voce )?)? ?)?"#
        let verb = #"(?:organiza|organize|organizar|organizo|arruma|arrume|arrumar|tidy up|tidy|clean up|ordena|ordenar|(?:da|dar|faz|faca|fazer) uma (?:organizada|organizacao|arrumada|geral|limpa))"#
        guard let g = groups(t, lead + verb + #" (?:em |n)?(?:a |o |os |as |minha |minhas |meus |meu |my |the |la |el |mi |mis )*(?:(?:arquivos|files|coisas|itens|archivos) (?:(?:que (?:estao|tao) )?(?:da|do|de|dos|das|na|no|em|nos|nas|in|of|from|en) )(?:a |o |os |as |minha |meus |my |the )?)?((?:pasta|folder|carpeta|diretorio|area|parte|secao) )?(?:de |do |da |dos |das |of )?(?:meus |minha |my |mis )?(.+)$"#) else { return nil }
        let kind = g[0].trimmingCharacters(in: .whitespaces)
        // "Área de trabalho" is a folder's own name.
        if let k = known(kind.isEmpty ? g[1] : kind + " de " + g[1]) { return k }
        if let k = known(g[1]) { return k }
        // Any other name needs the word "pasta": "organiza minha semana" isn't about files.
        return ["pasta", "folder", "carpeta", "diretorio"].contains(kind) ? g[1] : nil
    }

    /// Never offered: hidden files, the Library, dependencies and app insides, and what usually holds secrets.
    static func allowed(_ path: String, home: String) -> Bool {
        guard path.hasPrefix(home + "/") else { return false }
        let parts = path.dropFirst(home.count + 1).split(separator: "/").map(String.init)
        guard let name = parts.last, !parts.contains(where: { $0.hasPrefix(".") }), parts.first != "Library" else { return false }
        let inside = parts.dropLast()
        if inside.contains(where: { $0 == "node_modules" || $0.hasSuffix(".app") || $0.hasSuffix(".photoslibrary") || $0.hasSuffix(".xcodeproj") }) { return false }
        let low = name.lowercased()
        return ![".pem", ".key", ".p12", ".pfx", ".keychain", ".keychain-db", ".kdbx", ".env"].contains(where: low.hasSuffix) && !low.hasPrefix("id_rsa") && !low.hasPrefix("id_ed25519")
    }
}
