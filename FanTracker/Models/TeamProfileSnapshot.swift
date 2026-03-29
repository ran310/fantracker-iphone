import Foundation

struct TeamProfileSnapshot: Sendable {
    let displayName: String
    let abbreviation: String
    let location: String?
    let shortDisplayName: String?
    let standingSummary: String?
    let overallRecordSummary: String?
}
