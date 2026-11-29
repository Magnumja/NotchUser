import AppKit

/// "Toca The Weeknd": finds which artist, song or album that is and has Spotify play it. Without an account:
/// Deezer's public search says what it's called, and Wikidata knows its address on Spotify.
enum NusyMusic {
    typealias Request = NusyCommandIntent.Music
    struct Found: Equatable { let uri: String, title: String }

    static func validURI(_ s: String) -> Bool { s.range(of: "^spotify:(?:artist|track|album|playlist):[A-Za-z0-9]{22}$", options: .regularExpression) != nil }
    static func fold(_ s: String) -> String {
        s.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil).lowercased()
            .replacingOccurrences(of: #"[^\p{L}\p{N}]+"#, with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces)
    }
    /// The same name, give or take what's misheard or misspelled ("the weekend").
    static func alike(_ a: String, _ b: String) -> Bool {
        let x = Array(fold(a)), y = Array(fold(b))
        if x == y { return true }
        let limit = max(x.count, y.count) >= 8 ? 2 : max(x.count, y.count) >= 5 ? 1 : 0
        guard limit > 0, abs(x.count - y.count) <= limit else { return false }
        var row = Array(0...y.count)
        for i in 0..<x.count {
            var last = row[0]; row[0] = i + 1
            for j in 0..<y.count { let now = min(row[j + 1] + 1, row[j] + 1, last + (x[i] == y[j] ? 0 : 1)); last = row[j + 1]; row[j + 1] = now }
        }
        return row[y.count] <= limit
    }

    // MARK: Reading the answers (no network)

    private static func list(_ d: Data) -> [[String: Any]] { ((try? JSONSerialization.jsonObject(with: d)) as? [String: Any])?["data"] as? [[String: Any]] ?? [] }
    /// Among the first few, the one most people mean.
    static func artist(_ d: Data, asked: String) -> String? {
        let all = list(d).prefix(6).compactMap { a -> (String, Int)? in (a["name"] as? String).map { ($0, (a["nb_fan"] as? NSNumber)?.intValue ?? 0) } }
        let near = all.filter { alike($0.0, asked) || fold(asked).contains(fold($0.0)) && !fold($0.0).isEmpty }
        return (near.isEmpty ? Array(all.prefix(1)) : near).max { $0.1 < $1.1 }?.0
    }
    static func song(_ d: Data) -> (title: String, artist: String, album: String)? {
        guard let t = list(d).first, let title = t["title"] as? String, let a = (t["artist"] as? [String: Any])?["name"] as? String else { return nil }
        return ((t["title_short"] as? String) ?? title, a, ((t["album"] as? [String: Any])?["title"] as? String) ?? "")
    }
    static func ids(_ d: Data) -> [String] {
        ((((try? JSONSerialization.jsonObject(with: d)) as? [String: Any])?["query"] as? [String: Any])?["search"] as? [[String: Any]] ?? []).compactMap { $0["title"] as? String }.filter { $0.range(of: #"^Q\d+$"#, options: .regularExpression) != nil }
    }
    /// MusicBrainz, the second place to look: the artist it found, and then its addresses.
    static func brainz(_ d: Data, named name: String) -> String? {
        (((try? JSONSerialization.jsonObject(with: d)) as? [String: Any])?["artists"] as? [[String: Any]] ?? [])
            .first { alike($0["name"] as? String ?? "", name) && (($0["score"] as? NSNumber)?.intValue ?? 0) >= 85 }?["id"] as? String
    }
    static func spotifyArtist(_ d: Data) -> String? {
        (((try? JSONSerialization.jsonObject(with: d)) as? [String: Any])?["relations"] as? [[String: Any]] ?? [])
            .compactMap { ($0["url"] as? [String: Any])?["resource"] as? String }
            .compactMap { u in u.range(of: #"(?<=open\.spotify\.com/artist/)[A-Za-z0-9]{22}"#, options: .regularExpression).map { "spotify:artist:" + u[$0] } }.first
    }
    /// The first of `order` with that property; with `by`, only if it's by that performer.
    static func claim(_ d: Data, _ property: String, order: [String], by performer: String? = nil) -> (value: String, item: String)? {
        guard let items = ((try? JSONSerialization.jsonObject(with: d)) as? [String: Any])?["entities"] as? [String: [String: Any]] else { return nil }
        for id in order {
            guard let claims = items[id]?["claims"] as? [String: [[String: Any]]] else { continue }
            func values(_ p: String) -> [Any] {
                (claims[p] ?? []).filter { $0["rank"] as? String != "deprecated" }.sorted { ($0["rank"] as? String == "preferred" ? 0 : 1) < ($1["rank"] as? String == "preferred" ? 0 : 1) }
                    .compactMap { (($0["mainsnak"] as? [String: Any])?["datavalue"] as? [String: Any])?["value"] }
            }
            if let performer, !values("P175").contains(where: { ($0 as? [String: Any])?["id"] as? String == performer }) { continue }
            if let v = values(property).first(where: { $0 is String }) as? String { return (v, id) }
        }
        return nil
    }

    // MARK: Asking

    private static let session: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.urlCache = nil; c.httpShouldSetCookies = false; c.timeoutIntervalForRequest = 6
        c.httpAdditionalHeaders = ["User-Agent": "NotchUser/1.0 (macOS; music lookup)", "Accept": "application/json"]
        return URLSession(configuration: c)
    }()
    private static func get(_ host: String, _ path: String, _ q: [(String, String)]) async throws -> Data {
        var c = URLComponents(); c.scheme = "https"; c.host = host; c.path = path
        c.queryItems = q.map { URLQueryItem(name: $0.0, value: $0.1) }
        let (d, r) = try await session.data(for: URLRequest(url: c.url!))
        guard (r as? HTTPURLResponse)?.statusCode == 200, d.count < 8_000_000 else { throw URLError(.badServerResponse) }
        return d
    }
    /// Only items that have that property at all: one search, then its claims.
    private static func wikidata(_ words: String, having: String) async throws -> (order: [String], data: Data) {
        let plain = words.replacingOccurrences(of: #"["\\:]"#, with: " ", options: .regularExpression)
        let order = ids(try await get("www.wikidata.org", "/w/api.php", [("action", "query"), ("list", "search"), ("srsearch", "\"\(plain)\" " + having), ("srlimit", "6"), ("srprop", ""), ("format", "json")]))
        guard !order.isEmpty else { return ([], Data()) }
        return (order, try await get("www.wikidata.org", "/w/api.php", [("action", "wbgetentities"), ("props", "claims"), ("ids", order.joined(separator: "|")), ("format", "json")]))
    }
    /// What was found before, so it's asked once: artists' addresses don't change.
    private static let known = "nusyMusicArtists"
    private static func artistURI(_ name: String) async -> (uri: String, item: String?)? {
        let key = fold(name)
        var cache = UserDefaults.standard.dictionary(forKey: known) as? [String: String] ?? [:]
        if let c = cache[key]?.split(separator: " ").map(String.init), let u = c.first, validURI(u) { return (u, c.count > 1 ? c[1] : nil) }
        func keep(_ uri: String, _ item: String?) -> (uri: String, item: String?) {
            if cache.count > 400 { cache.removeAll() }
            cache[key] = uri + (item.map { " " + $0 } ?? "")
            UserDefaults.standard.set(cache, forKey: known)
            return (uri, item)
        }
        if let w = try? await wikidata(name, having: "haswbstatement:P1902"), let c = claim(w.data, "P1902", order: w.order), validURI("spotify:artist:" + c.value) {
            return keep("spotify:artist:" + c.value, c.item)
        }
        let clean = name.replacingOccurrences(of: #"["\\]"#, with: " ", options: .regularExpression)
        guard let d = try? await get("musicbrainz.org", "/ws/2/artist", [("query", "artist:\"\(clean)\""), ("fmt", "json"), ("limit", "5")]), let id = brainz(d, named: name) else { return nil }
        // They ask for no more than one request a second.
        try? await Task.sleep(nanoseconds: 1_100_000_000)
        guard let r = try? await get("musicbrainz.org", "/ws/2/artist/" + id, [("inc", "url-rels"), ("fmt", "json")]), let u = spotifyArtist(r) else { return nil }
        return keep(u, nil)
    }

    static func find(_ r: Request) async -> Found? {
        if let f = await SpotifyAccount.shared.find(r) { return f }
        let q = r.query
        do {
            let byName = r.kind == .artist || r.kind == .any ? artist(try await get("api.deezer.com", "/search/artist", [("q", q), ("limit", "6")]), asked: q) : nil
            if let name = byName, r.kind == .artist || alike(name, q) {
                if let a = await artistURI(name) { return Found(uri: a.uri, title: name) }
                if r.kind == .artist { return nil }
            }
            guard r.kind != .artist, r.kind != .playlist else { return nil }
            let found = song(try await get("api.deezer.com", "/search", [("q", r.kind == .album ? "album:\"\(q.replacingOccurrences(of: "\"", with: ""))\"" : q), ("limit", "3")]))
            guard let s = found, let by = await artistURI(s.artist)?.item else { return nil }
            let (property, type) = r.kind == .album ? ("P2205", "album") : ("P2207", "track")
            let w = try await wikidata(r.kind == .album ? s.album : s.title, having: "haswbstatement:P175=\(by) haswbstatement:\(property)")
            if let c = claim(w.data, property, order: w.order, by: by), validURI("spotify:\(type):" + c.value) {
                return Found(uri: "spotify:\(type):" + c.value, title: (r.kind == .album ? s.album : s.title) + " — " + s.artist)
            }
            // The exact song has no known address: nothing is played in its place.
            return nil
        } catch { return nil }
    }

    // MARK: Playing

    private static let queue = DispatchQueue(label: "io.github.notchuser.music")
    static func begin(_ r: Request) -> NotchState.Toast {
        guard let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.spotify.client") else {
            return .init(icon: "music.note", title: L("spotifyMissing"), detail: nil, ok: false)
        }
        let starting = L("musicLooking", r.query)
        DispatchQueue.main.async {
            guard NusyBubble.shared.isPresented, NusyBubble.shared.displayedText == starting else { return }
            let ticket = NusyBubble.shared.presentationToken
            NusyBrain.shared.express(.thinking)
            func say(_ text: String, ok: Bool) {
                guard NusyBubble.shared.isPresented, NusyBubble.shared.presentationToken == ticket else { return }
                NusyBubble.shared.done(text, linger: NusyBubble.reading(text), expression: ok ? .happy : .confused)
            }
            Task { @MainActor in
                let found = await find(r)
                // Called off meanwhile: nothing starts playing.
                guard NusyBubble.shared.isPresented, NusyBubble.shared.presentationToken == ticket else { return }
                guard let found else {
                    let ok = NSWorkspace.shared.open(NusyCommandIntent.spotifyURL(r.query))
                    say(ok ? L("musicSearchInstead", r.query) : L("spotifyPlayFailed"), ok: false)
                    return
                }
                let front = NSWorkspace.shared.frontmostApplication
                let config = NSWorkspace.OpenConfiguration()
                config.activates = r.opens
                NSWorkspace.shared.openApplication(at: app, configuration: config) { _, error in
                    guard error == nil else { DispatchQueue.main.async { say(L("commandOpenFailed", "Spotify"), ok: false) }; return }
                    queue.async {
                        let (message, ok) = play(found)
                        DispatchQueue.main.async {
                            // Asked only to play: what was in front stays in front.
                            if !r.opens, let front, front.bundleIdentifier != "com.spotify.client",
                               NSWorkspace.shared.frontmostApplication?.bundleIdentifier == "com.spotify.client" { front.activate() }
                            say(message, ok: ok)
                        }
                    }
                }
            }
        }
        return .init(icon: "play.fill", title: starting, detail: nil, ok: true)
    }

    /// Only an address that was checked goes into the script, never words.
    private static func play(_ f: Found) -> (String, Bool) {
        guard validURI(f.uri) else { return (L("spotifyPlayFailed"), false) }
        var error: NSDictionary?
        func run(_ s: String) -> String? { NSAppleScript(source: "with timeout of 10 seconds\ntell application id \"com.spotify.client\"\n\(s)\nend tell\nend timeout")?.executeAndReturnError(&error).stringValue }
        _ = run("play track \"\(f.uri)\"")
        if let n = error?[NSAppleScript.errorNumber] as? Int { return (L(n == -1743 ? "spotifyAutomationDenied" : "spotifyPlayFailed"), false) }
        // Spotify takes a moment to start (more when it was closed).
        var again = false
        for n in 0..<16 {
            Thread.sleep(forTimeInterval: 0.5)
            error = nil
            let now = run("if player state is playing then return (name of current track) & \" — \" & (artist of current track)\nreturn \"\"") ?? ""
            // What was on before may still be there for a moment: it counts once it's what was asked for.
            let asked = fold(f.title.components(separatedBy: " — ").first ?? f.title)
            if !now.isEmpty, (n >= 1 && fold(now).contains(asked)) || n >= 6 { return (L("musicPlaying", now), true) }
            // Just opened, it may have missed the first request.
            if n == 7, !again { again = true; _ = run("play track \"\(f.uri)\"") }
        }
        return (L("spotifyPlayFailed"), false)
    }
}
