import CoreGraphics
import Testing
@testable import DockLockCore

// Two displays side by side: the anchor (1) on the left and a secondary (2) on the right.
private let anchor = DockDisplay(id: 1, frame: CGRect(x: 0, y: 0, width: 1920, height: 1080))
private let right = DockDisplay(id: 2, frame: CGRect(x: 1920, y: 0, width: 2560, height: 1440))
private let sideBySide = [anchor, right]

private func corrected(
    _ x: CGFloat, _ y: CGFloat,
    displays: [DockDisplay] = sideBySide,
    anchorID: UInt32 = 1,
    edge: DockEdge = .bottom
) -> CGPoint? {
    DockGeometry.correctedLocation(for: CGPoint(x: x, y: y), displays: displays, anchorID: anchorID, edge: edge)
}

@Test func cursorAtBottomOfOtherScreenIsHeldBack() {
    #expect(corrected(2500, 1439.5) == CGPoint(x: 2500, y: 1437))
}

@Test func cursorReportedOnTheEdgeItselfIsHeldBack() {
    // y == maxY falls outside the rectangle; it must be attributed to the nearest display.
    #expect(corrected(2500, 1440) == CGPoint(x: 2500, y: 1437))
}

@Test func cursorAwayFromEdgeIsUntouched() {
    #expect(corrected(2500, 700) == nil)
    #expect(corrected(2500, 1437) == nil)
}

@Test func anchorScreenIsNeverBlocked() {
    #expect(corrected(500, 1079.5) == nil)
}

@Test func changingAnchorMovesTheBlockedEdge() {
    #expect(corrected(500, 1079.5, anchorID: 2) == CGPoint(x: 500, y: 1077))
    #expect(corrected(2500, 1439.5, anchorID: 2) == nil)
}

@Test func singleDisplayIsNeverBlocked() {
    #expect(corrected(500, 1079.5, displays: [anchor], anchorID: 1) == nil)
}

@Test func unknownAnchorDisablesBlocking() {
    #expect(corrected(2500, 1439.5, anchorID: 99) == nil)
}

@Test func bottomEdgeWithScreenBelowIsAPassage() {
    // Secondary display above the anchor, partially overlapping in x.
    let top = DockDisplay(id: 2, frame: CGRect(x: -320, y: -1440, width: 2560, height: 1440))
    let stacked = [anchor, top]
    // Above the anchor: the cursor must be able to move down.
    #expect(corrected(500, -0.5, displays: stacked) == nil)
    // The part overhanging on the left has no display below: it is a Dock trigger.
    #expect(corrected(-200, -0.5, displays: stacked) == CGPoint(x: -200, y: -3))
}

@Test func leftDockBlocksLeftEdgeOfOtherScreen() {
    let left = DockDisplay(id: 2, frame: CGRect(x: -2560, y: 0, width: 2560, height: 1440))
    #expect(corrected(-2559.5, 300, displays: [anchor, left], edge: .left) == CGPoint(x: -2557, y: 300))
    // The left edge of the right display touches the anchor: it is a passage.
    #expect(corrected(1920.5, 300, edge: .left) == nil)
}

@Test func rightDockBlocksRightEdgeOfOtherScreen() {
    #expect(corrected(4479.5, 300, edge: .right) == CGPoint(x: 4477, y: 300))
    // With the anchor on the right, the other display's right edge is a passage.
    #expect(corrected(1919.5, 300, anchorID: 2, edge: .right) == nil)
}
