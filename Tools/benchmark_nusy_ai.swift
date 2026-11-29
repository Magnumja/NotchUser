import Foundation

/// Production backend, fixed synthetic prompts, no native actions or microphone.
@main struct NusyAIWorkload {
    final class Tokens {
        private let lock = NSLock()
        private var value: [String: Int]?
        func record(_ input: Int, _ cached: Int, _ output: Int) {
            lock.withLock { value = ["input": input, "cachedInput": cached, "output": output] }
        }
        func take() -> [String: Int]? { lock.withLock { defer { value = nil }; return value } }
    }
    static func cpu() -> Double {
        var usage = rusage(); getrusage(RUSAGE_SELF, &usage)
        return Double(usage.ru_utime.tv_sec + usage.ru_stime.tv_sec) + Double(usage.ru_utime.tv_usec + usage.ru_stime.tv_usec) / 1e6
    }
    static func clock() -> Double {
        var t = timespec(); clock_gettime(CLOCK_MONOTONIC, &t)
        return Double(t.tv_sec) + Double(t.tv_nsec) / 1e9
    }
    static func main() async throws {
        let tokens = Tokens()
        let backend = NusyAppleAI(observeTokens: tokens.record)
        guard backend.availability(language: "pt-BR") == .available else {
            print("{\"available\":false}"); return
        }
        let availabilityCPU = cpu(), availabilityStart = clock()
        for _ in 0..<1000 { _ = backend.availability(language: "pt-BR") }
        let availability: [String: Any] = ["calls": 1000, "wallSeconds": clock() - availabilityStart, "clientCPUSeconds": cpu() - availabilityCPU]
        let apps = ["Safari", "Spotify"] + (0..<58).map { "Aplicativo de teste \($0)" }
        let prompts = ["Me dê uma dica simples para organizar meu dia.", "Será que devo levar uma capa de chuva amanhã?",
            "Como posso começar a estudar programação?", "Será que meu computador está com pouco espaço?",
            "Quanto fica doze vezes oito?", "Não abra nenhum aplicativo, só converse comigo."]
        var rows: [[String: Any]] = []
        for (index, prompt) in prompts.enumerated() {
            let started = clock(), before = cpu()
            do {
                let plan = try await backend.generate(prompt, language: "pt-BR", context: [], apps: apps, preference: "")
                rows.append(["fixture": index, "startMonotonic": started, "endMonotonic": clock(),
                    "clientCPUSeconds": cpu() - before, "route": plan.route.rawValue, "tokens": tokens.take() as Any? ?? NSNull()])
            } catch {
                rows.append(["fixture": index, "startMonotonic": started, "endMonotonic": clock(),
                    "clientCPUSeconds": cpu() - before, "error": String(describing: type(of: error))])
            }
            try await Task.sleep(nanoseconds: 250_000_000)
        }
        var usage = rusage(); getrusage(RUSAGE_SELF, &usage)
        let output: [String: Any] = ["available": true, "kind": "synthetic prompts through production backend, no actions",
            "availability": availability, "requests": rows, "clientMaxRSSBytes": usage.ru_maxrss,
            "limits": "Client CPU excludes OS inference services. GPU sampler is whole-system, not per-app. No cold-start guarantee."]
        let data = try JSONSerialization.data(withJSONObject: output, options: [.prettyPrinted, .sortedKeys])
        print(String(decoding: data, as: UTF8.self))
    }
}
