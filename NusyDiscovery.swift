import CoreGraphics

/// "O que posso pedir agora?": up to three short phrases for the command bar, picked from what the app
/// already knows (is something playing, can it be controlled, is a timer running). Local and silent: no
/// network, no permission, no sensor. A phrase only fills the field; sending it is still up to the person.
enum NusyDiscovery {
    /// What's playing, as far as the notch knows it.
    enum Media: Equatable { case none, uncontrollable, paused, playing }

    struct Context: Equatable {
        var media: Media = .none
        var timerRunning = false
        /// A call is on, or about to start.
        var meeting = false
    }

    struct Suggestion: Equatable {
        /// What goes in the field, in the person's language.
        let phrase: String
        /// The localization key of the title the command reader gives it ("cmd.pause"): checked by the tests.
        let command: String
        let symbol: String
    }

    /// Only a "?" by itself asks for ideas; a question that ends in "?" is just a question.
    static func isAsking(_ text: String) -> Bool {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return t == "?" || t == "？" || t == "¿?"
    }

    private enum Kind { case join, pause, play, next, song, timer, timeLeft, calculate, time }

    private static let phrases: [Kind: (command: String, symbol: String, text: [String: String])] = [
        .join: ("cmd.joinCall", "video.fill", ["pt": "entra na reunião", "en": "join the call", "es": "entra a la reunión"]),
        .pause: ("cmd.pause", "pause.fill", ["pt": "pausa a música", "en": "pause the music", "es": "pausa"]),
        .play: ("cmd.play", "play.fill", ["pt": "continuar", "en": "resume", "es": "reproducir"]),
        .next: ("cmd.next", "forward.fill", ["pt": "próxima música", "en": "next song", "es": "siguiente"]),
        .song: ("cmd.song", "music.note", ["pt": "que música é essa?", "en": "what song is this?", "es": "¿qué canción es?"]),
        .timer: ("cmd.timer", "timer", ["pt": "timer 10 min", "en": "timer 10 min", "es": "temporizador 10 min"]),
        .timeLeft: ("cmd.timeLeft", "timer", ["pt": "quanto falta?", "en": "how much time left?", "es": "¿cuánto falta?"]),
        .calculate: ("mathCommand", "equal.circle", ["pt": "quanto é 12 vezes 8?", "en": "12 x 8", "es": "calcula 12 x 8"]),
        .time: ("cmd.time", "clock", ["pt": "que horas são?", "en": "what time is it?", "es": "¿qué hora es?"]),
    ]

    /// At most three, most useful first. Music only when it can actually be controlled.
    static func suggestions(for context: Context, language: String) -> [Suggestion] {
        let timer: Kind = context.timerRunning ? .timeLeft : .timer
        let kinds: [Kind]
        switch context.media {
        case .playing: kinds = [.pause, .next, timer]
        case .paused: kinds = [.play, timer, .calculate]
        // Something plays that the notch can't steer: it can still say what it is.
        case .uncontrollable: kinds = [.song, timer, .calculate]
        case .none: kinds = [.calculate, timer, .time]
        }
        return ((context.meeting ? [.join] : []) + kinds).prefix(3).compactMap { kind in
            guard let p = phrases[kind] else { return nil }
            return Suggestion(phrase: p.text[language] ?? p.text["en"] ?? "", command: p.command, symbol: p.symbol)
        }
    }

    // MARK: Geometry: the bar stays where it is; only the open list takes room, below it.

    static let width: CGFloat = 470
    static let barHeight: CGFloat = 52
    static let gap: CGFloat = 8
    static let rowHeight: CGFloat = 36
    /// Title, hint and padding around the rows.
    static let chrome: CGFloat = 74

    static func panelHeight(count: Int, open: Bool) -> CGFloat {
        open && count > 0 ? barHeight + gap + chrome + CGFloat(count) * rowHeight : barHeight
    }

    /// The panel's frame with the ideas open or closed. The top never moves up (`ceiling`: under the notch,
    /// clear of the camera); if the list would leave the screen, the whole panel moves up, never above it.
    static func frame(closed: CGRect, open: Bool, count: Int, visible: CGRect, ceiling: CGFloat) -> CGRect {
        guard open, count > 0 else { return closed }
        let h = panelHeight(count: count, open: true)
        var f = CGRect(x: closed.minX, y: closed.maxY - h, width: closed.width, height: h)
        if f.minY < visible.minY { f.origin.y = min(visible.minY, min(ceiling, visible.maxY) - h) }
        return f
    }
}

/// The open list and which row the keyboard is on. A pick fills the field and closes the list:
/// the Enter that picked is used up, so it never sends too.
struct NusyDiscoveryMenu: Equatable {
    private(set) var open = false
    private(set) var items: [NusyDiscovery.Suggestion] = []
    private(set) var highlighted: Int?

    enum Key { case up, down, enter, escape }
    enum Outcome: Equatable {
        /// Not for the list: the field gets the key as usual.
        case ignored
        /// Used by the list, nothing else happens.
        case handled
        /// This phrase goes in the field.
        case fill(String)
        /// The list closed; the bar stays open.
        case closed
    }

    mutating func show(_ list: [NusyDiscovery.Suggestion]) {
        items = Array(list.prefix(3)); open = !items.isEmpty; highlighted = nil
    }

    mutating func hide() { open = false; highlighted = nil }

    mutating func highlight(_ i: Int?) {
        guard open else { return }
        highlighted = i.flatMap { items.indices.contains($0) ? $0 : nil }
    }

    mutating func press(_ key: Key) -> Outcome {
        guard open, !items.isEmpty else { return .ignored }
        switch key {
        case .down:
            highlighted = highlighted.map { min($0 + 1, items.count - 1) } ?? 0
            return .handled
        case .up:
            // From the first row back to the field (no row), from the field to the last row.
            highlighted = highlighted.map { $0 == 0 ? nil : $0 - 1 } ?? items.count - 1
            return .handled
        case .enter:
            // Nothing chosen yet: the "?" is not sent.
            guard let i = highlighted else { return .handled }
            return pick(i)
        case .escape:
            hide()
            return .closed
        }
    }

    mutating func pick(_ i: Int) -> Outcome {
        guard open, items.indices.contains(i) else { return .ignored }
        let phrase = items[i].phrase
        hide()
        return .fill(phrase)
    }
}
