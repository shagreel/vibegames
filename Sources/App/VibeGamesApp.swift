import SwiftUI

/// How the suite should appear. `system` follows the device setting.
enum AppearancePreference: String, CaseIterable, Identifiable {
    case system
    case light
    case dark

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: return "Match System"
        case .light: return "Light"
        case .dark: return "Dark"
        }
    }

    /// For the segmented control in Preferences, where "Match System" does not
    /// fit in a third of the width.
    var shortTitle: String {
        switch self {
        case .system: return "System"
        case .light: return "Light"
        case .dark: return "Dark"
        }
    }

    var symbol: String {
        switch self {
        case .system: return "circle.lefthalf.filled"
        case .light: return "sun.max.fill"
        case .dark: return "moon.fill"
        }
    }

    /// `nil` hands the decision back to the system.
    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

@main
struct VibeGamesApp: App {
    init() {
        // Tolerant of a missing GoogleService-Info.plist: solo play still works.
        FirebaseBootstrapper.configure()
        // A note written while offline goes as soon as the connection is back.
        FeedbackService.observeConnection()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
        }
    }
}

/// Navigation root for the whole suite. New games are wired in here.
struct RootView: View {
    @AppStorage("vibegames.appearance") private var appearance = AppearancePreference.system.rawValue
    @Environment(\.scenePhase) private var scenePhase
    @State private var path = NavigationPath()

    var body: some View {
        NavigationStack(path: $path) {
            HomeView(openGame: { path.append($0) })
                .navigationDestination(for: GameRoute.self) { route in
                    switch route {
                    case .vibeFive:
                        VibeFiveView()
                    case .vibeWords:
                        VibeWordsView()
                    case .vibeSudoku:
                        VibeSudokuView()
                    case .vibeTrio:
                        VibeTrioView()
                    case .vibeBlurt:
                        VibeBlurtView()
                    case .vibeTen:
                        VibeTenView()
                    case .vibeDoodle:
                        VibeDoodleView()
                    }
                }
                .navigationDestination(for: UtilityRoute.self) { route in
                    switch route {
                    case .list:
                        UtilitiesView()
                    case .dice:
                        DiceView()
                    case .firstPlayer:
                        FirstPlayerView()
                    }
                }
        }
        // Not forced: the palette resolves per appearance, so the suite follows
        // the device unless the player overrides it from the hub.
        .preferredColorScheme(AppearancePreference(rawValue: appearance)?.colorScheme)
        .tint(.accentColor)
        // Notes that were saved while the phone was offline go as soon as the
        // app is in front of somebody again. The outbox is keyed by note id, so
        // running this on launch and on every return cannot duplicate one.
        .task { await FeedbackService.retryPending() }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            Task { await FeedbackService.flushPending() }
        }
    }
}
