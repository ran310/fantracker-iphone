import Foundation

struct FollowedTeam: Codable, Identifiable, Hashable {
    let league: League
    let espnTeamId: String
    let name: String
    let abbreviation: String
    let logoURL: String?

    var id: String { "\(league.rawValue)-\(espnTeamId)" }
}
