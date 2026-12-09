import CoreGraphics
import DockLockCore
import Foundation

/// Intercepts mouse movement and keeps the cursor off the Dock edge of every
/// display except the anchor.
final class EventTapManager {
    struct Configuration {
        var displays: [DockDisplay]
        var anchorID: UInt32
        var edge: DockEdge
    }

    /// Read from the tap callback, which runs on the main run loop.
    var configuration: Configuration?

    private var tap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private let suppressionSource = CGEventSource(stateID: .combinedSessionState)

    var isRunning: Bool { tap != nil }

    /// Returns `false` if the system refuses the tap (usually a missing Accessibility permission).
    @discardableResult
    func start() -> Bool {
        if tap != nil { return true }

        let types: [CGEventType] = [.mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged]
        let mask = types.reduce(CGEventMask(0)) { $0 | (CGEventMask(1) << CGEventMask($1.rawValue)) }

        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: eventTapCallback,
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else { return false }

        disableWarpSuppression()

        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        self.tap = tap
        self.runLoopSource = source
        return true
    }

    func stop() {
        guard let tap else { return }
        CGEvent.tapEnable(tap: tap, enable: false)
        if let runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), runLoopSource, .commonModes)
        }
        CFMachPortInvalidate(tap)
        self.tap = nil
        self.runLoopSource = nil
    }

    /// After a cursor warp the system ignores real mouse input for ~250 ms by default,
    /// which makes the cursor stick when sliding along a blocked edge. Turn that off.
    private func disableWarpSuppression() {
        suppressionSource?.localEventsSuppressionInterval = 0

        // The process-wide setting is only reachable through this deprecated C function,
        // which Swift does not import.
        typealias SetInterval = @convention(c) (Double) -> Int32
        let defaultHandle = UnsafeMutableRawPointer(bitPattern: -2) // RTLD_DEFAULT
        if let symbol = dlsym(defaultHandle, "CGSetLocalEventsSuppressionInterval") {
            _ = unsafeBitCast(symbol, to: SetInterval.self)(0)
        }
    }

    fileprivate func handle(type: CGEventType, event: CGEvent) {
        // The system disables the tap if the callback is slow or on certain user input.
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return
        }
        guard let configuration,
              let corrected = DockGeometry.correctedLocation(
                  for: event.location,
                  displays: configuration.displays,
                  anchorID: configuration.anchorID,
                  edge: configuration.edge
              )
        else { return }

        CGWarpMouseCursorPosition(corrected)
        CGAssociateMouseAndMouseCursorPosition(1)
        event.location = corrected
    }
}

private func eventTapCallback(
    proxy: CGEventTapProxy,
    type: CGEventType,
    event: CGEvent,
    userInfo: UnsafeMutableRawPointer?
) -> Unmanaged<CGEvent>? {
    if let userInfo {
        Unmanaged<EventTapManager>.fromOpaque(userInfo).takeUnretainedValue().handle(type: type, event: event)
    }
    return Unmanaged.passUnretained(event)
}
