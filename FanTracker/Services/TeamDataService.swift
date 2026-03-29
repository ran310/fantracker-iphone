import Foundation

/// Loads schedule and news, with optional custom backend then Gemini fallback for schedule.
final class TeamDataService {
    static let shared = TeamDataService()

    private let espn = ESPNClient.shared
    private let weather = WeatherService.shared

    private init() {}

    func loadSchedule(team: FollowedTeam) async throws -> [ScheduledGame] {
        if let base = AppConfig.customScheduleBaseURL {
            do {
                return try await fetchScheduleFromCustomBase(base: base, team: team)
            } catch {
                // fall through to ESPN
            }
        }
        do {
            return try await espn.fetchSchedule(league: team.league, teamId: team.espnTeamId)
        } catch {
            if let key = AppConfig.googleAIKey, !key.isEmpty {
                if let g = try? await GeminiScheduleProvider.shared.schedule(league: team.league, teamName: team.name, apiKey: key) {
                    return g
                }
            }
            throw error
        }
    }

    func loadNews(team: FollowedTeam) async throws -> [NewsStory] {
        try await espn.fetchNews(league: team.league, teamId: team.espnTeamId)
    }

    func loadWeather(for game: ScheduledGame) async -> VenueWeather? {
        guard let city = game.city, !city.isEmpty else { return nil }
        do {
            return try await weather.weather(forCity: city, state: game.state, country: game.country)
        } catch {
            return nil
        }
    }

    private func fetchScheduleFromCustomBase(base: String, team: FollowedTeam) async throws -> [ScheduledGame] {
        let trimmed = base.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let urlString = "\(trimmed)/schedule/\(team.league.rawValue)/\(team.espnTeamId)"
        guard let url = URL(string: urlString) else { throw ESPNClientError.invalidURL }
        let (data, resp) = try await URLSession.shared.data(from: url)
        guard (resp as? HTTPURLResponse)?.statusCode == 200 else { throw ESPNClientError.badResponse }
        return try decodeSchedulePayload(data, teamId: team.espnTeamId)
    }

    private func decodeSchedulePayload(_ data: Data, teamId: String) throws -> [ScheduledGame] {
        let root = try JSONDecoder().decode(ESPNScheduleEnvelopeBackend.self, from: data)
        let now = Date()
        return root.events.compactMap { ev -> ScheduledGame? in
            guard let comp = ev.competitions.first else { return nil }
            guard let start = ESPNDateParsing.parse(ev.date) else { return nil }
            let competitors = comp.competitors
            guard let mine = competitors.first(where: { $0.team.id == teamId }) else { return nil }
            let other = competitors.first(where: { $0.team.id != teamId })
            let isHome = mine.homeAway == "home"
            let opp = other?.team.displayName ?? "TBD"
            let venue = comp.venue
            let addr = venue?.address
            return ScheduledGame(
                id: ev.id,
                startDate: start,
                title: ev.name,
                opponentName: opp,
                isHome: isHome,
                venueName: venue?.fullName ?? (isHome ? "Home" : "Away"),
                city: addr?.city,
                state: addr?.state,
                country: addr?.country
            )
        }
        .filter { $0.startDate >= now.addingTimeInterval(-3 * 60 * 60) }
        .sorted { $0.startDate < $1.startDate }
    }

}

// Duplicated minimal envelope for backend JSON (keeps FanTracker target self-contained).
private struct ESPNScheduleEnvelopeBackend: Decodable {
    let events: [ESPNEventBackend]
}

private struct ESPNEventBackend: Decodable {
    let id: String
    let date: String
    let name: String
    let competitions: [ESPNCompetitionBackend]
}

private struct ESPNCompetitionBackend: Decodable {
    let venue: ESPNVenueBackend?
    let competitors: [ESPNCompetitorBackend]
}

private struct ESPNVenueBackend: Decodable {
    let fullName: String?
    let address: ESPNAddressBackend?
}

private struct ESPNAddressBackend: Decodable {
    let city: String?
    let state: String?
    let country: String?
}

private struct ESPNCompetitorBackend: Decodable {
    let homeAway: String?
    let team: ESPNCompetitorTeamBackend
}

private struct ESPNCompetitorTeamBackend: Decodable {
    let id: String
    let displayName: String
}
