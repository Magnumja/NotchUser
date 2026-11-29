import Foundation

/// Whether the words in a request can be what they were taken for. "Abre isso" names no app, "essa semana" is no
/// city and "o que eu estava vendo" is no file: taking them as names gives a sure and wrong answer.
enum NusyMeaning {
    private static let pointing: Set<String> = ["isso", "isto", "aquilo", "esse", "essa", "esses", "essas", "este", "esta", "estes", "estas", "aquele", "aquela", "aqueles", "aquelas", "ele", "ela", "eles", "elas", "dele", "dela", "desse", "dessa", "disso", "daquilo", "nesse", "nessa", "nisso",
        "it", "this", "that", "these", "those", "them", "eso", "esto", "aquello", "lo", "mesmo", "mesma", "outro", "outra", "negocio", "coisa", "coisas", "treco", "parada", "algo", "alguma", "algum", "qualquer", "tudo", "nada", "something", "anything", "thing", "stuff",
        "semana", "mes", "ano", "dia", "dias", "hoje", "amanha", "ontem", "agora", "depois", "antes", "noite", "tarde", "manha", "cedo", "proximo", "proxima", "que", "vem", "passado", "passada", "ultimo", "ultima", "today", "tomorrow", "now", "week", "later",
        "o", "a", "os", "as", "um", "uma", "the", "el", "la", "de", "do", "da", "em", "no", "na", "para", "pra", "mim", "ai", "la", "aqui", "ali", "eu", "voce", "estava", "tava", "vendo", "usando", "fazendo", "novo", "nova", "vez", "favor", "por", "mais", "me", "e", "i", "was", "there", "here", "to"]
    /// Nothing in it is a name.
    static func isVague(_ text: String) -> Bool {
        let words = text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil).lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init)
        return words.isEmpty || words.allSatisfy(pointing.contains)
    }
    private static let verb = #"^(?:e |and |y |depois |entao )?(?:abre|abra|abrir|fecha|feche|toca|toque|tocar|play|coloca|coloque|poe|bota|timer|alarme|pausa|pause|volume|aumenta|abaixa|me lembra|me lembre|marca|agenda|pesquisa|pesquise|mostra|mostre|me traz|traz|organiza|curte|curtir|proxima|pula|bloqueia|anota|me diz|me fala|qual|quais|como|quanto|quantos|que horas|vai|previsao|liga|desliga|ativa|desativa|open|close|start|set|show|remind|what|how|turn|abre|cierra)\b"#
    /// "Abre o Safari, toca lo-fi e timer de 25 minutos": each thing by itself, or nothing when it's a single one.
    static func parts(_ text: String) -> [String] {
        let f = text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil).lowercased()
        // What comes after these is content, commas and all.
        guard f.range(of: #"^(?:nota|anota|anotar|note|apunta|me lembr|lembr|remind|recuerda|cria|crie|criar|marca|agenda|traduz|escreve|pesquisa|search|procura|quanto|calcula|converte)"#, options: .regularExpression) == nil else { return [] }
        let all = NusyRoutineIntent.split(text)
        // "Abre o Spotify e toca…", "abre o Google e pesquisa…" are one request already.
        if all.count == 2, f.range(of: #"^(?:abre|abra|abrir|open|inicia|inicie|abreme)\s+(?:(?:o|a|the|el)\s+)?(?:google|spotify|youtube)\b"#, options: .regularExpression) != nil { return [] }
        guard (2...5).contains(all.count), all.dropFirst().allSatisfy({ p in
            p.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil).lowercased().range(of: verb, options: .regularExpression) != nil
        }) else { return [] }
        return all
    }
    /// "Safari e Notion", "o Safari, o Mail e o Notion": the names, when there's more than one.
    static func names(_ text: String) -> [String] {
        let all = text.replacingOccurrences(of: #"\s*,\s*(?:e|and|y)\s+|\s+(?:e|and|y)\s+|\s*,\s*"#, with: "\u{1}", options: [.regularExpression, .caseInsensitive])
            .split(separator: "\u{1}").map { $0.replacingOccurrences(of: #"^(?:o|a|os|as|the|el|la)\s+"#, with: "", options: [.regularExpression, .caseInsensitive]).trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        return (2...5).contains(all.count) ? all : []
    }
}
