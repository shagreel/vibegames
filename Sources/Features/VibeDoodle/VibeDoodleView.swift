import SwiftUI
import UIKit

/// Vibe Doodle: fifteen words drawn against a short clock, then dealt out
/// to the room to remember.
struct VibeDoodleView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @StateObject private var model = VibeDoodleModel()

    @State private var joinCode = ""
    @State private var activeSheet: DoodleSheet?
    @State private var pendingAction: (() -> Void)?

    /// One sheet host, so the name prompt, Game Settings and the gallery
    /// cannot try to present at the same time.
    private enum DoodleSheet: String, Identifiable {
        case name
        case settings
        case gallery

        var id: String { rawValue }
    }

    var body: some View {
        Group {
            switch model.session {
            case .lobby:
                lobby
            case .shared:
                room
            }
        }
        .vibeCanvas()
        .toolbar(.hidden, for: .navigationBar)
        .sheet(item: $activeSheet) { sheet in
            switch sheet {
            case .name:
                NamePromptView(accent: VibeTheme.vibeDoodle,
                               symbol: "pencil.tip.crop.circle",
                               message: "So the room knows whose drawing they are guessing.",
                               identifierPrefix: "doodle") { chosen in
                    activeSheet = nil
                    if let chosen { model.submitName(chosen) }
                    let action = pendingAction
                    pendingAction = nil
                    action?()
                }
            case .settings:
                VibeDoodleSettingsView(model: model)
                    .presentationDetents([.medium, .large])
                    .presentationDragIndicator(.visible)
            case .gallery:
                DoodleGalleryView(model: model)
            }
        }
        .task {
            AppAnalytics.screen(.doodle)
            Haptics.shared.prepare()
        }
        .onDisappear {
            model.endSession()
            SoundEngine.shared.deactivate()
        }
    }

    // MARK: - Lobby

    private var lobby: some View {
        ScrollView {
            VStack(spacing: 18) {
                header(title: "VIBE DOODLE",
                       subtitle: "Fifteen words. Draw fast, then guess the room's pictures.")

                if let warning = model.backendUnavailableMessage {
                    banner(warning, symbol: "wifi.slash", tint: VibeTheme.warn)
                }

                if let error = model.errorMessage {
                    banner(error, symbol: "exclamationmark.triangle.fill", tint: VibeTheme.warn)
                }

                actionCard(title: "Start a game",
                           subtitle: "Everybody draws the same words, then guesses each other's pictures.",
                           symbol: "person.2.fill",
                           identifier: "doodle.createGame",
                           isEnabled: model.backendUnavailableMessage == nil) {
                    requireName { Task { await model.createSharedGame() } }
                }

                joinCard
                instructionsCard
            }
            .padding(20)
        }
    }

    private var joinCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("JOIN WITH A CODE")
                .font(.system(size: 12, weight: .black, design: .rounded))
                .kerning(1.5)
                .foregroundStyle(VibeTheme.tertiaryText)

            HStack(spacing: 10) {
                TextField("cars feed", text: $joinCode)
                    .textFieldStyle(.plain)
                    .font(.system(size: 18, weight: .bold, design: .monospaced))
                    .foregroundStyle(VibeTheme.primaryText)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .padding(.horizontal, 16)
                    .frame(height: 52)
                    .background {
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(VibeTheme.surfaceStrong)
                    }
                    .submitLabel(.go)
                    .onSubmit { join() }
                    .accessibilityIdentifier("doodle.joinField")

                Button("Join") { join() }
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 22)
                    .frame(height: 52)
                    .background {
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(VibeTheme.vibeDoodle)
                    }
                    .disabled(joinCode.trimmingCharacters(in: .whitespaces).isEmpty
                              || model.backendUnavailableMessage != nil)
                    .accessibilityIdentifier("doodle.joinButton")
            }
        }
        .padding(16)
        .background {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(VibeTheme.surface)
                .overlay {
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .stroke(VibeTheme.hairline, lineWidth: 1)
                }
        }
    }

    private var instructionsCard: some View {
        InstructionsCard(accent: VibeTheme.vibeDoodle,
                         identifier: "doodle.instructions.open") {
            GameInstructionsPage(instructions: .doodle)
        }
    }

    private func join() {
        let code = joinCode
        requireName { Task { await model.joinSharedGame(code: code) } }
    }

    // MARK: - Room

    @ViewBuilder
    private var room: some View {
        switch model.phase {
        case .lobby:
            roomLobby
        case .drawing:
            if model.isMyDrawingDone || model.isFinishingDrawing || model.drawingPhaseComplete {
                drawingWaiting
            } else {
                drawingScreen
            }
        case .guessing:
            if model.resultsReady {
                resultsView
            } else if model.guessResult != nil || model.currentGuess != nil {
                guessingScreen
            } else if !model.isGuessingPlayer || model.hasFinishedGuessing {
                guessingWaiting
            } else {
                guessingScreen
            }
        }
    }

    private var roomLobby: some View {
        VStack(spacing: 0) {
            header(title: "VIBE DOODLE",
                   subtitle: "A room for \(model.playerCount) \(model.playerCount == 1 ? "player" : "players")")

            ScrollView {
                VStack(spacing: 20) {
                    if let error = model.errorMessage {
                        banner(error, symbol: "exclamationmark.triangle.fill", tint: VibeTheme.warn)
                    }

                    GameCodeBadge(code: model.sharedGameID ?? "",
                                  identifier: "doodle.code",
                                  hint: "Everyone opens Vibe Doodle and joins with this code.")

                    playersCard

                    if model.isHost {
                        Button {
                            Task { await model.startDrawing() }
                        } label: {
                            Label("Start drawing", systemImage: "play.fill")
                                .font(.system(size: 17, weight: .bold, design: .rounded))
                                .foregroundStyle(.black)
                                .frame(maxWidth: .infinity)
                                .frame(height: 56)
                                .background {
                                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                                        .fill(VibeTheme.vibeDoodle)
                                }
                        }
                        .buttonStyle(.plain)
                        .disabled(!model.canStartDrawing)
                        .opacity(model.canStartDrawing ? 1 : 0.45)
                        .accessibilityIdentifier("doodle.startDrawing")

                        if model.playerCount == 1 {
                            Text("You can start alone: draw all fifteen, then guess your own pictures. Share the code to add more players.")
                                .font(.system(size: 13, weight: .medium, design: .rounded))
                                .foregroundStyle(VibeTheme.tertiaryText)
                                .multilineTextAlignment(.center)
                        }
                    } else {
                        Text("Waiting for the host to start…")
                            .font(.system(size: 15, weight: .semibold, design: .rounded))
                            .foregroundStyle(VibeTheme.secondaryText)
                            .accessibilityIdentifier("doodle.waitingForHost")
                    }
                }
                .padding(20)
            }
        }
    }

    private var playersCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("IN THE ROOM")
                .font(.system(size: 12, weight: .black, design: .rounded))
                .kerning(1.5)
                .foregroundStyle(VibeTheme.tertiaryText)

            ForEach(model.players) { player in
                HStack(spacing: 10) {
                    Circle()
                        .fill(player.id == model.snapshot.host
                              ? AnyShapeStyle(VibeTheme.vibeDoodle)
                              : AnyShapeStyle(VibeTheme.surfaceStrong))
                        .frame(width: 30, height: 30)
                        .overlay {
                            Image(systemName: player.id == model.snapshot.host
                                  ? "crown.fill" : "person.fill")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(player.id == model.snapshot.host
                                                 ? .white : VibeTheme.secondaryText)
                        }

                    Text(player.name)
                        .font(.system(size: 16, weight: .semibold, design: .rounded))
                        .foregroundStyle(VibeTheme.primaryText)

                    if player.id == model.myShortID {
                        Text("you")
                            .font(.system(size: 11, weight: .bold, design: .rounded))
                            .foregroundStyle(VibeTheme.tertiaryText)
                    }

                    Spacer(minLength: 0)

                    if player.id == model.snapshot.host {
                        Text("host")
                            .font(.system(size: 11, weight: .bold, design: .rounded))
                            .foregroundStyle(VibeTheme.tertiaryText)
                    }
                }
                .accessibilityElement(children: .combine)
            }

            if model.players.isEmpty {
                Text("The room is empty. The host should still be here.")
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundStyle(VibeTheme.tertiaryText)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(VibeTheme.surface)
                .overlay {
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .stroke(VibeTheme.hairline, lineWidth: 1)
                }
        }
        .accessibilityIdentifier("doodle.players")
    }

    // MARK: - Drawing

    private var drawingScreen: some View {
        VStack(spacing: 0) {
            header(title: "VIBE DOODLE",
                   subtitle: "Word \(model.wordNumber) of \(DoodleRules.wordCount) · \(model.formattedRemaining)s")

            // Deliberately not in a ScrollView: a vertical drag on the canvas
            // must draw a line, not scroll the page under it.
            VStack(spacing: 16) {
                if let error = model.errorMessage {
                    banner(error, symbol: "exclamationmark.triangle.fill", tint: VibeTheme.warn)
                }

                ZStack {
                    Text(model.currentWord?.uppercased() ?? "GET READY")
                        .font(.system(size: 30, weight: .black, design: .rounded))
                        .foregroundStyle(VibeTheme.primaryText)
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                        .minimumScaleFactor(0.6)
                        .frame(maxWidth: .infinity)
                        .accessibilityIdentifier("doodle.word")

                    HStack {
                        Spacer(minLength: 0)
                        Text(model.isDrawingWindow ? "DRAW" : "STOP")
                            .font(.system(size: 12, weight: .black, design: .rounded))
                            .kerning(1.2)
                            .foregroundStyle(.white)
                            .padding(.horizontal, 12)
                            .frame(height: 28)
                            .background {
                                Capsule().fill(model.isDrawingWindow
                                               ? Color(red: 0.18, green: 0.66, blue: 0.36)
                                               : VibeTheme.danger)
                            }
                            .accessibilityIdentifier("doodle.cue")
                    }
                }
                .frame(maxWidth: 620)
                .padding(.horizontal, 44)

                canvasCard
                progressDots
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 20)
        }
    }

    private var canvasCard: some View {
        ZStack {
            DoodleCanvasView(controller: model.canvas)
                .background(Color.white)
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))

            if !model.isDrawingWindow {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(Color.black.opacity(0.97))
                    // No `allowsHitTesting(false)`: once STOP is up, no new
                    // touches reach the canvas. A stroke already under the
                    // finger still belongs to PencilKit until it lifts.
                    .overlay {
                        VStack(spacing: 8) {
                            Text(model.isWaitingForStroke ? "KEEPING IT" : "STOP")
                                .font(.system(size: 40, weight: .black, design: .rounded))
                                .kerning(2)
                                .foregroundStyle(.white)
                                .multilineTextAlignment(.center)

                            Text(model.isWaitingForStroke
                                 ? "Lift your finger — the last stroke is being saved."
                                 : (model.breakRemaining > 0
                                    ? "Next word in \(model.breakRemaining)"
                                    : "Next word coming up"))
                                .font(.system(size: 15, weight: .bold, design: .rounded))
                                .foregroundStyle(.white.opacity(0.82))
                                .multilineTextAlignment(.center)
                        }
                        .padding(.horizontal, 24)
                    }
                    .accessibilityIdentifier("doodle.stopCue")
            }

            // The border belongs inside the square, not on the outer frame.
            // In landscape the height limits the square while the outer frame
            // stays 620 points wide; an overlay on that frame left a gap down
            // each side of the canvas.
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(VibeTheme.vibeDoodle, lineWidth: 3)
                // Decoration must never steal a touch from the canvas.
                .allowsHitTesting(false)
        }
        .aspectRatio(1, contentMode: .fit)
        .frame(maxWidth: 620)
        .padding(.vertical, 2)
    }

    private var progressDots: some View {
        VStack(spacing: 6) {
            HStack(spacing: 5) {
                ForEach(0..<DoodleRules.wordCount, id: \.self) { index in
                    Circle()
                        .fill(index < model.savedCount
                              ? AnyShapeStyle(VibeTheme.vibeDoodle)
                              : AnyShapeStyle(VibeTheme.hairline))
                        .frame(width: 7, height: 7)
                }
            }

            Text("\(model.savedCount) of \(DoodleRules.wordCount) drawings saved")
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .foregroundStyle(VibeTheme.tertiaryText)
                .accessibilityIdentifier("doodle.savedCount")
        }
        .frame(maxWidth: 620)
    }

    private var drawingWaiting: some View {
        VStack(spacing: 0) {
            header(title: "VIBE DOODLE",
                   subtitle: "Your drawings are in. Waiting for the room.")

            ScrollView {
                VStack(spacing: 20) {
                    if let error = model.errorMessage {
                        banner(error, symbol: "exclamationmark.triangle.fill", tint: VibeTheme.warn)
                    }

                    VStack(spacing: 10) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 46, weight: .bold))
                            .foregroundStyle(VibeTheme.vibeDoodle)

                        Text(model.isMyDrawingDone
                             ? "That's your fifteen."
                             : "Saving your drawings…")
                            .font(.system(size: 22, weight: .black, design: .rounded))
                            .foregroundStyle(VibeTheme.primaryText)

                        Text(model.isMyDrawingDone
                             ? "Keep this screen open. The host starts the guessing when every drawing is in."
                             : "\(model.savedCount) of \(DoodleRules.wordCount) saved. Keep the app open while they finish.")
                            .font(.system(size: 14, weight: .medium, design: .rounded))
                            .foregroundStyle(VibeTheme.secondaryText)
                            .multilineTextAlignment(.center)
                    }
                    .padding(20)
                    .frame(maxWidth: .infinity)
                    .background {
                        RoundedRectangle(cornerRadius: 24, style: .continuous)
                            .fill(VibeTheme.surface)
                    }

                    if !model.waitingForDrawingNames.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("STILL DRAWING")
                                .font(.system(size: 12, weight: .black, design: .rounded))
                                .kerning(1.4)
                                .foregroundStyle(VibeTheme.tertiaryText)
                            Text(model.waitingForDrawingNames.joined(separator: ", "))
                                .font(.system(size: 15, weight: .semibold, design: .rounded))
                                .foregroundStyle(VibeTheme.primaryText)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(16)
                        .background {
                            RoundedRectangle(cornerRadius: 20, style: .continuous)
                                .fill(VibeTheme.surface)
                        }
                    }

                    if model.isHost {
                        Button {
                            Task { await model.startGuessing() }
                        } label: {
                            Label("Start guessing", systemImage: "eye.fill")
                                .font(.system(size: 17, weight: .bold, design: .rounded))
                                .foregroundStyle(.white)
                                .frame(maxWidth: .infinity)
                                .frame(height: 56)
                                .background {
                                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                                        .fill(VibeTheme.vibeDoodle)
                                }
                        }
                        .buttonStyle(.plain)
                        .disabled(!model.canStartGuessing)
                        .opacity(model.canStartGuessing ? 1 : 0.45)
                        .accessibilityIdentifier("doodle.startGuessing")
                    } else {
                        Text("Waiting for the host to start guessing…")
                            .font(.system(size: 15, weight: .semibold, design: .rounded))
                            .foregroundStyle(VibeTheme.secondaryText)
                            .accessibilityIdentifier("doodle.waitingForGuessing")
                    }
                }
                .padding(20)
            }
        }
    }

    // MARK: - Guessing

    private var guessingScreen: some View {
        VStack(spacing: 0) {
            header(title: "VIBE DOODLE",
                   subtitle: "Picture \(displayedGuessNumber) of \(DoodleRules.wordCount) · \(model.players.count) players")

            if horizontalSizeClass == .regular {
                GeometryReader { proxy in
                    let side = min(520, max(300, proxy.size.width * 0.55 - 20))
                    HStack(alignment: .top, spacing: 20) {
                        drawingView
                            .frame(width: side, height: side)

                        ScrollView {
                            guessPanel
                                .padding(.vertical, 2)
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 8)
                    .frame(maxHeight: .infinity, alignment: .top)
                }
            } else {
                ScrollView {
                    VStack(spacing: 16) {
                        if let error = model.errorMessage {
                            banner(error, symbol: "exclamationmark.triangle.fill", tint: VibeTheme.warn)
                        }

                        drawingView

                        if let result = model.guessResult {
                            resultCard(result)
                        } else {
                            guessForm
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 24)
                }
            }
        }
    }

    @ViewBuilder
    private var guessPanel: some View {
        if let error = model.errorMessage {
            banner(error, symbol: "exclamationmark.triangle.fill", tint: VibeTheme.warn)
        }

        if let result = model.guessResult {
            resultCard(result)
        } else {
            guessForm
        }
    }

    private var displayedGuessNumber: Int {
        if model.guessResult != nil {
            return max(1, model.guessProgress)
        }
        return min(DoodleRules.wordCount, model.guessProgress + 1)
    }

    @ViewBuilder
    private var drawingView: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(Color.white)

            if let image = model.currentImage {
                if model.currentDrawingIsBlank {
                    VStack(spacing: 8) {
                        Image(systemName: "pencil.slash")
                            .font(.system(size: 34, weight: .bold))
                            .foregroundStyle(VibeTheme.tertiaryText)
                        Text("No drawing was made for this word.")
                            .font(.system(size: 15, weight: .semibold, design: .rounded))
                            .foregroundStyle(VibeTheme.secondaryText)
                        Text("You can still guess, or type ? if you cannot tell.")
                            .font(.system(size: 12.5, weight: .medium, design: .rounded))
                            .foregroundStyle(VibeTheme.tertiaryText)
                    }
                    .multilineTextAlignment(.center)
                    .padding(20)
                    .accessibilityIdentifier("doodle.blankDrawing")
                } else {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                        .accessibilityLabel("A drawing to guess")
                        .accessibilityIdentifier("doodle.guessImage")
                }
            } else if model.isLoadingDrawing {
                VStack(spacing: 10) {
                    ProgressView()
                    Text("Loading drawing…")
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundStyle(VibeTheme.secondaryText)
                }
            } else {
                VStack(spacing: 10) {
                    Image(systemName: "photo")
                        .font(.system(size: 34, weight: .bold))
                        .foregroundStyle(VibeTheme.tertiaryText)
                    Text("The drawing did not load.")
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                        .foregroundStyle(VibeTheme.secondaryText)
                    Button("Try again") { model.retryDrawing() }
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundStyle(VibeTheme.primaryText)
                        .padding(.horizontal, 16)
                        .frame(height: 38)
                        .background { Capsule().fill(VibeTheme.surfaceStrong) }

                    // The picture may be gone for good — an artist whose phone
                    // never managed to send it. A guesser still has a round to
                    // finish, so missing a picture must not be a dead end.
                    Button("Skip this picture") { model.skipDrawing() }
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                        .foregroundStyle(VibeTheme.secondaryText)
                        .accessibilityIdentifier("doodle.skipDrawing")
                }
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .frame(maxWidth: 620)
        .clipped()
        .overlay {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(VibeTheme.hairline, lineWidth: 1)
        }
    }

    private var guessForm: some View {
        VStack(spacing: 10) {
            Text("What word was being drawn?")
                .font(.system(size: 16, weight: .bold, design: .rounded))
                .foregroundStyle(VibeTheme.primaryText)
                .frame(maxWidth: .infinity, alignment: .leading)

            HStack(spacing: 10) {
                TextField("Type the word", text: $model.guessText)
                    .textFieldStyle(.plain)
                    .font(.system(size: 18, weight: .bold, design: .rounded))
                    .foregroundStyle(VibeTheme.primaryText)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .padding(.horizontal, 16)
                    .frame(height: 52)
                    .background {
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(VibeTheme.surfaceStrong)
                    }
                    .submitLabel(.done)
                    .onSubmit { model.submitGuess() }
                    .disabled(model.isSubmittingGuess || model.isLoadingDrawing)
                    .accessibilityIdentifier("doodle.guessField")

                Button {
                    model.submitGuess()
                } label: {
                    Text(model.isSubmittingGuess ? "…" : "Guess")
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 18)
                        .frame(height: 52)
                        .background {
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .fill(VibeTheme.vibeDoodle)
                        }
                }
                .buttonStyle(.plain)
                .disabled(model.guessText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                          || model.isSubmittingGuess
                          || model.isLoadingDrawing)
                .accessibilityIdentifier("doodle.guessSubmit")
            }
        }
        .padding(16)
        .background {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(VibeTheme.surface)
        }
    }

    private func resultCard(_ result: DoodleGuessResult) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: result.correct ? "checkmark.circle.fill" : "xmark.circle.fill")
                    .font(.system(size: 20, weight: .bold))
                Text(result.correct ? "Correct!" : "Not quite.")
                    .font(.system(size: 20, weight: .black, design: .rounded))
            }
            .foregroundStyle(result.correct
                             ? Color(red: 0.18, green: 0.66, blue: 0.36)
                             : VibeTheme.secondaryText)

            Text("The word was **\(result.word)**.")
                .font(.system(size: 16, weight: .medium, design: .rounded))
                .foregroundStyle(VibeTheme.primaryText)
                .fixedSize(horizontal: false, vertical: true)

            Text("Drawn by \(result.artistName). "
                 + (result.correct
                    ? (result.artistIsMe
                       ? "You get a point."
                       : "You get a point; \(result.artistName) gets two for the drawing.")
                    : (result.artistIsMe
                       ? "No point this time."
                       : "No point this time — but the picture was theirs.")))
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .foregroundStyle(VibeTheme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)

            Button {
                model.nextGuess()
            } label: {
                Label(model.guessProgress >= DoodleRules.wordCount
                      ? "See the ranking" : "Next picture",
                      systemImage: "arrow.right")
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 50)
                    .background {
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(VibeTheme.vibeDoodle)
                    }
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("doodle.guessNext")
        }
        .padding(16)
        .background {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(VibeTheme.surface)
                .overlay {
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .stroke(VibeTheme.hairline, lineWidth: 1)
                }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("doodle.guessResult")
    }

    private var guessingWaiting: some View {
        VStack(spacing: 0) {
            header(title: "VIBE DOODLE",
                   subtitle: "All your guesses are in.")

            ScrollView {
                VStack(spacing: 16) {
                    Image(systemName: "hourglass")
                        .font(.system(size: 44, weight: .bold))
                        .foregroundStyle(VibeTheme.vibeDoodle)
                        .padding(.top, 30)

                    Text(model.isGuessingPlayer
                         ? "Waiting for everyone else to finish guessing…"
                         : "You're watching this one — you didn't finish the drawing round.")
                        .font(.system(size: 17, weight: .semibold, design: .rounded))
                        .foregroundStyle(VibeTheme.primaryText)
                        .multilineTextAlignment(.center)

                    if !model.resultsReady {
                        Text("The ranking appears as soon as the last guess is in.")
                            .font(.system(size: 14, weight: .medium, design: .rounded))
                            .foregroundStyle(VibeTheme.secondaryText)
                            .multilineTextAlignment(.center)
                    }
                }
                .padding(20)
            }
        }
    }

    // MARK: - Results

    private var resultsView: some View {
        VStack(spacing: 0) {
            header(title: "VIBE DOODLE", subtitle: "The room has spoken.")

            ScrollView {
                VStack(spacing: 16) {
                    if let error = model.errorMessage {
                        banner(error, symbol: "exclamationmark.triangle.fill", tint: VibeTheme.warn)
                    }

                    resultHeading
                    resultsCard

                    Button {
                        activeSheet = .gallery
                    } label: {
                        Label("Look at the drawings",
                              systemImage: "photo.on.rectangle.angled")
                            .font(.system(size: 16, weight: .bold, design: .rounded))
                            .foregroundStyle(VibeTheme.primaryText)
                            .frame(maxWidth: .infinity)
                            .frame(height: 50)
                            .background {
                                RoundedRectangle(cornerRadius: 16, style: .continuous)
                                    .fill(VibeTheme.surfaceStrong)
                            }
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("doodle.gallery.open")

                    if model.isHost {
                        Button {
                            Task { await model.playAgain() }
                        } label: {
                            Label(model.isRestarting ? "Starting…" : "Play again",
                                  systemImage: "arrow.clockwise")
                                .font(.system(size: 17, weight: .bold, design: .rounded))
                                .foregroundStyle(.white)
                                .frame(maxWidth: .infinity)
                                .frame(height: 54)
                                .background {
                                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                                        .fill(VibeTheme.vibeDoodle)
                                }
                        }
                        .buttonStyle(.plain)
                        .disabled(model.isRestarting)
                        .accessibilityIdentifier("doodle.playAgain")
                    } else {
                        Text("Waiting for the host to start another round with the same group…")
                            .font(.system(size: 14, weight: .semibold, design: .rounded))
                            .foregroundStyle(VibeTheme.secondaryText)
                            .multilineTextAlignment(.center)
                            .accessibilityIdentifier("doodle.waitingForRematch")
                    }

                    Button {
                        model.leaveGame()
                        dismiss()
                    } label: {
                        Text("Back to games")
                            .font(.system(size: 17, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .frame(height: 54)
                            .background {
                                RoundedRectangle(cornerRadius: 18, style: .continuous)
                                    .fill(VibeTheme.vibeDoodle)
                            }
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("doodle.backToGames")
                }
                .padding(20)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("doodle.result")
    }

    private var resultHeading: some View {
        VStack(spacing: 6) {
            Image(systemName: "trophy.fill")
                .font(.system(size: 38, weight: .bold))
                .foregroundStyle(VibeTheme.vibeDoodle)

            Text(resultTitle)
                .font(.system(size: 26, weight: .black, design: .rounded))
                .foregroundStyle(VibeTheme.primaryText)
                .multilineTextAlignment(.center)

            Text("\(model.players.count) players · \(DoodleRules.wordCount) words · \(model.drawSeconds) seconds each")
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .foregroundStyle(VibeTheme.tertiaryText)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
    }

    private var resultTitle: String {
        guard let best = model.results.first else { return "The ranking" }
        let leaders = model.results.filter { $0.rank == best.rank }
        if leaders.count > 1 {
            return "It's a tie at the top."
        }
        return "\(best.name) takes it."
    }

    private var resultsCard: some View {
        VStack(spacing: 8) {
            ForEach(model.results) { row in
                HStack(spacing: 12) {
                    Text("\(row.rank)")
                        .font(.system(size: 15, weight: .black, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(VibeTheme.tertiaryText)
                        .frame(width: 22)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(row.name)
                            .font(.system(size: 16, weight: .bold, design: .rounded))
                            .foregroundStyle(VibeTheme.primaryText)
                        Text("\(row.guesses) guessed · \(row.artistPoints) from their drawings")
                            .font(.system(size: 11.5, weight: .medium, design: .rounded))
                            .foregroundStyle(VibeTheme.tertiaryText)
                    }

                    Spacer(minLength: 0)

                    Text("\(row.total)")
                        .font(.system(size: 20, weight: .black, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(row.isMe ? VibeTheme.vibeDoodleBorder : VibeTheme.primaryText)
                }
                .padding(.vertical, 8)
                .padding(.horizontal, 12)
                .background {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(row.isMe ? VibeTheme.surfaceStrong : VibeTheme.surface)
                }
            }
        }
        .padding(10)
        .background {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(VibeTheme.surface)
                .overlay {
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .stroke(VibeTheme.hairline, lineWidth: 1)
                }
        }
    }

    // MARK: - Shared pieces

    private func header(title: String, subtitle: String) -> some View {
        GameHeaderBar(title: title,
                      subtitle: subtitleWithRoomCode(subtitle),
                      backIdentifier: "doodle.back",
                      backLabel: model.session == .lobby ? "Back to games" : "Leave game",
                      onBack: {
                          if model.session == .lobby {
                              dismiss()
                          } else {
                              model.leaveGame()
                          }
                      }) {
            SupportButton(game: .doodle)
            GameSettingsButton(prefix: "doodle") { activeSheet = .settings }

            // The same share button every other game has, in the same corner,
            // in the same place in the order: after the heart and the settings
            // sliders. Doodle used to keep a capsule of its own down beside the
            // code, which is the one control the header is meant to own.
            ShareGameButton(game: .doodle, prefix: "doodle", code: model.sharedGameID)
        }
    }

    /// The room code belongs in the header, as it does in every other game.
    /// The two-word code is easiest to read out from there, and it stays on
    /// screen through drawing and guessing instead of disappearing with the
    /// lobby's code badge.
    private func subtitleWithRoomCode(_ detail: String) -> String {
        guard model.isShared, let id = model.sharedGameID else { return detail }
        return "\(detail) · code \(GameCode.display(id))"
    }

    private func requireName(_ action: @escaping () -> Void) {
        guard model.hasName else {
            pendingAction = action
            activeSheet = .name
            return
        }
        action()
    }

    private func actionCard(title: String,
                            subtitle: String,
                            symbol: String,
                            identifier: String,
                            isEnabled: Bool = true,
                            action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 16) {
                Image(systemName: symbol)
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 52, height: 52)
                    .background {
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(VibeTheme.vibeDoodle)
                    }

                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.system(size: 18, weight: .bold, design: .rounded))
                        .foregroundStyle(VibeTheme.primaryText)
                    Text(subtitle)
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundStyle(VibeTheme.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 0)

                Image(systemName: "chevron.right")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(VibeTheme.tertiaryText)
            }
            .opacity(isEnabled ? 1 : 0.45)
            .padding(16)
            .background {
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(VibeTheme.surface)
                    .overlay {
                        RoundedRectangle(cornerRadius: 24, style: .continuous)
                            .stroke(VibeTheme.hairline, lineWidth: 1)
                    }
            }
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .accessibilityIdentifier(identifier)
    }

    private func banner(_ text: String, symbol: String, tint: Color) -> some View {
        HStack(spacing: 8) {
            Image(systemName: symbol)
            Text(text)
                .font(.system(size: 15, weight: .semibold, design: .rounded))
                .lineLimit(3)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 16)
        .padding(.vertical, 9)
        .background { Capsule().fill(tint.opacity(0.85)) }
        .padding(.horizontal, 4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
        .accessibilityIdentifier("doodle.status")
    }
}
