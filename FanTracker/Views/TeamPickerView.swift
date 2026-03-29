import SwiftUI

struct TeamPickerView: View {
    let league: League

    @EnvironmentObject private var favorites: FavoritesStore
    @Environment(\.dismiss) private var dismiss

    @State private var teams: [TeamSummary] = []
    @State private var errorMessage: String?
    @State private var isLoading = true

    var body: some View {
        Group {
            if isLoading {
                ProgressView("Loading teams…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let errorMessage {
                ContentUnavailableView("Couldn’t load teams", systemImage: "wifi.exclamationmark", description: Text(errorMessage))
            } else {
                List(teams) { t in
                    Button {
                        add(t)
                    } label: {
                        HStack(spacing: 12) {
                            AsyncImage(url: t.logoURL.flatMap(URL.init(string:))) { phase in
                                switch phase {
                                case .success(let img):
                                    img.resizable().scaledToFit()
                                default:
                                    Image(systemName: "photo").foregroundStyle(.secondary)
                                }
                            }
                            .frame(width: 36, height: 36)
                            Text(t.name)
                                .foregroundStyle(.primary)
                            Spacer()
                            Image(systemName: "plus.circle.fill").foregroundStyle(.tint)
                        }
                    }
                }
            }
        }
        .navigationTitle(league.displayName)
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
    }

    private func load() async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            teams = try await ESPNClient.shared.fetchTeams(league: league)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func add(_ t: TeamSummary) {
        let ft = FollowedTeam(
            league: league,
            espnTeamId: t.id,
            name: t.name,
            abbreviation: t.abbreviation,
            logoURL: t.logoURL
        )
        favorites.add(ft)
        dismiss()
    }
}
