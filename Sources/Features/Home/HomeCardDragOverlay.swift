import SwiftUI
import UIKit

/// The touch surface over a hub card.
///
/// It is a plain tap plus a long press, not a system drag. The system's drag
/// lift draws a white rectangle behind the card, and no SwiftUI drag preview
/// reliably removes it. A long press that tracks its own movement keeps the
/// card's rounded shape intact and lets the list underneath do the reordering.
struct HomeCardDragOverlay: UIViewRepresentable {
    let onTap: () -> Void
    let onLongPressBegan: (CGPoint) -> Void
    let onLongPressChanged: (CGPoint) -> Void
    let onLongPressEnded: () -> Void

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        let parent: HomeCardDragOverlay
        private var didLongPress = false

        init(_ parent: HomeCardDragOverlay) {
            self.parent = parent
        }

        @objc func handleLongPress(_ gesture: UILongPressGestureRecognizer) {
            let point = gesture.location(in: nil)
            switch gesture.state {
            case .began:
                didLongPress = true
                parent.onLongPressBegan(point)
            case .changed:
                guard didLongPress else { return }
                parent.onLongPressChanged(point)
            case .ended, .cancelled, .failed:
                guard didLongPress else { return }
                didLongPress = false
                parent.onLongPressEnded()
            default:
                break
            }
        }

        @objc func handleTap(_ gesture: UITapGestureRecognizer) {
            guard !didLongPress else { return }
            parent.onTap()
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
            true
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.backgroundColor = .clear
        view.isOpaque = false

        let longPress = UILongPressGestureRecognizer(
            target: context.coordinator,
            action: #selector(Coordinator.handleLongPress(_:)))
        longPress.minimumPressDuration = 0.45
        longPress.allowableMovement = 10
        // The scroll view must still see the touch so an ordinary swipe can
        // scroll the hub.
        longPress.cancelsTouchesInView = false
        longPress.delegate = context.coordinator
        view.addGestureRecognizer(longPress)

        let tap = UITapGestureRecognizer(
            target: context.coordinator,
            action: #selector(Coordinator.handleTap(_:)))
        tap.cancelsTouchesInView = false
        tap.delegate = context.coordinator
        view.addGestureRecognizer(tap)

        return view
    }

    func updateUIView(_ view: UIView, context: Context) {}
}
