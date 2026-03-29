import Foundation

struct TeamSummary: Identifiable, Hashable {
    let id: String
    let name: String
    let abbreviation: String
    let logoURL: String?
    /// Franchise city/region label from ESPN (e.g. "Brooklyn").
    let location: String?
    /// Short club name from ESPN (e.g. "Nets").
    let nickname: String?
}
