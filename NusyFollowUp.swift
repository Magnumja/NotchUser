import Foundation

/// Right after an answer, what's said without the name is taken only if it sounds like it's for Nusy: a
/// question, a request, or a short reply. A conversation in the room isn't.
enum NusyFollowUp {
    static let window: TimeInterval = 6
    private static let replies = "sim|nao|isso|confirma|confirmo|confirmar|cancela|cancelar|desfaz|desfazer|pode|pode sim|ok|okay|manda ver|para|pare|chega|obrigad[oa]|valeu|repete|repita|de novo|mais|continua|continue|traz os outros|traz todos|todos|yes|no|cancel|undo|stop|thanks|again|more|si|gracias"
    private static let asks = "qual|quais|quem|quando|onde|aonde|como|quanto|quanta|quantos|quantas|o que|que horas|que dia|por que|porque|sera que|tem como|da para|da pra|what|who|when|where|how|why|which|is there|can you|quien|cuando|donde|cuanto|que es"
    private static let does = "abre|abra|abrir|fecha|feche|toca|toque|tocar|pausa|pula|proxima|traz|traga|pega|busca|busque|procura|procure|acha|ache|encontra|pesquisa|pesquise|cria|crie|move|mova|coloca|coloque|bota|bote|renomeia|organiza|organize|arruma|calcula|calcule|converte|converta|liga|desliga|aumenta|diminui|abaixa|mostra|mostre|explica|explique|conta|conte|resume|resuma|traduz|traduza|fala|fale|diz|diga|me diz|me diga|me fala|me mostra|me traz|me traga|me explica|quero|queria|preciso|anota|anote|timer|volume|clima|e amanha|e hoje|open|close|play|pause|find|bring|create|move|rename|search|tell me|show me|i want|abre|pon|busca|trae|quiero|muestra"

    static func continues(_ text: String) -> Bool {
        let t = text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil).lowercased()
            .replacingOccurrences(of: #"[^\p{L}\p{N} ]+"#, with: " ", options: .regularExpression)
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces)
        let words = t.split(separator: " ").count
        guard (1...24).contains(words) else { return false }
        func matches(_ p: String) -> Bool { t.range(of: p, options: .regularExpression) != nil }
        if matches("^(?:" + replies + ")(?: por favor| please| nusy)?$") { return true }
        // "e amanhã?", "e em São Paulo?": short, and opening with "e".
        if matches(#"^e (?:(?:se|o|a|os|as|em|no|na|do|da|para|pra|amanha|hoje|ontem|depois|agora|quanto|qual|quem|como|quando|onde)\b)"#), words <= 8 { return true }
        return words >= 2 && matches("^(?:(?:e|mas|entao|agora|ai|ah|ta|certo|beleza|ok|and|but|so|now|y|pero) )*(?:" + asks + "|" + does + ")\\b")
    }
}
