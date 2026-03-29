import Foundation
import SwiftUI

final class FavoritesStore: ObservableObject {
    @Published private(set) var teams: [FollowedTeam] = []

    private let storageKey = "fantracker.followedTeams"

    init() {
        load()
    }

    func add(_ team: FollowedTeam) {
        if teams.contains(where: { $0.id == team.id }) { return }
        teams.append(team)
        teams.sort { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        save()
    }

    func remove(_ team: FollowedTeam) {
        teams.removeAll { $0.id == team.id }
        save()
    }

    private func load() {
        guard let data = UserDefaults.standard.data(forKey: storageKey) else { return }
        if let decoded = try? JSONDecoder().decode([FollowedTeam].self, from: data) {
            teams = decoded.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        }
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(teams) else { return }
        UserDefaults.standard.set(data, forKey: storageKey)
    }
}
