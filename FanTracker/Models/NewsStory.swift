import Foundation

struct NewsStory: Identifiable, Hashable {
    let id: String
    let headline: String
    let summary: String?
    let published: Date?
    let imageURL: String?
    let articleURL: String?
}
