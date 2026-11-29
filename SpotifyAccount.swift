import AppKit
import ApplicationServices
import CryptoKit
import Network
import Security
import SwiftUI

/// Liking a song only exists in Spotify's Web API, with the person's own app and sign-in. Shuffle and
/// repeat go through it too once connected: the desktop app's AppleScript sometimes ignores them.
/// Asked for: the library, and how it's playing. Nothing else, and only Spotify's own hosts.
enum SpotifyWire {
    static let scopes = "user-library-read user-library-modify user-read-playback-state user-modify-playback-state"
    /// With a port: without one Spotify's dashboard calls it not secure.
    static let port: UInt16 = 43117
    static let redirect = "http://127.0.0.1:43117/callback"
    static let tokenURL = URL(string: "https://accounts.spotify.com/api/token")!

    static func validClientID(_ s: String) -> Bool { s.range(of: "^[0-9a-f]{32}$", options: .regularExpression) != nil }
    static func validTrack(_ s: String) -> Bool { s.range(of: "^spotify:track:[A-Za-z0-9]{22}$", options: .regularExpression) != nil }

    static func base64URL(_ d: Data) -> String {
        d.base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    }
    static func challenge(_ verifier: String) -> String { base64URL(Data(SHA256.hash(data: Data(verifier.utf8)))) }
    static func form(_ fields: [(String, String)]) -> Data {
        let ok = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        return Data(fields.map { $0.0 + "=" + $0.1.addingPercentEncoding(withAllowedCharacters: ok)! }.joined(separator: "&").utf8)
    }
    static func authorizeURL(client: String, port: UInt16, challenge: String, state: String) -> URL {
        var c = URLComponents(string: "https://accounts.spotify.com/authorize")!
        c.queryItems = [("response_type", "code"), ("client_id", client), ("redirect_uri", redirectURI(port)), ("scope", scopes),
                        ("code_challenge_method", "S256"), ("code_challenge", challenge), ("state", state)].map { URLQueryItem(name: $0.0, value: $0.1) }
        return c.url!
    }
    static func redirectURI(_ port: UInt16) -> String { "http://127.0.0.1:\(port)/callback" }

    enum Callback: Equatable { case code(String), denied, notOurs }
    /// The first line of what the browser sent back. Only an answer carrying our own state counts.
    static func callback(_ request: String, state: String) -> Callback {
        guard let line = request.split(whereSeparator: { $0 == "\r" || $0 == "\n" }).first else { return .notOurs }
        let parts = line.split(separator: " ")
        guard parts.count >= 2, parts[0] == "GET", let c = URLComponents(string: String(parts[1])), c.path == "/callback" else { return .notOurs }
        let q = Dictionary((c.queryItems ?? []).map { ($0.name, $0.value ?? "") }, uniquingKeysWith: { a, _ in a })
        guard q["state"] == state else { return .notOurs }
        if let code = q["code"], !code.isEmpty { return .code(code) }
        return .denied
    }
    static func library(_ method: String, _ uri: String) -> URL {
        var c = URLComponents(string: "https://api.spotify.com/v1/me/library" + (method == "GET" ? "/contains" : ""))!
        c.queryItems = [URLQueryItem(name: "uris", value: uri)]
        return c.url!
    }
    static func player(_ what: String, _ state: String) -> URL {
        var c = URLComponents(string: "https://api.spotify.com/v1/me/player/" + what)!
        c.queryItems = [URLQueryItem(name: "state", value: state)]
        return c.url!
    }
    static let playerURL = URL(string: "https://api.spotify.com/v1/me/player")!
    /// Nothing when no device is active (an empty answer).
    static func modes(_ d: Data) -> (shuffle: Bool, state: String)? {
        guard let o = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any],
              let sh = o["shuffle_state"] as? Bool, let r = o["repeat_state"] as? String, ["off", "track", "context"].contains(r) else { return nil }
        return (sh, r)
    }
}

@MainActor
final class SpotifyAccount: ObservableObject {
    static let shared = SpotifyAccount()
    @Published private(set) var connected = false
    @Published private(set) var connecting = false
    /// Why it isn't working, as a string key; empty when all is well.
    @Published private(set) var problem = ""
    @Published var clientID: String { didSet { UserDefaults.standard.set(clientID, forKey: "spotifyClientID") } }

    private var access: (token: String, until: Date)?
    private var listener: NWListener?
    private var limit: DispatchWorkItem?
    private var refreshing: Task<String, Error>?
    private static let service = "io.github.notchuser.spotify"

    private init() {
        clientID = UserDefaults.standard.string(forKey: "spotifyClientID") ?? ""
        connected = Self.stored(read: false) != nil
    }

    enum Problem: Error { case notConnected, expired, denied, busy, offline, noDevice, failed
        var key: String {
            switch self {
            case .notConnected: return "spotifyConnectFirst"
            case .expired: return "spotifyExpired"
            case .denied: return "spotifyDenied"
            case .busy: return "cloudBusy"
            case .offline: return "cloudOffline"
            case .noDevice: return "spotifyNoDevice"
            case .failed: return "spotifyLikeFailed"
            }
        }
    }

    // MARK: Signing in

    func connect() {
        let client = clientID.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard SpotifyWire.validClientID(client) else { problem = "spotifyBadID"; return }
        clientID = client
        cancel()
        problem = ""
        let verifier = Self.random(48), state = Self.random(24)
        let params = NWParameters.tcp
        params.allowLocalEndpointReuse = true
        params.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: NWEndpoint.Port(rawValue: SpotifyWire.port)!)   // never reachable from outside this Mac
        guard let l = try? NWListener(using: params) else { problem = "spotifyLikeFailed"; return }
        listener = l
        connecting = true
        l.newConnectionHandler = { [weak self] c in
            c.start(queue: .main)
            c.receive(minimumIncompleteLength: 1, maximumLength: 8192) { data, _, _, _ in
                MainActor.assumeIsolated {
                    let answer = SpotifyWire.callback(String(decoding: data ?? Data(), as: UTF8.self), state: state)
                    let text = answer == .notOurs ? "Not found" : L("spotifyBack")
                    let body = "<!doctype html><meta charset=utf-8><title>NotchUser</title><body style='font:16px -apple-system;text-align:center;padding-top:20vh'>\(text)"
                    let head = "HTTP/1.1 \(answer == .notOurs ? "404 Not Found" : "200 OK")\r\nContent-Type: text/html; charset=utf-8\r\nContent-Length: \(body.utf8.count)\r\nConnection: close\r\n\r\n"
                    c.send(content: Data((head + body).utf8), completion: .contentProcessed { _ in c.cancel() })
                    guard let self, self.listener === l, let port = l.port?.rawValue else { return }
                    switch answer {
                    case .notOurs: break
                    case .denied: self.cancel(); self.problem = "spotifyDenied"
                    case .code(let code): self.finish(code: code, verifier: verifier, port: port, client: client)
                    }
                }
            }
        }
        l.stateUpdateHandler = { [weak self] s in
            MainActor.assumeIsolated {
                guard let self, self.listener === l else { return }
                if case .ready = s, let port = l.port?.rawValue {
                    NSWorkspace.shared.open(SpotifyWire.authorizeURL(client: client, port: port, challenge: SpotifyWire.challenge(verifier), state: state))
                } else if case .failed = s { self.cancel(); self.problem = "spotifyLikeFailed" }
            }
        }
        l.start(queue: .main)
        let stop = DispatchWorkItem { [weak self] in MainActor.assumeIsolated { self?.cancel() } }
        limit = stop
        DispatchQueue.main.asyncAfter(deadline: .now() + 300, execute: stop)
    }

    func cancel() {
        limit?.cancel(); limit = nil
        listener?.cancel(); listener = nil
        connecting = false
    }

    private func finish(code: String, verifier: String, port: UInt16, client: String) {
        limit?.cancel(); limit = nil
        listener?.cancel(); listener = nil
        Task {
            do {
                try await token([("grant_type", "authorization_code"), ("code", code), ("redirect_uri", SpotifyWire.redirectURI(port)),
                                 ("client_id", client), ("code_verifier", verifier)])
                connected = true
                CommandReader.np?.refreshModes()
            } catch { problem = (error as? Problem ?? .failed).key }
            connecting = false
        }
    }

    func disconnect() {
        cancel()
        Self.forget()
        access = nil; connected = false; problem = ""
    }

    // MARK: The library

    func isSaved(_ uri: String) async throws -> Bool {
        guard SpotifyWire.validTrack(uri) else { throw Problem.failed }
        let d = try await call("GET", SpotifyWire.library("GET", uri))
        guard let list = try? JSONSerialization.jsonObject(with: d) as? [Bool], let first = list.first else { throw Problem.failed }
        return first
    }
    func set(_ uri: String, saved: Bool) async throws {
        guard SpotifyWire.validTrack(uri) else { throw Problem.failed }
        _ = try await call(saved ? "PUT" : "DELETE", SpotifyWire.library("PUT", uri))
    }

    // MARK: How it's playing

    func modes() async throws -> (shuffle: Bool, mode: RepeatMode)? {
        guard let m = SpotifyWire.modes(try await call("GET", SpotifyWire.playerURL)) else { return nil }
        return (m.shuffle, m.state == "track" ? .one : m.state == "context" ? .all : .off)
    }
    func set(shuffle: Bool) async throws { _ = try await call("PUT", SpotifyWire.player("shuffle", shuffle ? "true" : "false")) }
    func set(mode: RepeatMode) async throws { _ = try await call("PUT", SpotifyWire.player("repeat", mode == .one ? "track" : mode == .all ? "context" : "off")) }

    /// Connected, Spotify's own search knows playlists and every song.
    func find(_ r: NusyCommandIntent.Music) async -> NusyMusic.Found? {
        guard connected else { return nil }
        var c = URLComponents(string: "https://api.spotify.com/v1/search")!
        let type = r.kind == .artist ? "artist" : r.kind == .album ? "album" : r.kind == .playlist ? "playlist" : r.kind == .song ? "track" : "artist,track"
        c.queryItems = [URLQueryItem(name: "q", value: r.query), URLQueryItem(name: "type", value: type), URLQueryItem(name: "limit", value: "5")]
        guard let d = try? await call("GET", c.url!), let o = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] else { return nil }
        func items(_ k: String) -> [[String: Any]] { ((o[k] as? [String: Any])?["items"] as? [Any] ?? []).compactMap { $0 as? [String: Any] } }
        func make(_ i: [String: Any]) -> NusyMusic.Found? {
            guard let u = i["uri"] as? String, NusyMusic.validURI(u), let n = i["name"] as? String else { return nil }
            return .init(uri: u, title: n)
        }
        if r.kind == .any {
            if let a = items("artists").first(where: { NusyMusic.alike($0["name"] as? String ?? "", r.query) }) { return make(a) }
            return items("tracks").lazy.compactMap(make).first ?? items("artists").lazy.compactMap(make).first
        }
        return items(type + "s").lazy.compactMap(make).first
    }

    private func call(_ method: String, _ url: URL) async throws -> Data {
        for attempt in 0..<2 {
            var r = URLRequest(url: url)
            r.httpMethod = method
            r.setValue("Bearer " + (try await bearer()), forHTTPHeaderField: "Authorization")
            let (d, status) = try await Self.send(r)
            switch status {
            case 200..<300: return d
            case 401 where attempt == 0: access = nil
            case 401: throw Problem.expired
            case 403: throw Problem.denied
            case 404: throw Problem.noDevice
            case 429: throw Problem.busy
            default: throw Problem.failed
            }
        }
        throw Problem.failed
    }

    private func bearer() async throws -> String {
        if let a = access, a.until > Date() { return a.token }
        if let t = refreshing { return try await t.value }   // one refresh at a time
        guard connected, let refresh = Self.stored(read: true) else { throw Problem.notConnected }
        let client = clientID
        let t = Task { () throws -> String in
            try await token([("grant_type", "refresh_token"), ("refresh_token", refresh), ("client_id", client)])
            guard let a = access else { throw Problem.failed }
            return a.token
        }
        refreshing = t
        defer { refreshing = nil }
        return try await t.value
    }

    private func token(_ fields: [(String, String)]) async throws {
        var r = URLRequest(url: SpotifyWire.tokenURL)
        r.httpMethod = "POST"
        r.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        r.httpBody = SpotifyWire.form(fields)
        let (d, status) = try await Self.send(r)
        let o = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] ?? [:]
        guard status == 200, let t = o["access_token"] as? String else {
            if o["error"] as? String == "invalid_grant" {
                // Revoked, or past Spotify's six months: it has to be asked again.
                Self.forget(); access = nil; connected = false; problem = "spotifyExpired"
                throw Problem.expired
            }
            throw status == 429 ? Problem.busy : Problem.failed
        }
        access = (t, Date().addingTimeInterval(((o["expires_in"] as? NSNumber)?.doubleValue ?? 3600) - 60))
        // Not always sent again: the one kept still works then.
        if let new = o["refresh_token"] as? String, !Self.store(new) { throw Problem.failed }
        problem = ""
    }

    private final class NoRedirects: NSObject, URLSessionTaskDelegate {
        func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                        newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) { completionHandler(nil) }
    }
    private static let session: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.urlCache = nil; c.httpShouldSetCookies = false; c.timeoutIntervalForRequest = 12
        return URLSession(configuration: c, delegate: NoRedirects(), delegateQueue: nil)
    }()
    private static func send(_ r: URLRequest) async throws -> (Data, Int) {
        do {
            let (d, response) = try await session.data(for: r)
            return (d, (response as? HTTPURLResponse)?.statusCode ?? 0)
        } catch { throw Problem.offline }
    }

    // MARK: Keychain (this Mac only)

    private static var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: "refresh"]
    }
    /// Without reading it, only tells whether there's one (so nothing is asked).
    private static func stored(read: Bool) -> String? {
        var q = query
        q[(read ? kSecReturnData : kSecReturnAttributes) as String] = true
        var out: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess else { return nil }
        return read ? (out as? Data).map { String(decoding: $0, as: UTF8.self) } : ""
    }
    private static func store(_ token: String) -> Bool {
        SecItemDelete(query as CFDictionary)
        var q = query
        q[kSecValueData as String] = Data(token.utf8)
        q[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        q[kSecAttrLabel as String] = "NotchUser: Spotify"
        return SecItemAdd(q as CFDictionary, nil) == errSecSuccess
    }
    private static func forget() { SecItemDelete(query as CFDictionary) }

    private static func random(_ n: Int) -> String {
        var b = [UInt8](repeating: 0, count: n)
        guard SecRandomCopyBytes(kSecRandomDefault, n, &b) == errSecSuccess else { fatalError("no randomness") }
        return SpotifyWire.base64URL(Data(b))
    }
}

/// Liking without the API: Spotify's own shortcut, sent to Spotify only. Spotify is told its window has
/// the keyboard, but nothing comes to the front and the app being used keeps its own.
enum SpotifyShortcut {
    enum Result { case sent, needsAccess, closed, failed }
    private static let sky = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_NOW)
    private typealias Post = @convention(c) (UnsafeMutableRawPointer, UnsafeMutablePointer<UInt8>) -> Int32
    private typealias Find = @convention(c) (pid_t, UnsafeMutableRawPointer) -> Int32

    static func like(done: @escaping (Result) -> Void) {
        guard AXIsProcessTrusted() else {
            // Asked for by a click on the heart; macOS shows where to allow it.
            _ = AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary)
            done(.needsAccess); return
        }
        guard let app = NSRunningApplication.runningApplications(withBundleIdentifier: "com.spotify.client").first else { done(.closed); return }
        let pid = app.processIdentifier
        // Minimized or hidden, its window takes no keys; opening it isn't what was asked for.
        guard !app.isHidden, hasOpenWindow(pid), let window = mainWindow(pid) else { done(.closed); return }
        if app.isActive { press(pid); done(.sent); return }
        guard let sky, let a = dlsym(sky, "SLPSPostEventRecordTo"), let b = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "GetProcessForPID") else { done(.failed); return }
        let post = unsafeBitCast(a, to: Post.self), find = unsafeBitCast(b, to: Find.self)
        var psn: (UInt32, UInt32) = (0, 0)
        guard withUnsafeMutablePointer(to: &psn, { find(pid, $0) }) == 0 else { done(.failed); return }
        func focus(_ on: Bool) -> Bool {
            var record = [UInt8](repeating: 0, count: 0xf8)
            record[0x04] = 0xf8; record[0x08] = 0x0d; record[0x8a] = on ? 1 : 2
            withUnsafeBytes(of: window) { w in for k in 0..<4 { record[0x3c + k] = w[k] } }
            return withUnsafeMutablePointer(to: &psn) { post($0, &record) } == 0
        }
        guard focus(true) else { done(.failed); return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            press(pid)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                // Chosen meanwhile: then the keyboard really is its own.
                if !app.isActive || NSWorkspace.shared.frontmostApplication?.processIdentifier != pid { _ = focus(false) }
                done(.sent)
            }
        }
    }
    private static func press(_ pid: pid_t) {
        let source = CGEventSource(stateID: .privateState)
        for down in [true, false] {
            let e = CGEvent(keyboardEventSource: source, virtualKey: 11, keyDown: down)   // B
            e?.flags = [.maskAlternate, .maskShift]
            e?.postToPid(pid)
        }
    }
    private static func hasOpenWindow(_ pid: pid_t) -> Bool {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.5)
        var v: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXWindowsAttribute as CFString, &v) == .success, let windows = v as? [AXUIElement] else { return false }
        return windows.contains { w in
            var m: CFTypeRef?
            return AXUIElementCopyAttributeValue(w, kAXMinimizedAttribute as CFString, &m) == .success && (m as? Bool) == false
        }
    }
    /// The biggest of its ordinary windows (the others are menu bars and small panels).
    private static func mainWindow(_ pid: pid_t) -> UInt32? {
        let all = CGWindowListCopyWindowInfo([.optionAll], kCGNullWindowID) as? [[String: Any]] ?? []
        func height(_ w: [String: Any]) -> Double { (w[kCGWindowBounds as String] as? [String: Any])?["Height"] as? Double ?? 0 }
        return all.filter { $0[kCGWindowOwnerPID as String] as? Int32 == pid && $0[kCGWindowLayer as String] as? Int == 0 && height($0) > 200 }
            .max { height($0) < height($1) }?[kCGWindowNumber as String] as? UInt32
    }
}

/// Settings → Add-ons: connecting Spotify, so the heart works.
struct SpotifySettings: View {
    @ObservedObject private var account = SpotifyAccount.shared
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if account.connected {
                HStack {
                    Label(SettingsCopy.text("Conectado: curtir, aleatório e repetir", "Connected: like, shuffle and repeat", "Conectado: me gusta, aleatorio y repetir"), systemImage: "heart.fill")
                        .font(.system(size: 12, weight: .medium))
                    Spacer()
                    Button(SettingsCopy.text("Desconectar", "Disconnect", "Desconectar"), role: .destructive) { account.disconnect() }.controlSize(.small)
                }
            } else {
                Text(SettingsCopy.text("Sem conectar: aleatório e repetir funcionam quando a fila do Spotify permite. O coração aperta o atalho de curtir do próprio Spotify (⌥⇧B), sem trazê-lo para a frente, com a janela dele aberta (pode ficar atrás das outras, só não minimizada). Como é um liga e desliga, numa música já curtida ele descurte. Precisa da permissão de Acessibilidade.", "Without connecting: shuffle and repeat work when Spotify’s queue allows. The heart presses Spotify’s own like shortcut (⌥⇧B), without bringing it forward, while its window is open (behind others is fine, not minimized). It’s a toggle, so on a liked song it unlikes. Needs the Accessibility permission.", "Sin conectar: aleatorio y repetir funcionan cuando la cola de Spotify lo permite. El corazón pulsa el atajo de me gusta de Spotify (⌥⇧B), sin traerlo al frente, con su ventana abierta (puede estar detrás, no minimizada). Es un conmutador, así que en una canción ya marcada lo quita. Necesita el permiso de Accesibilidad."))
                    .font(.system(size: 12)).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true)
                Divider()
                Text(SettingsCopy.text("Opcional: conectar (Premium). O coração mostra se já está curtida, e funciona até com ele minimizado.", "Optional: connect (Premium). The heart shows whether it’s liked, and it works even minimized.", "Opcional: conectar (Premium). El corazón muestra si ya te gusta, y funciona incluso minimizado."))
                    .font(.system(size: 12, weight: .medium)).fixedSize(horizontal: false, vertical: true)
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 4) {
                        Text("1.")
                        Link(SettingsCopy.text("Criar um app no painel do Spotify", "Create an app on Spotify’s dashboard", "Crear una app en el panel de Spotify"), destination: URL(string: "https://developer.spotify.com/dashboard")!).buttonStyle(.plain).foregroundColor(SettingsInk.accent)
                        Text(SettingsCopy.text("(marque Web API)", "(tick Web API)", "(marca Web API)"))
                    }
                    HStack(spacing: 6) {
                        Text(SettingsCopy.text("2. Em Redirect URI, cole", "2. As Redirect URI, paste", "2. En Redirect URI, pega"))
                        Text(SpotifyWire.redirect).font(.system(size: 11, design: .monospaced)).textSelection(.enabled)
                        Button(SettingsCopy.text("Copiar", "Copy", "Copiar")) {
                            NSPasteboard.general.clearContents(); NSPasteboard.general.setString(SpotifyWire.redirect, forType: .string)
                        }.controlSize(.mini)
                    }
                    Text(SettingsCopy.text("3. Cole aqui o Client ID (não é senha; o Client Secret não é usado)", "3. Paste the Client ID here (not a password; the Client Secret isn’t used)", "3. Pega aquí el Client ID (no es una contraseña; el Client Secret no se usa)"))
                }.font(.system(size: 12))
                HStack {
                    TextField("Client ID", text: $account.clientID).textFieldStyle(SettingsFieldStyle()).font(.system(size: 12, design: .monospaced))
                    if account.connecting {
                        Button(SettingsCopy.text("Cancelar", "Cancel", "Cancelar")) { account.cancel() }
                    } else {
                        Button(SettingsCopy.text("Conectar", "Connect", "Conectar")) { account.connect() }.disabled(account.clientID.isEmpty)
                    }
                }
                if account.connecting { Text(L("spotifyWaiting")).font(.system(size: 12)).foregroundColor(.secondary) }
            }
            if !account.problem.isEmpty { Text(L(account.problem)).font(.system(size: 12)).foregroundColor(.orange).fixedSize(horizontal: false, vertical: true) }
        }
    }
}
