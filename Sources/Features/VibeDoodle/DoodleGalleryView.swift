import SwiftUI

/// Every drawing from the round, with the artist, the real word and the guess
/// it was dealt to. The last thing a room does before another round: look at the
/// pictures and laugh at the ones that made no sense.
struct DoodleGalleryView: View {
    @ObservedObject var model: VibeDoodleModel
    @Environment(\.dismiss) private var dismiss

    private let columns = [
        GridItem(.adaptive(minimum: 160, maximum: 260), spacing: 12),
    ]

    var body: some View {
        NavigationStack {
            Group {
                if model.isLoadingGallery {
                    VStack(spacing: 12) {
                        ProgressView()
                        Text("Loading the pictures…")
                            .font(.system(size: 14, weight: .medium, design: .rounded))
                            .foregroundStyle(VibeTheme.secondaryText)
                    }
                } else if let error = model.galleryError {
                    VStack(spacing: 12) {
                        Image(systemName: "photo.badge.exclamationmark")
                            .font(.system(size: 38, weight: .bold))
                            .foregroundStyle(VibeTheme.tertiaryText)
                        Text("The pictures did not load.")
                            .font(.system(size: 16, weight: .semibold, design: .rounded))
                            .foregroundStyle(VibeTheme.primaryText)
                        Text(error)
                            .font(.system(size: 12.5, weight: .medium, design: .rounded))
                            .foregroundStyle(VibeTheme.tertiaryText)
                            .multilineTextAlignment(.center)
                        Button("Try again") {
                            Task { await model.loadGallery() }
                        }
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundStyle(VibeTheme.primaryText)
                        .padding(.horizontal, 16)
                        .frame(height: 40)
                        .background { Capsule().fill(VibeTheme.surfaceStrong) }
                    }
                    .padding(24)
                } else if model.galleryItems.isEmpty {
                    Text("There are no pictures in this round.")
                        .font(.system(size: 15, weight: .medium, design: .rounded))
                        .foregroundStyle(VibeTheme.secondaryText)
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 14) {
                            Text("\(model.galleryItems.count) drawings · \(DoodleRules.wordCount) words")
                                .font(.system(size: 12, weight: .black, design: .rounded))
                                .kerning(1.2)
                                .foregroundStyle(VibeTheme.tertiaryText)
                                .padding(.horizontal, 2)

                            LazyVGrid(columns: columns, spacing: 12) {
                                ForEach(model.galleryItems) { item in
                                    card(item)
                                }
                            }
                        }
                        .padding(16)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .vibeCanvas()
            .navigationTitle("The gallery")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .fontWeight(.semibold)
                        .accessibilityIdentifier("doodleGallery.done")
                }
            }
            .toolbarBackground(VibeTheme.canvasTop, for: .navigationBar)
        }
        .followingAppearance()
        .task { await model.loadGallery() }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("doodle.gallery")
    }

    private func card(_ item: DoodleGalleryItem) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            ZStack {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Color.white)

                if let image = item.image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .accessibilityLabel("\(item.artistName)'s drawing of \(item.word)")
                } else {
                    VStack(spacing: 6) {
                        Image(systemName: "pencil.slash")
                            .font(.system(size: 24, weight: .bold))
                        Text("No drawing")
                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                    }
                    .foregroundStyle(VibeTheme.tertiaryText)
                }
            }
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(VibeTheme.hairline, lineWidth: 1)
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(item.word.uppercased())
                    .font(.system(size: 16, weight: .black, design: .rounded))
                    .foregroundStyle(VibeTheme.primaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)

                Text("Drawn by \(item.artistName)")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(VibeTheme.secondaryText)
                    .lineLimit(1)

                HStack(spacing: 4) {
                    Image(systemName: item.correct
                          ? "checkmark.circle.fill" : "xmark.circle.fill")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(item.correct
                                         ? Color(red: 0.18, green: 0.66, blue: 0.36)
                                         : VibeTheme.tertiaryText)

                    Text(item.guess.isEmpty
                         ? "Not guessed by \(item.guesserName)"
                         : "Guessed by \(item.guesserName): “\(item.guess)”")
                        .font(.system(size: 11.5, weight: .medium, design: .rounded))
                        .foregroundStyle(VibeTheme.tertiaryText)
                        .lineLimit(2)
                }
            }
        }
        .padding(8)
        .background {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(VibeTheme.surface)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("doodle.gallery.item")
    }
}
