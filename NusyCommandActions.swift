import AppKit

/// Runs only the explicit supported intents, using native app APIs and encoded search URLs.
enum NusyCommandActions {
    static func command(for intent: NusyCommandIntent) -> NotchCommand {
        switch intent {
        case .convert(let text):
            return NotchCommand(title: L("unitCommand"), icon: "ruler", answers: true) {
                guard let conversion = NusyConversion.parse(text), case .success(let result) = conversion.result else {
                    return .init(icon: "ruler", title: L("unitInvalid"), detail: L("unitHint"), ok: false)
                }
                let title = NusyCalculator.formatted(conversion.value) + " " + conversion.from.symbol + " = " + NusyCalculator.formatted(result) + " " + conversion.to.symbol
                return .init(icon: "ruler", title: title, detail: nil, ok: true)
            }
        case .randomNumber(let lower, let upper):
            return NotchCommand(title: L("randomCommand"), icon: "dice", answers: true) {
                guard lower <= upper, abs(Double(lower)) <= 1_000_000_000, abs(Double(upper)) <= 1_000_000_000 else {
                    return .init(icon: "dice", title: L("wakeUnknown"), detail: nil, ok: false)
                }
                return .init(icon: "dice", title: String(Int.random(in: lower...upper)), detail: L("randomRange", lower, upper), ok: true)
            }
        case .coinFlip:
            return NotchCommand(title: L("coinCommand"), icon: "circle.lefthalf.filled", answers: true) {
                .init(icon: "circle.lefthalf.filled", title: L(Bool.random() ? "coinHeads" : "coinTails"), detail: nil, ok: true)
            }
        case .openApp(let name):
            return CommandReader.target(name) ?? NotchCommand(title: L("appNotFound", name), icon: "app.badge", answers: true) {
                .init(icon: "app.badge", title: L("appNotFound", name), detail: L("appNameHint"), ok: false)
            }
        case .openYouTube:
            return NotchCommand(title: L("cmd.open", "YouTube"), icon: "play.rectangle", answers: true) {
                let ok = NSWorkspace.shared.open(URL(string: "https://www.youtube.com")!)
                return .init(icon: "play.rectangle", title: L(ok ? "commandOpened" : "commandOpenFailed", "YouTube"), detail: nil, ok: ok)
            }
        case .youtubeMusic(let query):
            return NotchCommand(title: query.map { L("ytMusicSearch", $0) } ?? L("cmd.open", "YouTube Music"), icon: "music.note", answers: true) {
                let ok = NSWorkspace.shared.open(NusyCommandIntent.youtubeMusicURL(query))
                return .init(icon: "music.note", title: ok ? (query == nil ? L("commandOpened", "YouTube Music") : L("ytMusicOpened")) : L("commandOpenFailed", "YouTube Music"), detail: query, ok: ok)
            }
        case .youtubeSearch(let query):
            return NotchCommand(title: L("youtubeSearchCommand", query), icon: "play.rectangle", answers: true) {
                let ok = NSWorkspace.shared.open(NusyCommandIntent.youtubeURL(query))
                return .init(icon: "play.rectangle", title: L(ok ? "youtubeSearchOpened" : "commandSearchFailed"), detail: query, ok: ok)
            }
        case .calculate(let expression):
            return NotchCommand(title: L("mathCommand", expression), icon: "equal.circle", answers: true) {
                switch NusyCalculator.evaluate(expression) {
                case .success(let value):
                    return .init(icon: "equal.circle", title: expression + " = " + NusyCalculator.formatted(value), detail: nil, ok: true)
                case .failure(let reason):
                    return .init(icon: "equal.circle", title: L(reason == .divisionByZero ? "mathZero" : reason == .negativeRoot ? "mathRoot" : "mathInvalid"), detail: L("mathHint"), ok: false)
                }
            }
        case .help:
            return NotchCommand(title: L("cmd.help"), icon: "questionmark.circle", answers: true) {
                .init(icon: "questionmark.circle", title: L("commandHelpTitle"), detail: L("commandHelpBody"), ok: true)
            }
        case .openGoogle:
            return NotchCommand(title: L("cmd.open", "Google"), icon: "globe", answers: true) {
                let ok = NSWorkspace.shared.open(URL(string: "https://www.google.com")!)
                return .init(icon: "globe", title: L(ok ? "commandOpened" : "commandOpenFailed", "Google"), detail: nil, ok: ok)
            }
        case .webSearch(let query):
            return NotchCommand(title: L("cmd.search", query), icon: "magnifyingglass", answers: true) {
                let ok = NSWorkspace.shared.open(NusyCommandIntent.webURL(query))
                return .init(icon: "magnifyingglass", title: L(ok ? "webSearchOpened" : "commandSearchFailed"), detail: query, ok: ok)
            }
        case .openSpotify:
            return NotchCommand(title: L("cmd.open", "Spotify"), icon: "music.note", answers: true) {
                guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.spotify.client") else {
                    return .init(icon: "music.note", title: L("spotifyMissing"), detail: nil, ok: false)
                }
                let ok = NSWorkspace.shared.open(url)
                return .init(icon: "music.note", title: L(ok ? "commandOpened" : "commandOpenFailed", "Spotify"), detail: nil, ok: ok)
            }
        case .spotifySearch(let query):
            return NotchCommand(title: L("spotifySearchCommand", query), icon: "magnifyingglass", answers: true) {
                let desktop = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.spotify.client") != nil
                let url = desktop ? NusyCommandIntent.spotifyURL(query) : NusyCommandIntent.spotifyWebURL(query)
                let ok = NSWorkspace.shared.open(url)
                return .init(icon: "music.note", title: L(ok ? "spotifySearchOpened" : "commandSearchFailed"),
                             detail: ok ? query + "\n" + L("spotifyChooseTrack") : query, ok: ok)
            }
        case .spotifyPlay:
            return NotchCommand(title: L("spotifyPlayCommand"), icon: "play.fill", answers: true, completionIsDeferred: true) { SpotifyVoicePlayback.begin() }
        case .music(let m):
            return NotchCommand(title: L("musicPlay", m.query), icon: "play.fill", answers: true, completionIsDeferred: true) { NusyMusic.begin(m) }
        case .unsupported:
            return NotchCommand(title: L("commandUnsupported"), icon: "questionmark", answers: true) {
                .init(icon: "questionmark", title: L("wakeUnknown"), detail: nil, ok: false)
            }
        }
    }
}

/// Resumes Spotify's current queue, rather than whichever player happens to be selected.
enum SpotifyVoicePlayback {
    private static let queue = DispatchQueue(label: "io.github.notchuser.spotify.voice")
    static func begin() -> NotchState.Toast {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.spotify.client") else {
            return .init(icon: "music.note", title: L("spotifyMissing"), detail: nil, ok: false)
        }
        let starting = L("spotifyStarting")
        // The caller displays this toast synchronously. Bind completion to that presentation only.
        DispatchQueue.main.async {
            guard NusyBubble.shared.isPresented, NusyBubble.shared.displayedText == starting else { return }
            let ticket = NusyBubble.shared.presentationToken
            NusyBrain.shared.express(.thinking)
            NSWorkspace.shared.openApplication(at: url, configuration: .init()) { _, openError in
                if openError != nil {
                    DispatchQueue.main.async { finish(L("commandOpenFailed", "Spotify"), ok: false, ticket: ticket) }
                    return
                }
                queue.async {
                    // No user text is interpolated into this script.
                    let script = NSAppleScript(source: """
                    with timeout of 8 seconds
                      tell application id "com.spotify.client"
                        play
                        delay 0.4
                        if player state is playing then return name of current track
                        return ""
                      end tell
                    end timeout
                    """)
                    var error: NSDictionary?
                    let track = script?.executeAndReturnError(&error).stringValue ?? ""
                    let denied = (error?[NSAppleScript.errorNumber] as? Int) == -1743
                    let message = error != nil ? L(denied ? "spotifyAutomationDenied" : "spotifyPlayFailed")
                        : track.isEmpty ? L("spotifyPlayFailed") : L("spotifyPlaying", track)
                    DispatchQueue.main.async { finish(message, ok: error == nil && !track.isEmpty, ticket: ticket) }
                }
            }
        }
        return .init(icon: "play.fill", title: starting, detail: nil, ok: true)
    }
    private static func finish(_ text: String, ok: Bool, ticket: UUID) {
        guard NusyBubble.shared.isPresented, NusyBubble.shared.presentationToken == ticket else { return }
        NusyBubble.shared.done(text, linger: ok ? 3 : 5, expression: ok ? .happy : .confused)
    }
}
