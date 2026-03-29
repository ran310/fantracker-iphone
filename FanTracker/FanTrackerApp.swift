import SwiftUI

@main
struct FanTrackerApp: App {
    @StateObject private var favorites = FavoritesStore()

    var body: some Scene {
        WindowGroup {
            HomeView()
                .environmentObject(favorites)
        }
    }
}
