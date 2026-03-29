import SwiftUI

struct HomeView: View {
    @EnvironmentObject private var favorites: FavoritesStore
    @State private var showAddFlow = false

    var body: some View {
        NavigationStack {
            Group {
                if favorites.teams.isEmpty {
                    ContentUnavailableView(
                        "No teams yet",
                        systemImage: "sportscourt",
                        description: Text("Pick a league, choose a team, and FanTracker will keep schedules and headlines in one place.")
                    )
                } else {
                    List {
                        ForEach(favorites.teams) { team in
                            NavigationLink(value: team) {
                                TeamRowView(team: team)
                            }
                        }
                        .onDelete { offsets in
                            offsets.map { favorites.teams[$0] }.forEach(favorites.remove)
                        }
                    }
                    .navigationDestination(for: FollowedTeam.self) { team in
                        TeamDetailView(team: team)
                    }
                }
            }
            .navigationTitle("FanTracker")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        showAddFlow = true
                    } label: {
                        Label("Add team", systemImage: "plus")
                    }
                }
            }
            .sheet(isPresented: $showAddFlow) {
                NavigationStack {
                    LeaguePickerView()
                }
                .environmentObject(favorites)
            }
            .onAppear {
                if favorites.teams.isEmpty {
                    showAddFlow = true
                }
            }
        }
    }
}

private struct TeamRowView: View {
    let team: FollowedTeam

    var body: some View {
        HStack(spacing: 12) {
            AsyncImage(url: team.logoURL.flatMap(URL.init(string:))) { phase in
                switch phase {
                case .success(let img):
                    img.resizable().scaledToFit()
                default:
                    Image(systemName: "photo").foregroundStyle(.secondary)
                }
            }
            .frame(width: 40, height: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text(team.name).font(.headline)
                Text(team.league.displayName).font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }
}

#Preview {
    HomeView()
        .environmentObject(FavoritesStore())
}
