import Foundation

/// The three providers a person can bring their own key for, and how each one is spoken to.
/// Requests and answers only: no network, no key storage, so it can be tested on its own.
enum NusyCloudProvider: String, CaseIterable, Identifiable {
    case anthropic, openai, deepseek
    var id: String { rawValue }
    var title: String { [.anthropic: "Claude (Anthropic)", .openai: "OpenAI", .deepseek: "DeepSeek"][self]! }
    /// A starting point only; the list comes from the provider with the person's key.
    var defaultModel: String { [.anthropic: "claude-haiku-5-5", .openai: "gpt-6-luna", .deepseek: "deepseek-flash"][self]! }
    var host: String { [.anthropic: "api.anthropic.com", .openai: "api.openai.com", .deepseek: "api.deepseek.com"][self]! }
    var chatURL: URL { URL(string: "https://\(host)" + [.anthropic: "/v1/messages", .openai: "/v1/responses", .deepseek: "/chat/completions"][self]!)! }
    var modelsURL: URL { URL(string: "https://\(host)" + [.anthropic: "/v1/models?limit=100", .openai: "/v1/models", .deepseek: "/models"][self]!)! }
    var keysURL: URL { URL(string: [.anthropic: "https://platform.claude.com/settings/keys", .openai: "https://platform.openai.com/api-keys", .deepseek: "https://platform.deepseek.com/api_keys"][self]!)! }

    func headers(key: String) -> [String: String] {
        self == .anthropic ? ["x-api-key": key, "anthropic-version": "2026-10-21"] : ["Authorization": "Bearer " + key]
    }
}

enum NusyCloudProblem: Error, Equatable {
    case noKey, badKey, noCredit, busy, model, server, refused, invalid, limit, rejected, noSearch
    /// The line Nusy says.
    var key: String {
        switch self {
        case .noKey: return "aiStatus_needsKey"
        case .badKey: return "cloudBadKey"
        case .noCredit: return "cloudNoCredit"
        case .busy: return "cloudBusy"
        case .model: return "cloudModel"
        case .server: return "cloudServer"
        case .refused: return "cloudRefused"
        case .limit: return "cloudLimit"
        case .invalid, .rejected, .noSearch: return "aiTryAgain"
        }
    }
    static func from(status: Int, body: Data) -> Self? {
        let text = String(decoding: body.prefix(4000), as: UTF8.self).lowercased()
        switch status {
        case 200..<300: return nil
        case 401, 403: return .badKey
        case 402: return .noCredit
        case 404: return .model
        case 429: return text.contains("insufficient_quota") || text.contains("billing") ? .noCredit : .busy
        case 400 where text.contains("credit balance") || text.contains("insufficient balance"): return .noCredit
        // The account has it turned off, or the model doesn't take it.
        case 400 where text.contains("web_search") || text.contains("web search"): return .noSearch
        case 400, 422: return .rejected
        default: return .server
        }
    }
}

/// What a request costs, in US dollars, from the prices the providers publish (November 2026). nil for a model
/// that isn't here: better no number than a wrong one. The real bill is always the provider's.
enum NusyCloudPrice {
    /// Per million tokens, in and out. DeepSeek's are the peak hours': never less than what is charged.
    private static let list: [(model: String, input: Double, output: Double)] = [
        ("claude-haiku-5-5", 0.10, 0.50), ("claude-sonnet-5-5", 2, 10), ("claude-opus-5-5", 4, 20),
        ("claude-fable-5-2", 8, 40), ("claude-fable-5-1", 10, 50),
        ("gpt-6-luna", 0.10, 0.50), ("deepseek-flash", 0.30, 1.20)]
    static func usd(_ provider: NusyCloudProvider, model: String, input: Int, output: Int, searches: Int = 0) -> Double? {
        // The name alone or with a date after it ("claude-haiku-5-5-20261001"), never a different, bigger model.
        guard let p = list.first(where: { model == $0.model || model.range(of: "^" + $0.model + #"-\d{4}-?\d{2}-?\d{2}$"#, options: .regularExpression) != nil }) else { return nil }
        return (Double(input) * p.input + Double(output) * p.output) / 1_000_000 + (provider == .deepseek ? 0 : Double(searches) * 0.01)
    }
}

enum NusyCloudWire {
    /// Models sometimes format anyway; the bubble shows plain text.
    static func plain(_ text: String) -> String {
        text.replacingOccurrences(of: #"(?m)^\s{0,3}#{1,6}\s+"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"\*\*(.+?)\*\*"#, with: "$1", options: .regularExpression)
            .replacingOccurrences(of: #"`([^`\n]+)`"#, with: "$1", options: .regularExpression)
            .replacingOccurrences(of: #"(?m)^\s*[-*]\s+"#, with: "• ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

struct NusyCloudCall: Equatable { let id: String; let name: String; let arguments: [String: String] }
struct NusyCloudTurn {
    var text = ""; var calls: [NusyCloudCall] = []; var input = 0, output = 0
    var tokens: Int { input + output }
    var sources: [NusySource] = []; var searches = 0
    /// The provider stopped in the middle of searching: sent again as it is, it goes on.
    var paused = false
}

/// One conversation with one provider. It keeps what the provider sent exactly as it came, since all
/// three need their own reasoning handed back unchanged between tool calls.
struct NusyCloudConversation {
    let provider: NusyCloudProvider, model: String, system: String
    private(set) var items: [[String: Any]] = []
    /// Looking things up on the web, on the provider's side: nothing opens on this Mac.
    var search = false
    var country: String?, timezone: String?

    init(provider: NusyCloudProvider, model: String, system: String) {
        self.provider = provider; self.model = model; self.system = system
        if provider == .deepseek { items.append(["role": "system", "content": system]) }
    }
    mutating func say(user: String) { items.append(["role": "user", "content": user]) }
    mutating func say(assistant: String) { items.append(["role": "assistant", "content": assistant]) }

    static let tools: [(name: String, about: String, fields: [(String, String)])] = [
        ("find_files", "Find files of the user's on this Mac by name. Returns ids, names and folders; never contents. Use a few distinctive words of the name.",
         [("query", "Words in the file's name"), ("folder", "Folder to look in, such as Downloads, or an empty string for everywhere")]),
        ("bring_to_shelf", "Put files found in this same conversation on the notch's shelf, for the user to drag out.", [("ids", "Ids from find_files, separated by commas")]),
        ("open_folder", "Show in the Finder a file found in this same conversation.", [("id", "One id from find_files")]),
        ("list_folder", "Names of what is directly inside one folder of the user's (up to 150), with ids. Never contents.", [("folder", "A name or path inside the home, such as Downloads or Documentos/Faculdade")]),
        ("organize_folder", "Prepare sorting one folder's loose files into subfolders. Nothing moves until the user confirms.", [("folder", "The folder's name, such as Downloads"), ("by", "kind, month, year or subject; two joined by and, for one inside the other; empty for kind")]),
        ("create_folder", "Prepare a new folder (and the ones above it). Nothing is made until the user confirms.", [("path", "Path inside the home, such as Documentos/Faculdade/LFA")]),
        ("move_files", "Prepare moving files or folders found in this conversation. Nothing moves until the user confirms, and nothing is ever replaced.", [("ids", "Ids separated by commas"), ("to", "Destination folder, such as Documentos/Faculdade/LFA; it may not exist yet")]),
        ("rename_item", "Prepare renaming one file or folder found in this conversation. A file keeps its ending.", [("id", "One id"), ("name", "The new name")]),
        ("add_reminder", "Keep a reminder in the Mac's Reminders, only when the user asked to be reminded. You cannot read reminders or the calendar.", [("title", "Short, without the time"), ("when", "YYYY-MM-DDTHH:MM in the user's local time, YYYY-MM-DD for a whole day, or an empty string for no time")]),
        ("terminal_status", "Builds, commands and coding agents running now: names, states and times.", []),
        ("mac_action", "One action of the app. route is one of: weatherToday, weatherTomorrow, weatherWeek (the next days, or any day ahead), weatherWeekend (for weather, value is only a city the user named, never a time; empty for their saved city), health, calculate, openApp, webSearch, youtubeSearch, spotifySearch (an artist, song or album, to play or to look for: value is its name, corrected if misheard), spotifyPlay (resume). This ends your turn; the app shows the result.",
         [("route", "One of the routes"), ("value", "City, app name or search words; an empty string when the route needs none")]),
    ]
    private static func schema(_ fields: [(String, String)]) -> [String: Any] {
        ["type": "object", "properties": Dictionary(uniqueKeysWithValues: fields.map { ($0.0, ["type": "string", "description": $0.1]) }),
         "required": fields.map(\.0), "additionalProperties": false]
    }

    private var location: [String: Any]? {
        var l: [String: Any] = ["type": "approximate"]
        if let country { l["country"] = country }
        if let timezone { l["timezone"] = timezone }
        return l.count > 1 ? l : nil
    }
    /// DeepSeek doesn't take its search together with other tools: there it's a tool of ours, answered by `searchBody`.
    static let searchTool = (name: "web_search", about: "Look something up on the web when you don't know it or it may have changed. Returns what was found. Never put file names or personal data in the query.", fields: [("query", "What to look up")])
    static func searchBody(_ query: String) -> [String: Any] {
        ["model": "deepseek-flash", "thinking": ["type": "disabled"], "stream": false, "max_tokens": 1500, "tools": [["type": "deepseek_web_search"]],
         "messages": [["role": "system", "content": "Search the web and answer with the facts found, with dates, in up to six short sentences."], ["role": "user", "content": query]]]
    }
    static func searchAnswer(_ data: Data) -> (text: String, sources: [NusySource], input: Int, output: Int)? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let message = (root["choices"] as? [[String: Any]])?.first?["message"] as? [String: Any],
              let text = message["content"] as? String, !text.isEmpty else { return nil }
        let cited = (message["annotations"] as? [[String: Any]] ?? []).compactMap { ($0["url_citation"] as? [String: Any])?["url"] as? String }.compactMap { NusySource($0) }
        let usage = root["usage"] as? [String: Any]
        func count(_ k: String) -> Int { (usage?[k] as? NSNumber)?.intValue ?? 0 }
        return (String(text.prefix(3000)), cited, count("prompt_tokens"), count("completion_tokens"))
    }

    /// `plain` leaves out what some models don't take (used once, after a rejected request).
    func body(plain: Bool) -> [String: Any] {
        switch provider {
        case .anthropic:
            var b: [String: Any] = ["model": model, "max_tokens": 8000, "system": system, "messages": items,
                "tools": Self.tools.map { ["name": $0.name, "description": $0.about, "input_schema": Self.schema($0.fields)] as [String: Any] }]
            if search {
                var t: [String: Any] = ["type": "web_search_20250305", "name": "web_search", "max_uses": 3]
                if let location { t["user_location"] = location }
                b["tools"] = (b["tools"] as! [[String: Any]]) + [t]
            }
            if !plain {
                b["output_config"] = ["effort": "low"]
                if usesFallback { b["fallbacks"] = "default" }
            }
            return b
        case .openai:
            var b: [String: Any] = ["model": model, "instructions": system, "input": items, "store": false, "max_output_tokens": 8000,
                "tools": Self.tools.map { ["type": "function", "name": $0.name, "description": $0.about, "parameters": Self.schema($0.fields), "strict": true] as [String: Any] }]
            if search {
                var t: [String: Any] = ["type": "web_search", "search_context_size": "low"]
                if let location { t["user_location"] = location }
                b["tools"] = (b["tools"] as! [[String: Any]]) + [t]
            }
            if !plain { b["reasoning"] = ["effort": "low"] }
            return b
        case .deepseek:
            return ["model": model, "messages": items, "max_tokens": 4000, "stream": false, "thinking": ["type": "disabled"],
                "tools": (Self.tools + (search ? [Self.searchTool] : [])).map { ["type": "function", "function": ["name": $0.name, "description": $0.about, "parameters": Self.schema($0.fields)] as [String: Any]] as [String: Any] }]
        }
    }
    /// Claude models that can decline a request hand it to another model instead of stopping.
    var usesFallback: Bool {
        provider == .anthropic && ["claude-fable-5-2", "claude-fable-5-1", "claude-opus-5-5", "claude-opus-5", "claude-sonnet-5-5"].contains(model)
    }

    /// Reads an answer and keeps it for the next request.
    mutating func receive(_ data: Data) throws -> NusyCloudTurn {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw NusyCloudProblem.invalid }
        var turn = NusyCloudTurn()
        let usage = root["usage"] as? [String: Any] ?? [:]
        func count(_ k: String) -> Int { (usage[k] as? NSNumber)?.intValue ?? 0 }
        switch provider {
        case .anthropic:
            if root["stop_reason"] as? String == "refusal" { throw NusyCloudProblem.refused }
            guard let content = root["content"] as? [[String: Any]] else { throw NusyCloudProblem.invalid }
            // Said before searching ("vou procurar…") isn't part of the answer.
            let last = content.lastIndex { $0["type"] as? String == "web_search_tool_result" }
            var cited: [NusySource] = [], results: [NusySource] = []
            for (n, block) in content.enumerated() {
                if block["type"] as? String == "text", n > last ?? -1 {
                    turn.text += block["text"] as? String ?? ""
                    cited += (block["citations"] as? [[String: Any]] ?? []).compactMap { $0["url"] as? String }.compactMap { NusySource($0) }
                }
                if block["type"] as? String == "web_search_tool_result" {
                    results += (block["content"] as? [[String: Any]] ?? []).compactMap { $0["url"] as? String }.compactMap { NusySource($0) }
                }
                if block["type"] as? String == "tool_use", let id = block["id"] as? String, let name = block["name"] as? String {
                    turn.calls.append(.init(id: id, name: name, arguments: Self.strings(block["input"])))
                }
            }
            // A tool call cut short may be missing arguments: never run it.
            if root["stop_reason"] as? String == "max_tokens" { turn.calls = [] }
            items.append(["role": "assistant", "content": content])
            (turn.input, turn.output) = (count("input_tokens"), count("output_tokens"))
            turn.sources = cited.isEmpty ? Array(results.prefix(2)) : cited
            turn.searches = ((usage["server_tool_use"] as? [String: Any])?["web_search_requests"] as? NSNumber)?.intValue ?? 0
            turn.paused = root["stop_reason"] as? String == "pause_turn"
        case .openai:
            guard let output = root["output"] as? [[String: Any]] else { throw NusyCloudProblem.invalid }
            let complete = (root["status"] as? String ?? "completed") == "completed"
            for item in output {
                switch item["type"] as? String {
                case "message":
                    for part in item["content"] as? [[String: Any]] ?? [] {
                        if part["type"] as? String == "refusal" { throw NusyCloudProblem.refused }
                        turn.text += part["text"] as? String ?? ""
                        turn.sources += (part["annotations"] as? [[String: Any]] ?? []).compactMap { $0["url"] as? String }.compactMap { NusySource($0) }
                    }
                case "web_search_call": turn.searches += 1
                case "function_call":
                    if complete, let id = item["call_id"] as? String, let name = item["name"] as? String {
                        turn.calls.append(.init(id: id, name: name, arguments: Self.strings(item["arguments"])))
                    }
                default: break
                }
            }
            items += output
            (turn.input, turn.output) = (count("input_tokens"), count("output_tokens"))
        case .deepseek:
            guard let choice = (root["choices"] as? [[String: Any]])?.first, var message = choice["message"] as? [String: Any] else { throw NusyCloudProblem.invalid }
            let reason = choice["finish_reason"] as? String
            if reason == "content_filter" { throw NusyCloudProblem.refused }
            turn.text = message["content"] as? String ?? ""
            if reason != "length" {
                for call in message["tool_calls"] as? [[String: Any]] ?? [] {
                    if let id = call["id"] as? String, let f = call["function"] as? [String: Any], let name = f["name"] as? String {
                        turn.calls.append(.init(id: id, name: name, arguments: Self.strings(f["arguments"])))
                    }
                }
            }
            if message["role"] == nil { message["role"] = "assistant" }
            items.append(message)
            (turn.input, turn.output) = (count("prompt_tokens"), count("completion_tokens"))
        }
        return turn
    }

    /// All results together: one per call.
    mutating func answer(_ results: [(call: NusyCloudCall, output: String)]) {
        switch provider {
        case .anthropic:
            items.append(["role": "user", "content": results.map { ["type": "tool_result", "tool_use_id": $0.call.id, "content": $0.output] }])
        case .openai:
            items += results.map { ["type": "function_call_output", "call_id": $0.call.id, "output": $0.output] }
        case .deepseek:
            items += results.map { ["role": "tool", "tool_call_id": $0.call.id, "content": $0.output] }
        }
    }

    private static func strings(_ value: Any?) -> [String: String] {
        var object = value as? [String: Any]
        if let text = value as? String { object = (try? JSONSerialization.jsonObject(with: Data(text.utf8))) as? [String: Any] }
        return (object ?? [:]).compactMapValues { ($0 as? String).map { String($0.prefix(400)) } }
    }

    /// Chat models from a provider's own list, newest first when it says when.
    static func models(_ data: Data, provider: NusyCloudProvider) -> [String] {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any], let list = root["data"] as? [[String: Any]] else { return [] }
        let skip = ["audio", "realtime", "image", "tts", "transcribe", "embedding", "search", "moderation", "instruct", "codex", "whisper", "dall", "sora"]
        return list.filter { m in
            guard let id = m["id"] as? String else { return false }
            return provider != .openai || (id.range(of: #"^(gpt-|o\d|chat)"#, options: .regularExpression) != nil && !skip.contains(where: id.contains))
        }.sorted { (($0["created"] as? NSNumber)?.intValue ?? 0) > (($1["created"] as? NSNumber)?.intValue ?? 0) }
            .compactMap { $0["id"] as? String }
    }
}
