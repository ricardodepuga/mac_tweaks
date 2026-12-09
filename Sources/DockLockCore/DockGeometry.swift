import CoreGraphics

/// The screen edge the Dock is configured to sit on.
public enum DockEdge: String, Sendable {
    case bottom, left, right
}

/// A display in global Quartz coordinates (origin at the top-left, y grows downwards).
public struct DockDisplay: Equatable, Sendable {
    public let id: UInt32
    public let frame: CGRect

    public init(id: UInt32, frame: CGRect) {
        self.id = id
        self.frame = frame
    }
}

public enum DockGeometry {
    /// Distance (in points) from the edge at which the cursor is held back on non-anchor displays.
    public static let defaultMargin: CGFloat = 3

    /// Returns the corrected cursor position if `point` is in the zone that would make the Dock
    /// jump to a non-anchor display; `nil` if the cursor can carry on untouched.
    public static func correctedLocation(
        for point: CGPoint,
        displays: [DockDisplay],
        anchorID: UInt32,
        edge: DockEdge,
        margin: CGFloat = defaultMargin
    ) -> CGPoint? {
        guard displays.count > 1,
              displays.contains(where: { $0.id == anchorID }),
              let display = display(nearestTo: point, in: displays),
              display.id != anchorID
        else { return nil }

        let frame = display.frame
        let others = displays.filter { $0.id != display.id }

        switch edge {
        case .bottom:
            let limit = frame.maxY - margin
            guard point.y > limit else { return nil }
            // With a display attached below, the edge is a passage and not a Dock trigger.
            let hasNeighbour = others.contains {
                abs($0.frame.minY - frame.maxY) < 1 && $0.frame.minX <= point.x && point.x < $0.frame.maxX
            }
            return hasNeighbour ? nil : CGPoint(x: point.x, y: limit)

        case .left:
            let limit = frame.minX + margin
            guard point.x < limit else { return nil }
            let hasNeighbour = others.contains {
                abs($0.frame.maxX - frame.minX) < 1 && $0.frame.minY <= point.y && point.y < $0.frame.maxY
            }
            return hasNeighbour ? nil : CGPoint(x: limit, y: point.y)

        case .right:
            let limit = frame.maxX - margin
            guard point.x > limit else { return nil }
            let hasNeighbour = others.contains {
                abs($0.frame.minX - frame.maxX) < 1 && $0.frame.minY <= point.y && point.y < $0.frame.maxY
            }
            return hasNeighbour ? nil : CGPoint(x: limit, y: point.y)
        }
    }

    /// The display containing the point or, if none does (the cursor can be reported
    /// exactly on the edge), the nearest one.
    public static func display(nearestTo point: CGPoint, in displays: [DockDisplay]) -> DockDisplay? {
        if let hit = displays.first(where: { $0.frame.contains(point) }) {
            return hit
        }
        return displays.min { distance(from: point, to: $0.frame) < distance(from: point, to: $1.frame) }
    }

    private static func distance(from point: CGPoint, to rect: CGRect) -> CGFloat {
        let dx = max(rect.minX - point.x, 0, point.x - rect.maxX)
        let dy = max(rect.minY - point.y, 0, point.y - rect.maxY)
        return (dx * dx + dy * dy).squareRoot()
    }
}
