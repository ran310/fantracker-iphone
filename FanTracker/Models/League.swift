import Foundation

enum League: String, CaseIterable, Codable, Identifiable {
    case nfl
    case nhl
    case mlb
    case nba

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .nfl: return "NFL"
        case .nhl: return "NHL"
        case .mlb: return "MLB"
        case .nba: return "NBA"
        }
    }

    /// ESPN site API path segment after `sports/` (e.g. football/nfl).
    var espnSitePath: String {
        switch self {
        case .nfl: return "football/nfl"
        case .nba: return "basketball/nba"
        case .mlb: return "baseball/mlb"
        case .nhl: return "hockey/nhl"
        }
    }
}
