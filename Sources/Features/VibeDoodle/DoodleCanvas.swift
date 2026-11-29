import PencilKit
import SwiftUI
import UIKit

/// The one canvas in a drawing round.
///
/// The model owns this rather than the view because the five-second clock, not
/// the view, decides when a word is over: at the boundary it reads the drawing
/// straight out of the canvas and starts the next word.
@MainActor
final class DoodleCanvasController: ObservableObject {
    weak var canvas: PKCanvasView?

    @Published var isEnabled = false {
        didSet { canvas?.isUserInteractionEnabled = isEnabled }
    }

    var size: CGSize {
        guard let size = canvas?.bounds.size, size.width > 0, size.height > 0 else {
            return CGSize(width: 300, height: 300)
        }
        return size
    }

    func clear() {
        canvas?.drawing = PKDrawing()
    }

    func capture() -> DoodleDrawing {
        let drawing = canvas?.drawing ?? PKDrawing()
        return DoodleDrawing(data: drawing.dataRepresentation(),
                             width: Double(size.width),
                             height: Double(size.height))
    }
}

/// The PencilKit canvas, with finger drawing allowed as well as a Pencil.
struct DoodleCanvasView: UIViewRepresentable {
    @ObservedObject var controller: DoodleCanvasController

    func makeUIView(context: Context) -> PKCanvasView {
        let canvas = PKCanvasView()
        canvas.drawingPolicy = .anyInput
        canvas.tool = PKInkingTool(.pen, color: .black, width: 5)
        canvas.backgroundColor = .white
        canvas.isOpaque = true
        canvas.isScrollEnabled = false
        canvas.minimumZoomScale = 1
        canvas.maximumZoomScale = 1
        canvas.isUserInteractionEnabled = controller.isEnabled
        canvas.accessibilityLabel = "Drawing canvas"
        canvas.accessibilityIdentifier = "doodle.canvas"
        controller.canvas = canvas
        return canvas
    }

    func updateUIView(_ canvas: PKCanvasView, context: Context) {
        canvas.isUserInteractionEnabled = controller.isEnabled
    }
}

/// Turns a stored PencilKit document into the picture a guesser sees.
@MainActor
enum DoodleImage {
    /// Whether the artist left the canvas untouched. An empty PencilKit
    /// document is a valid drawing — it is what the app captured when the
    /// player simply ran out of time — and the guesser should be told that the
    /// picture is blank rather than being shown an empty white square.
    static func isBlank(_ drawing: DoodleDrawing) -> Bool {
        guard let pencil = try? PKDrawing(data: drawing.data) else { return true }
        return pencil.strokes.isEmpty
    }

    static func render(_ drawing: DoodleDrawing) -> UIImage? {
        guard let pencil = try? PKDrawing(data: drawing.data) else { return nil }
        let width = max(CGFloat(drawing.width), 1)
        let height = max(CGFloat(drawing.height), 1)
        let size = CGSize(width: width, height: height)

        let format = UIGraphicsImageRendererFormat()
        format.scale = 2
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(origin: .zero, size: size))
            pencil.image(from: CGRect(origin: .zero, size: size), scale: 1)
                .draw(in: CGRect(origin: .zero, size: size))
        }
    }
}
