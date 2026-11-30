import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// Hub screen: pick a game.
struct HomeView: View {
    @AppStorage(PlayerIdentity.nameKey) private var storedName = ""
    @AppStorage(PlayerIdentity.askedKey) private var promptAnswered = ""

    @State private var showingPreferences = false
    @State private var showingNamePrompt = false
    @State private var games: [GameEntry] = GameOrder.load()
    @State private var draggingGameID: String?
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
                             isNew: entry.isNew && !completedGameIDs.contains(entry.id))
                        // No handles and no edit mode: a long press lifts the
                        // card, and dragging it over another card reorders
                        // them. The order is saved as it changes.
                        .onDrag {
                            draggingGameID = entry.id
                            return NSItemProvider(object: entry.id as NSString)
                        } preview: {
                            // A full-size clear preview is accepted by the
                            // system; a one-point one fell back to a snapshot
                            // of the card, which brought the page behind it and
                            // left white outside the rounded corners.
                            Color.clear
                                .frame(width: max(1, UIScreen.main.bounds.width - 40),
                                       height: 96)
                        }
                        .onDrop(of: [UTType.text],
                                delegate: GameDropDelegate(targetID: entry.id,
                                                           games: $games,
                                                           draggingGameID: $draggingGameID))
                }

                UtilitiesButton()
                    .padding(.top, 4)

                footer
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 40)
        }
        // A card dragged to the top edge lands at the very top, even when the
        // list is scrolled and the first card is off screen. It exists only
        // while a card is being dragged, so it never blocks the header.
        .overlay(alignment: .top) {
            if draggingGameID != nil {
                Color.clear
                    .frame(height: 72)
                    .contentShape(Rectangle())
                    .onDrop(of: [UTType.text],
                            delegate: MoveToTopDropDelegate(games: $games,
                                                            draggingGameID: $draggingGameID))
            }
        }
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

/// A game's row on the hub: the shared tile, wrapped in the navigation that
/// opens it. The look itself lives in `HubTile`.
struct GameCard: View {
    let entry: GameEntry
    let isNew: Bool

    var body: some View {
        if let route = entry.route {
            NavigationLink(value: route) {
                tile(hint: "Opens the game")
            }
            .buttonStyle(PressableCardStyle())
        } else {
            tile(hint: "")
                .opacity(0.5)
                .accessibilityLabel("\(entry.title), coming soon")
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

/// Reorders the hub as the dragged card passes over another one.
///
/// A drop delegate rather than a list edit mode: edit mode puts drag handles on
/// every card, and the hub is meant to look exactly the same whether or not the
/// player has discovered that the cards can be rearranged.
private struct GameDropDelegate: DropDelegate {
    let targetID: String
    @Binding var games: [GameEntry]
    @Binding var draggingGameID: String?

    func dropEntered(info: DropInfo) {
        guard let draggingGameID,
              draggingGameID != targetID,
              let from = games.firstIndex(where: { $0.id == draggingGameID }),
              let to = games.firstIndex(where: { $0.id == targetID }) else {
            return
        }

        withAnimation(.snappy(duration: 0.2)) {
            games.move(fromOffsets: IndexSet(integer: from),
                       toOffset: to > from ? to + 1 : to)
        }
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        guard draggingGameID != nil else { return nil }
        return DropProposal(operation: .move)
    }

    func performDrop(info: DropInfo) -> Bool {
        guard draggingGameID != nil else { return false }
        draggingGameID = nil
        return true
    }
}

/// The top-edge target: a card dropped there goes to the front of the list.
///
/// Without it, reaching the top meant dropping exactly on the first card. When
/// the list is scrolled that card may not be on screen at all, which is why a
/// card could not be moved to the very top.
private struct MoveToTopDropDelegate: DropDelegate {
    @Binding var games: [GameEntry]
    @Binding var draggingGameID: String?

    func dropEntered(info: DropInfo) {
        moveToTop()
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        guard draggingGameID != nil else { return nil }
        return DropProposal(operation: .move)
    }

    func performDrop(info: DropInfo) -> Bool {
        guard draggingGameID != nil else { return false }
        moveToTop()
        draggingGameID = nil
        return true
    }

    private func moveToTop() {
        guard let draggingGameID,
              let from = games.firstIndex(where: { $0.id == draggingGameID }),
              from > 0 else {
            return
        }
        withAnimation(.snappy(duration: 0.2)) {
            games.move(fromOffsets: IndexSet(integer: from), toOffset: 0)
        }
    }
}
