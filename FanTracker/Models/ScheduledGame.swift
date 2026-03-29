import Foundation

struct ScheduledGame: Identifiable, Hashable {
    let id: String
    let startDate: Date
    let title: String
    let opponentName: String
    let isHome: Bool
    let venueName: String
    let city: String?
    let state: String?
    let country: String?
}
