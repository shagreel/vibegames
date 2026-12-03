import PencilKit
import SwiftUI
import UIKit

/// The one canvas in a drawing round.
///
/// The model owns this rather than the view because the drawing clock, not
/// the view, decides when a word is over: at the boundary it reads the drawing
/// straight out of the canvas and starts the next word.
@MainActor
final class DoodleCanvasController: ObservableObject {
    weak var canvas: PKCanvasView?

    /// The last drawing PencilKit told us about.
    ///
    /// The canvas view can be detached and rebuilt by SwiftUI at a state
    /// boundary. Reading only `canvas.drawing` at the end of a word would then
    /// read a fresh, empty canvas and upload a blank picture even though the
    /// player had drawn. This copy follows every change and is also restored
    /// into a replacement canvas when one is attached.
    private var latestDrawing = PKDrawing()

    /// True between the PencilKit tool beginning and ending. A stroke that is
    /// still under the finger is not in `drawing` yet, so the clock must not
    /// freeze and read the canvas until the stroke has ended.
    private(set) var isUsingTool = false

    @Published var isEnabled = false {
        didSet { canvas?.isUserInteractionEnabled = isEnabled }
    }

    var size: CGSize {
        guard let size = canvas?.bounds.size, size.width > 0, size.height > 0 else {
            return CGSize(width: 300, height: 300)
        }
        return size
    }

    func attach(_ canvas: PKCanvasView) {
        self.canvas = canvas
        canvas.drawing = latestDrawing
        canvas.isUserInteractionEnabled = isEnabled
        // A tool that was in use on the previous view cannot still be under
        // the finger on this one.
        isUsingTool = false
    }

    func drawingDidChange(_ drawing: PKDrawing) {
        latestDrawing = drawing
    }

    func toolDidBegin() {
        isUsingTool = true
    }

    func toolDidEnd(_ drawing: PKDrawing) {
        isUsingTool = false
        latestDrawing = drawing
    }

    func clear() {
        latestDrawing = PKDrawing()
        isUsingTool = false
        canvas?.drawing = latestDrawing
    }

    func capture() -> DoodleDrawing {
        let current = canvas?.drawing ?? PKDrawing()
        // Prefer whichever copy has more strokes: the live canvas normally has
        // the latest committed stroke, while the controller copy is the one
        // that survives a view rebuild.
        let drawing = current.strokes.count >= latestDrawing.strokes.count
            ? current
            : latestDrawing
        return DoodleDrawing(data: drawing.dataRepresentation(),
                             width: Double(size.width),
                             height: Double(size.height))
    }
}

/// The PencilKit canvas, with finger drawing allowed as well as a Pencil.
struct DoodleCanvasView: UIViewRepresentable {
    @ObservedObject var controller: DoodleCanvasController

    final class Coordinator: NSObject, PKCanvasViewDelegate {
        let controller: DoodleCanvasController

        init(controller: DoodleCanvasController) {
            self.controller = controller
        }

        func canvasViewDrawingDidChange(_ canvasView: PKCanvasView) {
            controller.drawingDidChange(canvasView.drawing)
        }

        func canvasViewDidBeginUsingTool(_ canvasView: PKCanvasView) {
            controller.toolDidBegin()
        }

        func canvasViewDidEndUsingTool(_ canvasView: PKCanvasView) {
            controller.toolDidEnd(canvasView.drawing)
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(controller: controller)
    }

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
        canvas.delegate = context.coordinator
        controller.attach(canvas)
        return canvas
    }

    func updateUIView(_ canvas: PKCanvasView, context: Context) {
        canvas.isUserInteractionEnabled = controller.isEnabled
    }
}

/// Turns a stored drawing into the picture a guesser sees.
@MainActor
enum DoodleImage {
    /// Whether the artist left the canvas untouched. PencilKit and PNG are
    /// both valid transports; an empty canvas is a blank picture either way.
    static func isBlank(_ drawing: DoodleDrawing) -> Bool {
        switch drawing.format {
        case .png:
            return isBlankPNG(drawing.data)
        case .pencilKit:
            guard let pencil = try? PKDrawing(data: drawing.data) else { return true }
            return pencil.strokes.isEmpty
        }
    }

    static func render(_ drawing: DoodleDrawing) -> UIImage? {
        if drawing.format == .png {
            return UIImage(data: drawing.data)
        }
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

    /// A small version for the post-game gallery, where there may be a hundred
    /// pictures on screen at once and full-size renders would be wasteful.
    static func thumbnail(_ drawing: DoodleDrawing, maxDimension: CGFloat = 320) -> UIImage? {
        guard let image = render(drawing) else { return nil }
        let width = max(CGFloat(drawing.width), 1)
        let height = max(CGFloat(drawing.height), 1)
        let scale = min(1, maxDimension / max(width, height))
        let target = CGSize(width: max(1, width * scale), height: max(1, height * scale))

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: target, format: format).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(origin: .zero, size: target))
            image.draw(in: CGRect(origin: .zero, size: target))
        }
    }

    /// The same bytes, guaranteed to be a size the room will take.
    ///
    /// The database refuses a drawing whose base64 is over about 400,000
    /// characters, and a refusal is not something a retry can fix — which is
    /// how a player came to report "the iPad did not send all the images and
    /// the retry never sent it either". A dense picture at the old 2x render
    /// can reach that on its own; the fix is to shrink it here rather than
    /// hand the room something it will not accept.
    ///
    /// Renders at the canvas size first (1x, not the 2x the gallery's full-size
    /// view used), then halves the pixels until it fits.
    static func uploadPNG(from drawing: DoodleDrawing,
                          maxBase64Length: Int = 380_000) -> Data? {
        // Encoded once: PNG data is already as small as it is going to be.
        if drawing.format == .png,
           drawing.data.base64EncodedString().count <= maxBase64Length {
            return drawing.data
        }

        guard var image = pngImage(drawing) else { return nil }
        var dimension = max(image.size.width, image.size.height)

        while true {
            if let data = image.pngData(),
               data.base64EncodedString().count <= maxBase64Length {
                return data
            }
            // Small enough for a drawing to still be worth guessing.
            guard dimension > 320 else { return nil }
            let scale = 0.75
            dimension *= scale
            image = resized(image, scale: scale)
        }
    }

    /// The drawing as an image, rendered at the canvas size rather than 2x.
    private static func pngImage(_ drawing: DoodleDrawing) -> UIImage? {
        if drawing.format == .png { return UIImage(data: drawing.data) }
        guard let pencil = try? PKDrawing(data: drawing.data) else { return nil }
        let width = max(CGFloat(drawing.width), 1)
        let height = max(CGFloat(drawing.height), 1)
        let size = CGSize(width: width, height: height)

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(origin: .zero, size: size))
            pencil.image(from: CGRect(origin: .zero, size: size), scale: 1)
                .draw(in: CGRect(origin: .zero, size: size))
        }
    }

    private static func resized(_ image: UIImage, scale: CGFloat) -> UIImage {
        let size = CGSize(width: max(1, image.size.width * scale),
                          height: max(1, image.size.height * scale))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(origin: .zero, size: size))
            image.draw(in: CGRect(origin: .zero, size: size))
        }
    }

    private static func isBlankPNG(_ data: Data) -> Bool {
        guard let image = UIImage(data: data)?.cgImage else { return true }
        let side = 32
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        guard let context = CGContext(data: &pixels,
                                      width: side, height: side,
                                      bitsPerComponent: 8, bytesPerRow: side * 4,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
            return false
        }
        context.interpolationQuality = .low
        context.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
        for index in stride(from: 0, to: pixels.count, by: 4) {
            if pixels[index] < 245 || pixels[index + 1] < 245 || pixels[index + 2] < 245 {
                return false
            }
        }
        return true
    }
}
