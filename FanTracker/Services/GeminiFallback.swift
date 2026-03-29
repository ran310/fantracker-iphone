import Foundation

/// Uses Google Gemini when ESPN schedule loading fails. Set `GOOGLE_AI_API_KEY` in Info.plist.
final class GeminiScheduleProvider {
    static let shared = GeminiScheduleProvider()

    private init() {}

    func schedule(league: League, teamName: String, apiKey: String) async throws -> [ScheduledGame] {
        let prompt = """
        You are a sports data assistant. Return ONLY valid JSON (no markdown) for upcoming games for \(teamName) in \(league.displayName).
        Use plausible future dates starting from today. Include venue city and state when known.
        Schema: {"games":[{"id":"string","iso8601UTC":"2026-03-22T23:00:00Z","opponent":"string","isHome":true,"venueName":"string","city":"string","state":"string","country":"USA"}]}
        Limit to 8 games max.
        """
        let body: [String: Any] = [
            "contents": [["parts": [["text": prompt]]]],
            "generationConfig": [
                "responseMimeType": "application/json"
            ]
        ]
        let data = try await GeminiHTTP.postGenerateContent(apiKey: apiKey, jsonBody: body, timeout: 45)
        let root = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        let candidates = root?["candidates"] as? [[String: Any]]
        let content = candidates?.first?["content"] as? [String: Any]
        let parts = content?["parts"] as? [[String: Any]]
        let text = parts?.first?["text"] as? String ?? ""
        guard let tData = text.data(using: .utf8) else { return [] }
        let parsed = try JSONDecoder().decode(GeminiGamesEnvelope.self, from: tData)
        return parsed.games.compactMap { g -> ScheduledGame? in
            guard let d = ESPNDateParsing.parse(g.iso8601UTC) else { return nil }
            return ScheduledGame(
                id: g.id,
                startDate: d,
                title: "\(teamName) vs \(g.opponent)",
                opponentName: g.opponent,
                isHome: g.isHome,
                venueName: g.venueName,
                city: g.city,
                state: g.state,
                country: g.country
            )
        }
    }
}

private struct GeminiGamesEnvelope: Decodable {
    let games: [GeminiGameRow]
}

private struct GeminiGameRow: Decodable {
    let id: String
    let iso8601UTC: String
    let opponent: String
    let isHome: Bool
    let venueName: String
    let city: String?
    let state: String?
    let country: String?
}
