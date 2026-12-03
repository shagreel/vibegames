import SwiftUI

/// The share control in the header's corner, in every game.
///
/// The games each had their own copy of this — the same arrow, the same circle
/// style, the same spoken label — and one of them had drifted: Vibe Doodle's was
/// a labelled capsule down beside the room code instead of the corner. It is one
/// definition now, so a game cannot word it differently and a fix reaches all of
/// them at once.
///
/// The bounds are not decoration. On iPad a bare `ShareLink` claims touches to
/// the *left* of the arrow it draws, across the settings button beside it: a tap
/// on the sliders did nothing at all, while a tap a few points further left
/// opened the settings sheet — and the Doodle lobby's UI test, which taps the
/// sliders, failed on iPad and passed on iPhone. Constraining the control to the
/// circle it paints keeps the hit area where the icon is; the corner's spacing
/// then only decides how it looks.
struct ShareGameButton: View {
    /// For the invitation's wording and its link.
    let game: AppAnalytics.Game
    /// The game's class prefix, for the button's identifier: `trio.share`.
    let prefix: String
    /// The room, when there is one. No room, no invite, no button.
    let code: String?

    var body: some View {
        if let code, !code.isEmpty {
            ShareLink(item: GameInvite.text(game: game, code: code)) {
                Image(systemName: "square.and.arrow.up")
            }
            .buttonStyle(VibeIconButtonStyle())
            .frame(width: 45, height: 45)
            .contentShape(Circle())
            .accessibilityLabel("Share game code")
            .accessibilityIdentifier("\(prefix).share")
        }
    }
}
