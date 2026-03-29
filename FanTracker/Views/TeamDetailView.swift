import SwiftUI

struct TeamDetailView: View {
    let team: FollowedTeam

    @State private var schedule: [ScheduledGame] = []
    @State private var news: [NewsStory] = []
    @State private var nextGameWeather: VenueWeather?
    @State private var isLoading = true
    @State private var loadError: String?
    @State private var showAllGames = false
    @State private var showAllNews = false

    private static let gameDate: DateFormatter = {
        let f = DateFormatter()
        f.dateStyle = .medium
        f.timeStyle = .short
        return f
    }()

    private var gamesInWindow: [ScheduledGame] {
        Self.gamesWithinNextDays(schedule, days: 15)
    }

    /// Games in the window after the one highlighted in “Next game” (no duplicate of the hero).
    private var gamesAfterNextInWindow: [ScheduledGame] {
        guard gamesInWindow.count > 1 else { return [] }
        return Array(gamesInWindow.dropFirst())
    }

    private var visibleGames: [ScheduledGame] {
        let rest = gamesAfterNextInWindow
        return showAllGames ? rest : Array(rest.prefix(3))
    }

    private var visibleNews: [NewsStory] {
        showAllNews ? news : Array(news.prefix(3))
    }

    var body: some View {
        List {
            if let next = gamesInWindow.first {
                Section {
                    NextGameHero(
                        team: team,
                        game: next,
                        weather: nextGameWeather
                    )
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                }
            }

            Section("Upcoming games (next 15 days)") {
                if gamesInWindow.isEmpty && !isLoading {
                    Text("No upcoming games in the next 15 days.")
                        .foregroundStyle(.secondary)
                } else if !gamesInWindow.isEmpty && gamesAfterNextInWindow.isEmpty && !isLoading {
                    Text("No other games in the next 15 days beyond the one above.")
                        .foregroundStyle(.secondary)
                }
                ForEach(visibleGames) { g in
                    GameRowView(game: g, dateFormatter: Self.gameDate)
                }
                if gamesAfterNextInWindow.count > 3 {
                    Button(showAllGames ? "Show fewer games" : "Show more games") {
                        showAllGames.toggle()
                    }
                    .font(.subheadline.weight(.semibold))
                }
            }

            Section("Team news") {
                if news.isEmpty && !isLoading {
                    Text("No recent headlines.")
                        .foregroundStyle(.secondary)
                }
                ForEach(visibleNews) { article in
                    if let url = article.articleURL.flatMap(URL.init(string:)) {
                        Link(destination: url) {
                            NewsRow(article: article)
                        }
                    } else {
                        NewsRow(article: article)
                    }
                }
                if news.count > 3 {
                    Button(showAllNews ? "Show fewer headlines" : "Show more headlines") {
                        showAllNews.toggle()
                    }
                    .font(.subheadline.weight(.semibold))
                }
            }

            Section("Team trivia") {
                TeamTriviaSection(team: team)
            }
        }
        .navigationTitle(team.abbreviation)
        .navigationBarTitleDisplayMode(.inline)
        .overlay {
            if isLoading {
                ProgressView()
                    .padding()
                    .background(.ultraThinMaterial, in: Capsule())
            }
        }
        .alert("Something went wrong", isPresented: Binding(
            get: { loadError != nil },
            set: { if !$0 { loadError = nil } }
        )) {
            Button("OK") { loadError = nil }
        } message: {
            Text(loadError ?? "")
        }
        .task(id: team.id) { await load() }
        .onChange(of: team.id) { _, _ in
            showAllGames = false
            showAllNews = false
        }
    }

    private func load() async {
        isLoading = true
        loadError = nil
        defer { isLoading = false }
        do {
            async let s = TeamDataService.shared.loadSchedule(team: team)
            async let n = TeamDataService.shared.loadNews(team: team)
            schedule = try await s
            news = try await n
            let windowed = Self.gamesWithinNextDays(schedule, days: 15)
            if let first = windowed.first {
                nextGameWeather = await TeamDataService.shared.loadWeather(for: first)
            } else {
                nextGameWeather = nil
            }
        } catch {
            loadError = error.localizedDescription
        }
    }

    /// Upcoming games from now through `days` days ahead (inclusive window by calendar day is unnecessary; ESPN times are absolute).
    private static func gamesWithinNextDays(_ schedule: [ScheduledGame], days: Int) -> [ScheduledGame] {
        let now = Date()
        guard let end = Calendar.current.date(byAdding: .day, value: days, to: now) else { return [] }
        return schedule
            .filter { $0.startDate >= now && $0.startDate <= end }
            .sorted { $0.startDate < $1.startDate }
    }
}

private struct GameRowView: View {
    let game: ScheduledGame
    let dateFormatter: DateFormatter

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(game.title).font(.headline)
            Text(dateFormatter.string(from: game.startDate))
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Label(locationLine(game), systemImage: "mappin.and.ellipse")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
    }

    private func locationLine(_ g: ScheduledGame) -> String {
        var parts: [String] = [g.venueName]
        if let c = g.city { parts.append(c) }
        if let s = g.state { parts.append(s) }
        return parts.joined(separator: " · ")
    }
}

private struct NextGameHero: View {
    let team: FollowedTeam
    let game: ScheduledGame
    let weather: VenueWeather?

    private static let df: DateFormatter = {
        let f = DateFormatter()
        f.dateStyle = .long
        f.timeStyle = .short
        return f
    }()

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Next game")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            Text(game.title)
                .font(.title2.weight(.bold))
            Text(Self.df.string(from: game.startDate))
                .font(.subheadline)
                .foregroundStyle(.secondary)

            VStack(alignment: .leading, spacing: 8) {
                Label(game.venueName, systemImage: "building.2.fill")
                Label(locationSubtitle, systemImage: "mappin.circle.fill")
            }
            .font(.subheadline.weight(.medium))

            if let weather {
                Divider()
                HStack(alignment: .top, spacing: 16) {
                    Image(systemName: "cloud.sun.fill")
                        .font(.largeTitle)
                        .symbolRenderingMode(.multicolor)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Weather near venue")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Text(String(format: "%.0f°C", weather.temperatureC))
                            .font(.title.weight(.bold))
                        Text(weather.conditionDescription)
                            .font(.subheadline)
                        Text("Wind \(Int(weather.windKph)) km/h · \(weather.locationLabel)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            } else if game.city != nil {
                Text("Weather unavailable for this venue location.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color.accentColor.opacity(0.12))
        )
        .padding(.vertical, 8)
    }

    private var locationSubtitle: String {
        [game.city, game.state].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", ")
    }
}

private struct NewsRow: View {
    let article: NewsStory

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            AsyncImage(url: article.imageURL.flatMap(URL.init(string:))) { phase in
                switch phase {
                case .success(let img):
                    img.resizable().scaledToFill()
                default:
                    Color.secondary.opacity(0.15)
                }
            }
            .frame(width: 72, height: 72)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

            VStack(alignment: .leading, spacing: 4) {
                Text(article.headline)
                    .font(.headline)
                    .multilineTextAlignment(.leading)
                if let s = article.summary {
                    Text(s)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(3)
                }
            }
        }
        .padding(.vertical, 4)
    }
}
