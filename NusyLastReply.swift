import AppKit
import Combine

/// "Mostrar última resposta": the answer that went away, shown again as it was, from memory.
/// Silent and local: no AI, nothing run again, no microphone, no sound.
final class NusyLastReply {
    static let shared = NusyLastReply()
    /// The clock, replaceable in tests.
    var now: () -> Date = Date.init
    private var store = NusyRecall<NusySource>()
    /// The presentation showing a recalled answer, while it's on screen.
    private var shownToken: UUID?
    private var observers: [NSObjectProtocol] = []
    private var enabledWatch: AnyCancellable?

    func start() {
        guard observers.isEmpty else { return }
        NusyBubble.concluded = { [weak self] text, sources, token in
            guard let self else { return }
            self.store.concluded(text, sources: sources, token: token, at: self.now())
        }
        // An answer that asks for a yes is a question, not a result: it doesn't replace the last one.
        NusyBubble.offered = { [weak self] list, token in
            if list.contains(where: { $0.kind == .confirm }) { self?.store.withdraw(token: token) }
        }
        // Locked or quitting: forgotten.
        observers.append(NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.sessionDidResignActiveNotification, object: nil, queue: .main) { [weak self] _ in self?.clear() })
        observers.append(NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { [weak self] _ in self?.clear() })
        // Nusy turned off: forgotten too.
        enabledWatch = Settings.shared.$nusyEnabled.sink { [weak self] on in if !on { self?.clear() } }
    }

    var available: Bool { store.available(at: now()) }
    /// The recalled answer is the one on screen now.
    var showing: Bool {
        guard let shownToken else { return false }
        return NusyBubble.shared.isPresented && NusyBubble.shared.presentationToken == shownToken
    }
    /// Something is under way on screen (thinking, or buttons waiting for a click): it stays as it is.
    /// The buttons of a reply already put away don't count.
    var busy: Bool {
        let b = NusyBubble.shared
        return !showing && b.isPresented && (b.isProcessing || !b.actions.isEmpty)
    }

    func clear() {
        store.clear()
        if showing { NusyBubble.shared.dismiss("recall cleared") }
        shownToken = nil
    }

    /// Shows it again. `explicit`: asked for in words, so an answer that's gone gets a short explanation.
    @discardableResult
    func present(explicit: Bool = true) -> Bool {
        guard !busy else {
            // A confirmation or an answer on its way keeps its place, its target and its buttons.
            NusySounds.play(.clarify)
            return false
        }
        switch store.lookup(at: now()) {
        case .ready(let entry):
            let bubble = NusyBubble.shared
            // Through `show`, not `done`: no sound, no follow-up listening, and it isn't a new answer.
            bubble.show(entry.text, expression: .answering, sources: entry.sources)
            shownToken = bubble.presentationToken
            // It was asked for to be read: it stays until closed, by this button, a click or "fechar resposta".
            bubble.offer([NusyAction(kind: .cancel, title: L("lastReplyClose")) { [weak self] in self?.hide() }], wait: nil)
            return true
        case .expired:
            if explicit { NusyBubble.shared.show(L("lastReplyExpired"), linger: 4, expression: .confused) }
            return false
        case .none:
            if explicit { NusyBubble.shared.show(L("lastReplyNone"), linger: 4, expression: .confused) }
            return false
        }
    }

    func hide() {
        if showing { NusyBubble.shared.dismiss("recall closed") }
        shownToken = nil
    }

    /// The local command, from the bar or the voice. It shows itself: nothing to say afterwards.
    func command(for said: String) -> NotchCommand? {
        guard let phrase = NusyRecallPhrase.parse(said) else { return nil }
        switch phrase {
        case .show:
            return NotchCommand(title: L("lastReplyShow"), icon: "text.bubble", presentsItself: true) { [weak self] in
                self?.present(explicit: true); return nil
            }
        case .hide:
            return NotchCommand(title: L("lastReplyHide"), icon: "xmark.circle", presentsItself: true) { [weak self] in
                self?.hide(); return nil
            }
        }
    }

    /// For the Nusy menu: while there's something to show, or it's showing.
    func menuItem(_ make: (String, String, Bool, @escaping () -> Void) -> NSMenuItem) -> NSMenuItem? {
        if showing { return make(L("lastReplyHide"), "xmark.circle", true) { [weak self] in self?.hide() } }
        guard available else { return nil }
        // While a confirmation waits, it would cover it: shown, but not now.
        return make(L("lastReplyShow"), "text.bubble", !busy) { [weak self] in self?.present(explicit: true) }
    }
}
