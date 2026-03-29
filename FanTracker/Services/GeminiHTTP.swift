import Foundation
import OSLog

/// Shared `generateContent` POST with model fallback (404 → try next id).
enum GeminiHTTP {
    private static let log = Logger(subsystem: "FanTracker", category: "Gemini")

    static func postGenerateContent(apiKey: String, jsonBody: [String: Any], timeout: TimeInterval) async throws -> Data {
        let bodyData = try JSONSerialization.data(withJSONObject: jsonBody)
        let models = AppConfig.geminiModelCandidates

        for modelId in models {
            log.info("POST models/\(modelId, privacy: .public):generateContent")

            var c = URLComponents(string: "https://generativelanguage.googleapis.com/v1beta/models/\(modelId):generateContent")!
            c.queryItems = [URLQueryItem(name: "key", value: apiKey)]
            guard let url = c.url else { throw URLError(.badURL) }

            var req = URLRequest(url: url)
            req.httpMethod = "POST"
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = bodyData

            let cfg = URLSessionConfiguration.ephemeral
            cfg.timeoutIntervalForRequest = timeout
            let (data, resp) = try await URLSession(configuration: cfg).data(for: req)
            let status = (resp as? HTTPURLResponse)?.statusCode ?? -1
            log.info("HTTP status=\(status, privacy: .public) bytes=\(data.count, privacy: .public)")

            if status == 200 { return data }

            if status == 404 {
                let snippet = String(data: data.prefix(500), encoding: .utf8) ?? ""
                log.notice("404 for model \(modelId, privacy: .public) — trying next. \(snippet, privacy: .public)")
                continue
            }

            let snippet = String(data: data.prefix(800), encoding: .utf8) ?? ""
            log.error("Gemini error status=\(status, privacy: .public) body=\(snippet, privacy: .public)")
            throw URLError(.badServerResponse)
        }

        log.error("All Gemini model candidates returned 404 or failed.")
        throw URLError(.badServerResponse)
    }
}
