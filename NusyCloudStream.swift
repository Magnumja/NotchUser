import Foundation

/// An answer as it arrives (server-sent events), put back together into the very message the provider would
/// have sent whole, so everything that reads it stays the same. No network here.
struct NusyCloudStream {
    let provider: NusyCloudProvider
    private var message: [String: Any] = [:], blocks: [Int: [String: Any]] = [:], json: [Int: String] = [:]
    private var whole: [String: Any]?
    private(set) var ended = false
    private(set) var failed: NusyCloudProblem?
    /// What can be shown of the answer so far: only its own text, after any search; nil while it's doing something else.
    private(set) var visible: String?
    private var spoken = ""

    init(provider: NusyCloudProvider) { self.provider = provider }

    /// One line of the stream.
    mutating func feed(_ line: String) {
        guard line.hasPrefix("data:") else { return }
        let payload = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
        guard let e = try? JSONSerialization.jsonObject(with: Data(payload.utf8)) as? [String: Any] else { return }
        provider == .openai ? openai(e) : anthropic(e)
    }

    private mutating func anthropic(_ e: [String: Any]) {
        let n = (e["index"] as? NSNumber)?.intValue ?? 0
        switch e["type"] as? String {
        case "message_start":
            message = e["message"] as? [String: Any] ?? [:]
        case "content_block_start":
            let b = e["content_block"] as? [String: Any] ?? [:]
            blocks[n] = b
            json[n] = ""
            switch b["type"] as? String {
            case "text": spoken += b["text"] as? String ?? ""
            case "thinking", "redacted_thinking": break
            // Doing something: what was said before it isn't the answer.
            default: spoken = ""; visible = nil
            }
        case "content_block_delta":
            guard var b = blocks[n], let d = e["delta"] as? [String: Any] else { return }
            switch d["type"] as? String {
            case "text_delta":
                let t = d["text"] as? String ?? ""
                b["text"] = (b["text"] as? String ?? "") + t
                spoken += t
                visible = spoken
            case "input_json_delta": json[n, default: ""] += d["partial_json"] as? String ?? ""
            case "thinking_delta": b["thinking"] = (b["thinking"] as? String ?? "") + (d["thinking"] as? String ?? "")
            case "signature_delta": b["signature"] = (b["signature"] as? String ?? "") + (d["signature"] as? String ?? "")
            case "citations_delta":
                if let c = d["citation"] { b["citations"] = (b["citations"] as? [Any] ?? []) + [c] }
            default: break
            }
            blocks[n] = b
        case "content_block_stop":
            guard var b = blocks[n], let j = json[n], !j.isEmpty else { return }
            // A cut or broken call must never look like one with fewer arguments.
            if let input = try? JSONSerialization.jsonObject(with: Data(j.utf8)) as? [String: Any] { b["input"] = input; blocks[n] = b }
            else { failed = .invalid }
        case "message_delta":
            for (k, v) in e["delta"] as? [String: Any] ?? [:] { message[k] = v }
            var usage = message["usage"] as? [String: Any] ?? [:]
            for (k, v) in e["usage"] as? [String: Any] ?? [:] { usage[k] = v }
            message["usage"] = usage
        case "message_stop": ended = true
        case "error":
            let kind = (e["error"] as? [String: Any])?["type"] as? String ?? ""
            failed = kind.contains("overloaded") || kind.contains("rate_limit") ? .busy : .server
        default: break
        }
    }

    private mutating func openai(_ e: [String: Any]) {
        switch e["type"] as? String {
        case "response.output_text.delta": spoken += e["delta"] as? String ?? ""; visible = spoken
        case "response.output_item.added":
            let kind = (e["item"] as? [String: Any])?["type"] as? String
            if kind != "message" && kind != "reasoning" { spoken = ""; visible = nil }
        case "response.completed", "response.incomplete": whole = e["response"] as? [String: Any]; ended = true
        case "response.failed", "error": failed = .server
        default: break
        }
    }

    /// The whole message, once it ended well.
    func result() throws -> Data {
        if let failed { throw failed }
        guard ended else { throw NusyCloudProblem.invalid }
        if let whole { return try JSONSerialization.data(withJSONObject: whole) }
        var m = message
        m["content"] = blocks.keys.sorted().map { blocks[$0]! }
        return try JSONSerialization.data(withJSONObject: m)
    }
}
