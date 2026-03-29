import Foundation

enum ESPNClientError: Error {
    case invalidURL
    case badResponse
    case decodeFailed
}

/// Talks to ESPN’s public site JSON endpoints (the same data pyespn uses).
final class ESPNClient {
    static let shared = ESPNClient()

    private let session: URLSession
    private let decoder: JSONDecoder

    private init() {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 30
        session = URLSession(configuration: config)
        decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
    }

    func fetchTeams(league: League) async throws -> [TeamSummary] {
        let urlString = "https://site.api.espn.com/apis/site/v2/sports/\(league.espnSitePath)/teams"
        guard let url = URL(string: urlString) else { throw ESPNClientError.invalidURL }
        let (data, response) = try await session.data(from: url)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw ESPNClientError.badResponse }
        let root = try JSONDecoder().decode(ESPNTeamsEnvelope.self, from: data)
        guard let entries = root.sports.first?.leagues.first?.teams else { return [] }
        return entries.compactMap { row in
            let t = row.team
            let logo = t.logos?.first(where: { $0.rel?.contains("default") == true })?.href ?? t.logos?.first?.href
            return TeamSummary(
                id: t.id,
                name: t.displayName,
                abbreviation: t.abbreviation,
                logoURL: logo,
                location: t.location,
                nickname: t.shortDisplayName ?? t.name
            )
        }
    }

    func fetchTeamProfile(league: League, teamId: String) async throws -> TeamProfileSnapshot {
        let urlString = "https://site.api.espn.com/apis/site/v2/sports/\(league.espnSitePath)/teams/\(teamId)"
        guard let url = URL(string: urlString) else { throw ESPNClientError.invalidURL }
        let (data, response) = try await session.data(from: url)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw ESPNClientError.badResponse }
        let root = try JSONDecoder().decode(ESPNTeamDetailEnvelope.self, from: data)
        let t = root.team
        let overall = t.record?.items.first(where: { $0.type == "total" })?.summary
            ?? t.record?.items.first?.summary
        return TeamProfileSnapshot(
            displayName: t.displayName,
            abbreviation: t.abbreviation,
            location: t.location,
            shortDisplayName: t.shortDisplayName ?? t.name,
            standingSummary: t.standingSummary,
            overallRecordSummary: overall
        )
    }

    func fetchSchedule(league: League, teamId: String) async throws -> [ScheduledGame] {
        let urlString = "https://site.api.espn.com/apis/site/v2/sports/\(league.espnSitePath)/teams/\(teamId)/schedule"
        guard let url = URL(string: urlString) else { throw ESPNClientError.invalidURL }
        let (data, response) = try await session.data(from: url)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw ESPNClientError.badResponse }
        return try decodeScheduleEvents(data: data, league: league, teamId: teamId)
    }

    func fetchNews(league: League, teamId: String, limit: Int = 12) async throws -> [NewsStory] {
        var c = URLComponents(string: "https://site.api.espn.com/apis/site/v2/sports/\(league.espnSitePath)/news")!
        c.queryItems = [URLQueryItem(name: "team", value: teamId), URLQueryItem(name: "limit", value: "\(limit)")]
        guard let url = c.url else { throw ESPNClientError.invalidURL }
        let (data, response) = try await session.data(from: url)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw ESPNClientError.badResponse }
        let root = try JSONDecoder().decode(ESPNNewsEnvelope.self, from: data)
        return root.articles.map { a in
            let img = a.images?.first?.url
            let link = a.links?.web?.href ?? a.links?.mobile?.href
            return NewsStory(
                id: "\(a.id)",
                headline: a.headline,
                summary: a.description,
                published: a.published.flatMap { ESPNDateParsing.parse($0) },
                imageURL: img,
                articleURL: link
            )
        }
    }

    private func decodeScheduleEvents(data: Data, league: League, teamId: String) throws -> [ScheduledGame] {
        let root = try JSONDecoder().decode(ESPNScheduleEnvelope.self, from: data)
        let now = Date()

        let games: [ScheduledGame] = root.events.compactMap { ev in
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
                venueName: venue?.fullName ?? (isHome ? "Home venue TBD" : "Away"),
                city: addr?.city,
                state: addr?.state,
                country: addr?.country
            )
        }

        return games
            .filter { $0.startDate >= now.addingTimeInterval(-3 * 60 * 60) }
            .sorted { $0.startDate < $1.startDate }
    }

}

// MARK: - ESPN DTOs

private struct ESPNTeamsEnvelope: Decodable {
    let sports: [ESPNSport]
}

private struct ESPNSport: Decodable {
    let leagues: [ESPNLeagueTeams]
}

private struct ESPNLeagueTeams: Decodable {
    let teams: [ESPNTeamRow]?
}

private struct ESPNTeamRow: Decodable {
    let team: ESPNTeamDTO
}

private struct ESPNTeamDTO: Decodable {
    let id: String
    let displayName: String
    let abbreviation: String
    let location: String?
    let name: String?
    let shortDisplayName: String?
    let logos: [ESPNLogo]?
}

private struct ESPNTeamDetailEnvelope: Decodable {
    let team: ESPNTeamDetailTeam
}

private struct ESPNTeamDetailTeam: Decodable {
    let displayName: String
    let abbreviation: String
    let location: String?
    let name: String?
    let shortDisplayName: String?
    let standingSummary: String?
    let record: ESPNTeamRecordBlock?
}

private struct ESPNTeamRecordBlock: Decodable {
    let items: [ESPNTeamRecordItem]
}

private struct ESPNTeamRecordItem: Decodable {
    let type: String?
    let summary: String?
}

private struct ESPNLogo: Decodable {
    let href: String
    let rel: [String]?
}

private struct ESPNScheduleEnvelope: Decodable {
    let events: [ESPNEvent]
}

private struct ESPNEvent: Decodable {
    let id: String
    let date: String
    let name: String
    let competitions: [ESPNCompetition]
}

private struct ESPNCompetition: Decodable {
    let venue: ESPNVenue?
    let competitors: [ESPNCompetitor]
}

private struct ESPNVenue: Decodable {
    let fullName: String?
    let address: ESPNAddress?
}

private struct ESPNAddress: Decodable {
    let city: String?
    let state: String?
    let country: String?
}

private struct ESPNCompetitor: Decodable {
    let homeAway: String?
    let team: ESPNCompetitorTeam
}

private struct ESPNCompetitorTeam: Decodable {
    let id: String
    let displayName: String
}

private struct ESPNNewsEnvelope: Decodable {
    let articles: [ESPNArticle]
}

private struct ESPNArticle: Decodable {
    let id: Int
    let headline: String
    let description: String?
    let published: String?
    let images: [ESPNArticleImage]?
    let links: ESPNArticleLinks?
}

private struct ESPNArticleImage: Decodable {
    let url: String?
}

private struct ESPNArticleLinks: Decodable {
    let web: ESPNLinkHref?
    let mobile: ESPNLinkHref?
}

private struct ESPNLinkHref: Decodable {
    let href: String?
}
