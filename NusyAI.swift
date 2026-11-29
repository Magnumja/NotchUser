import AppKit
import Combine

/// Main-thread orchestration. Known commands never enter this service.
final class NusyAI: ObservableObject {
    static let shared = NusyAI()
    @Published var enabled: Bool {
        didSet {
            defaults.set(enabled, forKey: "nusyLocalAI")
            if !enabled { forgetConversation() }
            refreshAvailability()
        }
    }
    @Published private(set) var status: NusyAIAvailability = .off
    @Published private(set) var busy = false
    @Published var useSavedNote: Bool {
        didSet {
            defaults.set(useSavedNote, forKey: "nusyUseSavedNote")
            if !useSavedNote { forgetConversation() }
        }
    }
    @Published private(set) var savedNote: String
    func saveNote(_ text: String) {
        let value = String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(400))
        guard value.isEmpty || useSavedNote else { return }
        forgetConversation()
        savedNote = value
        if value.isEmpty { defaults.removeObject(forKey: "nusySavedNote") }
        else { defaults.set(value, forKey: "nusySavedNote") }
    }
    @Published var useOllama: Bool {
        didSet {
            defaults.set(useOllama, forKey: "nusyUseOllama")
            forgetConversation()
            refreshAvailability()
        }
    }
    /// A provider paid with the person's own key ("anthropic", "openai", "deepseek"); nil stays on this Mac.
    @Published var cloud: String? {
        didSet {
            defaults.set(cloud, forKey: "nusyCloudProvider")
            forgetConversation()
            refreshAvailability()
        }
    }
    static var cloudBackend: (String) -> NusyAIBackend? = { _ in nil }
    /// The answer so far, while it's being written (any thread); nil when it went on to do something.
    static var partial: (String?) -> Void = { _ in }
    /// After an answer: whatever it prepared gets its buttons.
    static var afterReply: () -> Void = {}
    /// What never enters a conversation with a model (reminders, the calendar).
    static var keepsOut: (String) -> Bool = { _ in false }
    static var cloudSearches: () -> Bool = { false }
    /// Questions are looked up without opening anything (the browser opens only when asked).
    var searchesQuietly: Bool { cloud != nil && availability == .available && Self.cloudSearches() }
    static var cloudMessage: (Error) -> String = { _ in "aiTryAgain" }
    private let primaryBackend: NusyAIBackend
    private var backend: NusyAIBackend {
        if let cloud, let b = Self.cloudBackend(cloud) { return b }
        return useOllama ? NusyOllamaAI() : primaryBackend
    }
    private let defaults: UserDefaults
    private let responseLimit: TimeInterval
    private var context = NusyAIContext()
    private var pending: Task<Void, Never>?
    // Keep the engine task until it actually ends, even after UI cancellation.
    private var inference: Task<NusyAIPlan, Error>?
    private var inferenceID: UUID?
    private var timeout: DispatchWorkItem?
    private var generation = UUID()
    private var presentation: UUID?

    init(backend: NusyAIBackend = NusyAppleAI(), defaults: UserDefaults = .standard, responseLimit: TimeInterval = 8) {
        self.primaryBackend = backend; self.defaults = defaults; self.responseLimit = responseLimit
        useOllama = defaults.bool(forKey: "nusyUseOllama")
        cloud = defaults.string(forKey: "nusyCloudProvider")
        useSavedNote = defaults.bool(forKey: "nusyUseSavedNote")
        savedNote = String((defaults.string(forKey: "nusySavedNote") ?? "").prefix(400))
        enabled = defaults.object(forKey: "nusyLocalAI") as? Bool ?? true
    }
    var availability: NusyAIAvailability {
        enabled && Settings.shared.nusyEnabled ? backend.availability(language: Settings.shared.resolved) : .off
    }
    func refreshAvailability() { status = availability }
    func rememberDirect(_ input: String) {
        if availability == .available, !Self.keepsOut(input) { context.remember(input) }
    }
    func cancel(hideResponse: Bool = false) {
        let ticket = presentation
        presentation = nil
        generation = UUID()
        pending?.cancel(); pending = nil
        inference?.cancel()
        timeout?.cancel(); timeout = nil
        busy = false
        if hideResponse, let ticket, ticket == NusyBubble.shared.presentationToken { NusyBubble.shared.dismiss() }
    }
    func forgetConversation() { cancel(hideResponse: true); context.clear() }

    func fallbackCommand(for input: String) -> NotchCommand? {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, text.count <= 1200, availability == .available else { return nil }
        return NotchCommand(title: L("aiAsk"), icon: "sparkles", answers: true, completionIsDeferred: true) { [weak self] in
            self?.begin(text)
        }
    }

    private func begin(_ input: String) -> NotchState.Toast {
        cancel()
        guard availability == .available else { return .init(icon: "sparkles", title: L("aiUnavailable"), detail: nil, ok: false) }
        let id = generation
        let starting = L("aiThinking")
        let language = Settings.shared.resolved
        let previous = context.recent()
        let note = useSavedNote ? savedNote : ""
        let apps = CommandReader.apps.map(\.shown)
        DispatchQueue.main.async { [weak self] in
            guard let self, id == self.generation, NusyBubble.shared.isPresented,
                  NusyBubble.shared.displayedText == starting else { return }
            let ticket = NusyBubble.shared.presentationToken
            self.presentation = ticket
            self.busy = true
            let deadline = DispatchWorkItem { [weak self] in
                guard let self, id == self.generation else { return }
                let visible = self.isCurrent(id, ticket: ticket)
                self.cancel()
                if visible { NusyBubble.shared.done(L("aiTimeout"), linger: 5, expression: .confused) }
            }
            self.timeout = deadline
            DispatchQueue.main.asyncAfter(deadline: .now() + (self.cloud != nil ? 50 : self.useOllama ? 30 : self.responseLimit), execute: deadline)
            let predecessor = self.inference
            self.pending = Task { @MainActor [weak self] in
                guard let self else { return }
                // Cancellation is cooperative in the system model. Coalesce newer requests
                // instead of starting several expensive generations while the old one exits.
                if let predecessor { _ = try? await predecessor.value }
                guard !Task.isCancelled, self.isCurrent(id, ticket: ticket) else { self.finish(id); return }
                let backend = self.backend
                // Only this request's own words, and only while it's still the one on screen.
                Self.partial = { [weak self] text in
                    DispatchQueue.main.async {
                        guard let self, self.isCurrent(id, ticket: ticket) else { return }
                        NusyBubble.shared.progress(text ?? starting, ticket: ticket)
                    }
                }
                let engine = Task<NusyAIPlan, Error> { try await backend.generate(input, language: language, context: previous, apps: apps, preference: note) }
                self.inference = engine; self.inferenceID = id
                defer {
                    if self.inferenceID == id { self.inference = nil; self.inferenceID = nil }
                }
                do {
                    let plan = try await engine.value
                    guard !Task.isCancelled, self.isCurrent(id, ticket: ticket) else { self.finish(id); return }
                    guard self.availability == .available else { throw NusyAppleAI.Problem.unavailable }
                    // Validate even injected/test backends; model output is never trusted.
                    guard var checked = NusyAIPlan.checked(route: plan.route.rawValue, value: plan.value)?.grounded(request: input, previous: Array(previous.suffix(2))) else { throw NusyAppleAI.Problem.invalidOutput }
                    checked.sources = plan.sources
                    self.finish(id)
                    self.apply(checked, input: input)
                } catch is CancellationError { self.finish(id) }
                catch {
                    let visible = self.isCurrent(id, ticket: ticket)
                    self.finish(id)
                    if visible { NusyBubble.shared.done(L(self.problem(error)), linger: 5, expression: .confused) }
                }
            }
        }
        return .init(icon: "sparkles", title: starting, detail: nil, ok: true)
    }

    private func problem(_ error: Error) -> String {
        if cloud != nil { return Self.cloudMessage(error) }
        if useOllama { return NusyOllamaAI.message(for: error) }
        return availability == .available ? "aiTryAgain" : "aiUnavailable"
    }
    private func isCurrent(_ id: UUID, ticket: UUID) -> Bool {
        id == generation && NusyBubble.shared.isPresented && ticket == NusyBubble.shared.presentationToken
    }
    private func finish(_ id: UUID) {
        guard id == generation else { return }
        pending = nil; timeout?.cancel(); timeout = nil; busy = false; presentation = nil
    }

    private func apply(_ plan: NusyAIPlan, input: String) {
        if plan.route == .reply || plan.route == .clarify {
            context.remember(input + "\nNusy: " + plan.value)
            NusyBubble.shared.done(plan.value, linger: NusyBubble.reading(plan.value),
                                   expression: plan.route == .reply ? .answering : .confused, sources: plan.sources)
            Self.afterReply()
            return
        }
        guard let command = tool(for: plan, input: input) else {
            NusyBubble.shared.done(L(plan.route == .calculate ? "aiMathClarify" : "aiClarify"), linger: 5, expression: .confused)
            return
        }
        let toast = command.run() ?? .init(icon: command.icon, title: L("wakeOK"), detail: nil, ok: true)
        let text = toast.detail.map { toast.title + "\n" + $0 } ?? toast.title
        context.remember(input + "\nNusy: " + text)
        if command.completionIsDeferred && toast.ok {
            NusyBubble.shared.show(text, expression: .thinking)
        } else {
            NusyBubble.shared.done(text, linger: NusyBubble.reading(text), expression: toast.ok ? .answering : .confused)
        }
    }

    private func tool(for plan: NusyAIPlan, input: String) -> NotchCommand? {
        switch plan.route {
        case .weatherToday, .weatherTomorrow, .weatherWeek, .weatherWeekend:
            var city = plan.value.isEmpty ? nil : plan.value
            // Restore state/country qualifiers from a recent explicit request, not from generation.
            if let proposed = city {
                for source in [input] + context.recent().reversed() {
                    let user = source.components(separatedBy: "\nNusy:").first ?? source
                    if case .weather(let query)? = NusyEverydayIntent.parse(user), let explicit = query.city,
                       CommandReader.fold(explicit).hasPrefix(CommandReader.fold(proposed)) { city = explicit; break }
                }
            }
            return NusyEverydayActions.command(for: .weather(.init(day: plan.route == .weatherToday ? .today : plan.route == .weatherTomorrow ? .tomorrow : plan.route == .weatherWeek ? .week : .weekend,
                kind: .forecast, city: city)))
        case .health: return CommandReader.understand("como está meu Mac")
        case .calculate:
            // Interpret only the user's own arithmetic. A model may silently change operands.
            let expression = input.trimmingCharacters(in: .whitespacesAndNewlines)
                .replacingOccurrences(of: #"^(?:(?:voce pode|você pode|pode|poderia)\s+)?(?:quanto fica|quanto d[aá]|quanto [eé](?: que [eé])?|calcula|calcule|calcular|calculate|what is|cu[aá]nto es)\s+"#,
                    with: "", options: [.regularExpression, .caseInsensitive])
                .trimmingCharacters(in: CharacterSet(charactersIn: " ?!"))
            guard case .success = NusyCalculator.evaluate(expression) else { return nil }
            return NusyCommandActions.command(for: .calculate(expression))
        case .webSearch: return NusyCommandActions.command(for: .webSearch(plan.value))
        case .youtubeSearch: return NusyCommandActions.command(for: .youtubeSearch(plan.value))
        case .spotifySearch:
            // Asked to play, it plays; asked to look for it, it only looks.
            let plays = CommandReader.fold(input).range(of: #"\b(?:toca|toque|tocar|ouvir|escutar|play|bota|bote|coloca|coloque|poe|ponha|solta|reproduz|reproduza|reproduzir)\b"#, options: .regularExpression) != nil
            return NusyCommandActions.command(for: plays ? .music(.init(query: plan.value, kind: .any)) : .spotifySearch(plan.value))
        case .spotifyPlay: return NusyCommandActions.command(for: .spotifyPlay)
        case .openApp:
            let name = CommandReader.fold(plan.value)
            let wanted = CommandReader.aliases[name] ?? name
            // Exact installed apps only: no Launcher shortcuts, URLs or prefix guesses.
            guard let app = CommandReader.apps.first(where: { [CommandReader.fold($0.name), CommandReader.fold($0.shown)].contains(wanted) }) else { return nil }
            return NotchCommand(title: L("cmd.open", app.shown), icon: "app.fill", answers: true) {
                let ok = NSWorkspace.shared.open(app.url)
                return .init(icon: "app.fill", title: L(ok ? "commandOpened" : "commandOpenFailed", app.shown), detail: nil, ok: ok)
            }
        case .reply, .clarify: return nil
        }
    }
}
