import CoreGraphics
import DockLockCore
import Foundation

/// Moves the Dock to another display the same way a person does: by pushing the
/// cursor against the Dock edge of that display. There is no public API for this.
enum DockMover {
    private static let queue = DispatchQueue(label: "MacTweaks.DockMover")

    /// `frame` is the target display in global Quartz coordinates.
    /// Requires the Accessibility permission (synthetic events are dropped without it).
    static func moveDock(to frame: CGRect, edge: DockEdge) {
        queue.async {
            guard let original = CGEvent(source: nil)?.location else { return }
            let source = CGEventSource(stateID: .hidSystemState)

            // Approach the edge over the first few steps, then keep pushing against it.
            for step in 0..<45 {
                let inset = CGFloat(max(1, 12 - step))
                let point: CGPoint
                let deltaField: CGEventField
                let delta: Int64
                switch edge {
                case .bottom:
                    point = CGPoint(x: frame.midX, y: frame.maxY - inset)
                    (deltaField, delta) = (.mouseEventDeltaY, 8)
                case .left:
                    point = CGPoint(x: frame.minX + inset - 1, y: frame.midY)
                    (deltaField, delta) = (.mouseEventDeltaX, -8)
                case .right:
                    point = CGPoint(x: frame.maxX - inset, y: frame.midY)
                    (deltaField, delta) = (.mouseEventDeltaX, 8)
                }
                if step == 0 { CGWarpMouseCursorPosition(point) }
                post(.mouseMoved, at: point, source: source) { $0.setIntegerValueField(deltaField, value: delta) }
                usleep(15_000)
            }

            usleep(150_000)
            CGWarpMouseCursorPosition(original)
            post(.mouseMoved, at: original, source: source)
        }
    }

    private static func post(
        _ type: CGEventType,
        at point: CGPoint,
        source: CGEventSource?,
        configure: (CGEvent) -> Void = { _ in }
    ) {
        guard let event = CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: point, mouseButton: .left)
        else { return }
        configure(event)
        event.post(tap: .cghidEventTap)
    }
}
