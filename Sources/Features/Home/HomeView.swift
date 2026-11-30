import SwiftUI

/// Hub screen: pick a game.
struct HomeView: View {
    @AppStorage(PlayerIdentity.nameKey) private var storedName = ""
    @AppStorage(PlayerIdentity.askedKey) private var promptAnswered = ""

    let openGame: (GameRoute) -> Void

    @State private var showingPreferences = false
    @State private var showingNamePrompt = false
    @State private var games: [GameEntry] = GameOrder.load()
    @State private var draggingGameID: String?
    @State private var dragTargetID: String?
    @State private var cardFrames: [String: CGRect] = [:]
    @State private var completedGameIDs = GameCompletionStore.completed()

    /// Read through `PlayerIdentity` so a field of nothing but spaces counts as
    /// no name here too, rather than only where the games look.
    private var name: String? { PlayerIdentity.clean(storedName) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header

                ForEach(games) { entry in
                    GameCard(entry: entry,
                             isNew: entry.isNew && !completedGameIDs.contains(entry.id),
                             onOpen: entry.route.map { route in
                                 { openGame(route) }
                             },
                             onDragBegan: { _ in beginDrag(entry) },
                             onDragChanged: updateDrag,
                             onDragEnded: endDrag)
                        // No handles and no edit mode: one long press picks a
                        // card up and the same finger moves it. The order is
                        // saved as it changes.
                        .background {
                            GeometryReader { geometry in
                                Color.clear.preference(
                                    key: GameCardFramesKey.self,
                                    value: [entry.id: geometry.frame(in: .global)])
                            }
                        }
                }

                UtilitiesButton()
                    .padding(.top, 4)

                footer
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 40)
            .onPreferenceChange(GameCardFramesKey.self) { cardFrames = $0 }
        }
        .scrollDisabled(draggingGameID != nil)
        .vibeCanvas()
        .onChange(of: games.map(\.id)) { _, _ in
            GameOrder.save(games)
        }
        // A game is completed on another screen, so pick the result up when the
        // hub comes back into view and take its NEW badge down then.
        .onAppear {
            completedGameIDs = GameCompletionStore.completed()
        }
        .onReceive(NotificationCenter.default.publisher(for: GameCompletionStore.didChange)) { _ in
            completedGameIDs = GameCompletionStore.completed()
        }
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $showingPreferences) {
            PreferencesView()
        }
        .sheet(isPresented: $showingNamePrompt) {
            NamePromptView.firstRun { chosen in
                if let chosen { PlayerIdentity.name = chosen }
                // Answered or waved away, it does not ask again — a skipped
                // prompt can still be filled in from the name chip.
                promptAnswered = PlayerIdentity.askedValue
                showingNamePrompt = false
            }
        }
        .task {
            AppAnalytics.screen("hub")
            // Asked once, at the front door. The games that need a name used to
            // ask for it themselves, in the middle of their own lobby.
            if name == nil, promptAnswered.isEmpty { showingNamePrompt = true }
        }
    }

    private func beginDrag(_ entry: GameEntry) {
        guard draggingGameID == nil else { return }
        draggingGameID = entry.id
        dragTargetID = nil
        Haptics.shared.tap()
    }

    private func updateDrag(_ location: CGPoint) {
        guard let id = draggingGameID,
              let from = games.firstIndex(where: { $0.id == id }) else {
            return
        }

        // The top edge of the screen is always the front of the list, even
        // when the list is scrolled and the first card is off screen.
        if location.y < 72 {
            guard dragTargetID != "top" else { return }
            dragTargetID = "top"
            moveDraggedGame(from: from, to: 0)
            return
        }

        guard let target = games.first(where: {
            $0.id != id && cardFrames[$0.id]?.contains(location) == true
        }), let to = games.firstIndex(where: { $0.id == target.id }) else {
            dragTargetID = nil
            return
        }

        guard dragTargetID != target.id else { return }
        dragTargetID = target.id
        moveDraggedGame(from: from, to: to)
    }

    private func moveDraggedGame(from: Int, to target: Int) {
        guard target != from else { return }
        let offset = target > from ? target + 1 : target
        withAnimation(.snappy(duration: 0.2)) {
            games.move(fromOffsets: IndexSet(integer: from), toOffset: offset)
        }
    }

    private func endDrag() {
        draggingGameID = nil
        dragTargetID = nil
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .center) {
                Text("VIBE GAMES")
                    .font(.system(size: 34, weight: .black, design: .rounded))
                    .kerning(1)
                    .foregroundStyle(VibeTheme.primaryText)
                    .accessibilityAddTraits(.isHeader)

                Spacer(minLength: 12)
                SupportButton()
                preferencesButton
            }

            Text("Quick party games. Pass it round.")
                .font(.system(size: 15, weight: .medium, design: .rounded))
                .foregroundStyle(VibeTheme.secondaryText)

            nameChip

        }
        .padding(.bottom, 6)
    }

    /// The whole of the settings, in one place. It used to be appearance only,
    /// which left the player's name with nowhere to live but inside each game.
    private var preferencesButton: some View {
        Button {
            showingPreferences = true
        } label: {
            Image(systemName: "gearshape.fill")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(VibeTheme.primaryText)
                .frame(width: 40, height: 40)
                .background(Circle().fill(VibeTheme.surfaceStrong))
                .overlay(Circle().stroke(VibeTheme.hairline, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Preferences")
        .accessibilityIdentifier("hub.preferences")
    }

    /// Says who the app thinks you are, and is the short way to change it.
    private var nameChip: some View {
        Button {
            showingPreferences = true
        } label: {
            HStack(spacing: 6) {
                Image(systemName: name == nil ? "person.badge.plus" : "person.fill")
                    .font(.system(size: 12, weight: .bold))
                Text(name.map { "Playing as \($0)" } ?? "Add your name")
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
            }
            .foregroundStyle(name == nil ? VibeTheme.secondaryText : VibeTheme.primaryText)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(Capsule().fill(VibeTheme.surface))
            .overlay(Capsule().stroke(VibeTheme.hairline, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .padding(.top, 4)
        .accessibilityIdentifier("hub.playerName")
    }

    private var footer: some View {
        VStack(spacing: 14) {
            HStack(spacing: 8) {
                Image(systemName: "hammer.fill")
                Text("More games on the way.")
            }
            .font(.system(size: 13, weight: .medium, design: .rounded))
            .foregroundStyle(VibeTheme.tertiaryText)

            // The ways-to-help line came out when the tip went in. Pointing at a
            // page whose ways to help include a Venmo link is exactly the
            // steering guideline 3.1.1 forbids for something sold in the app, and
            // the tip is sold in the app now.
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 8)
    }
}

/// A game's row on the hub. The touch surface over the tile handles both the
/// tap that opens the game and the long press that starts a reorder.
struct GameCard: View {
    let entry: GameEntry
    let isNew: Bool
    let onOpen: (() -> Void)?
    let onDragBegan: (CGPoint) -> Void
    let onDragChanged: (CGPoint) -> Void
    let onDragEnded: () -> Void

    var body: some View {
        tile(hint: entry.isAvailable ? "Opens the game" : "")
            .opacity(entry.isAvailable ? 1 : 0.5)
            .accessibilityLabel(entry.isAvailable
                                ? "\(entry.title), \(isNew ? "NEW, " : "")\(entry.tagline)"
                                : "\(entry.title), coming soon")
            .accessibilityAddTraits(entry.isAvailable ? .isButton : [])
            .overlay {
                if entry.isAvailable, let onOpen {
                    HomeCardDragOverlay(onTap: onOpen,
                                        onLongPressBegan: onDragBegan,
                                        onLongPressChanged: onDragChanged,
                                        onLongPressEnded: onDragEnded)
                }
            }
    }

    private func tile(hint: String) -> HubTile {
        HubTile(title: entry.title,
                tagline: entry.tagline,
                symbol: entry.symbol,
                gradient: entry.gradient,
                identifier: "game.\(entry.id)",
                hint: hint,
                isAvailable: entry.isAvailable,
                isNew: isNew)
    }
}

/// The visible frames of the cards, used to decide which card the finger is
/// over while a long-press drag is in progress.
private struct GameCardFramesKey: PreferenceKey {
    static var defaultValue: [String: CGRect] = [:]

    static func reduce(value: inout [String: CGRect],
                       nextValue: () -> [String: CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { $1 })
    }
}
