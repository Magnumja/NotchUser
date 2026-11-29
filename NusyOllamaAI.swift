import Foundation

/// Replies only. Native commands continue through the app's existing router.
struct NusyOllamaAI: NusyAIBackend {
    static let model = "llama3.2:3b"
    private final class LocalOnly: NSObject, URLSessionTaskDelegate {
        func urlSession(_ session: URLSession, task: URLSessionTask,
                        willPerformHTTPRedirection response: HTTPURLResponse,
                        newRequest request: URLRequest,
                        completionHandler: @escaping (URLRequest?) -> Void) { completionHandler(nil) }
    }
    private static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.connectionProxyDictionary = [:]
        config.httpShouldSetCookies = false
        return URLSession(configuration: config, delegate: LocalOnly(), delegateQueue: nil)
    }()
    // The chat endpoint checks server/model readiness on demand. No polling during wake detection.
    func availability(language: String) -> NusyAIAvailability { .available }

    enum Problem: Error { case missingModel }
    static func message(for error: Error) -> String {
        if error is Problem { return "ollamaMissing" }
        switch (error as? URLError)?.code {
        case .cannotConnectToHost: return "ollamaOffline"
        case .timedOut: return "aiTimeout"
        default: return "aiTryAgain"
        }
    }
    static func statusKey() async -> String {
        struct Tags: Decodable {
            struct Entry: Decodable { let name: String }
            let models: [Entry]
        }
        do {
            let request = URLRequest(url: URL(string: "http://127.0.0.1:11434/api/tags")!, timeoutInterval: 3)
            let (data, response) = try await session.data(for: request)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { return "aiTryAgain" }
            let tags = try JSONDecoder().decode(Tags.self, from: data)
            return tags.models.contains { $0.name == model } ? "ollamaReady" : "ollamaMissing"
        } catch { return message(for: error) }
    }

    func generate(_ input: String, language: String, context: [String], apps: [String], preference: String) async throws -> NusyAIPlan {
        var messages = [["role": "system", "content": "You are Nusy, a friendly Mac companion. Answer in the user's language (default: \(language)). Give a direct answer in up to three short sentences. You can converse and explain. You cannot perform actions or observe this Mac. Never claim an action was completed."]]
        if !preference.isEmpty { messages.append(["role": "user", "content": "My conversation preference: " + preference]) }
        for turn in context.suffix(2) {
            let parts = turn.components(separatedBy: "\nNusy: ")
            messages.append(["role": "user", "content": parts[0]])
            if parts.count > 1 { messages.append(["role": "assistant", "content": parts.dropFirst().joined(separator: "\nNusy: ")]) }
        }
        messages.append(["role": "user", "content": input])
        var request = URLRequest(url: URL(string: "http://127.0.0.1:11434/api/chat")!)
        request.httpMethod = "POST"
        request.timeoutInterval = 30
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: ["model": Self.model, "messages": messages,
            "stream": false, "keep_alive": "2m", "options": ["num_predict": 150, "temperature": 0.3]])
        let (data, response) = try await Self.session.data(for: request)
        if (response as? HTTPURLResponse)?.statusCode == 404,
           let body = try? JSONDecoder().decode([String: String].self, from: data),
           let error = body["error"], error.contains(Self.model), error.contains("not found") { throw Problem.missingModel }
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        struct Reply: Decodable {
            struct Message: Decodable { let content: String }
            let done: Bool
            let message: Message
        }
        let reply = try JSONDecoder().decode(Reply.self, from: data)
        guard reply.done, let plan = NusyAIPlan.checked(route: "reply", value: String(reply.message.content.prefix(750))) else {
            throw URLError(.cannotParseResponse)
        }
        return plan
    }
}
