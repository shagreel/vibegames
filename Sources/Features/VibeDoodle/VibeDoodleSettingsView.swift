import SwiftUI

/// Vibe Doodle's settings sheet.
///
/// The player's name and appearance, and — in a room — the drawing clock. The
/// clock is a fact about the room rather than a switch on one phone, so the host
/// sets it before the start and everybody reads it.
struct VibeDoodleSettingsView: View {
    @ObservedObject var model: VibeDoodleModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 26) {
                    GameSettingsSections()
                    if model.isShared {
                        drawTimeSection
                    }
                }
                .padding(20)
            }
            .vibeCanvas()
            .navigationTitle("Game Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .fontWeight(.semibold)
                        .accessibilityIdentifier("doodleSettings.done")
                }
            }
            .toolbarBackground(VibeTheme.canvasTop, for: .navigationBar)
        }
        .followingAppearance()
    }

    private var drawTimeSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            SettingsSectionTitle("Draw time")

            SettingsCard {
                SettingsRow(symbol: "timer",
                            title: "Seconds per word",
                            subtitle: model.canChangeDrawTime
                                ? "The host chooses before the start"
                                : "\(model.drawSeconds) seconds, set by the host") {
                    Text("\(model.drawSeconds)s")
                        .font(.system(size: 15, weight: .black, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(VibeTheme.primaryText)
                        .accessibilityIdentifier("doodle.drawTimeValue")
                }

                if model.canChangeDrawTime {
                    HStack(spacing: 8) {
                        ForEach(DoodleRules.allowedDrawSeconds, id: \.self) { seconds in
                            let selected = model.drawSeconds == seconds
                            Button {
                                Task { await model.setDrawSeconds(seconds) }
                            } label: {
                                Text("\(seconds)s")
                                    .font(.system(size: 16, weight: .black, design: .rounded))
                                    .monospacedDigit()
                                    .foregroundStyle(selected ? .white : VibeTheme.primaryText)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 44)
                                    .background {
                                        RoundedRectangle(cornerRadius: 13, style: .continuous)
                                            .fill(selected
                                                  ? AnyShapeStyle(VibeTheme.vibeDoodle)
                                                  : AnyShapeStyle(VibeTheme.surfaceStrong))
                                    }
                            }
                            .buttonStyle(.plain)
                            .disabled(model.isSettingDrawTime)
                            .accessibilityIdentifier("doodle.drawSeconds.\(seconds)")
                            .accessibilityAddTraits(selected ? .isSelected : [])
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 14)
                }

                Text("The canvas is live for this long, then locks for a one-second STOP pause. The countdown dings stay at 3, 2 and 1 seconds left.")
                    .font(.system(size: 12.5, weight: .medium, design: .rounded))
                    .foregroundStyle(VibeTheme.tertiaryText)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 14)
            }
        }
    }
}
