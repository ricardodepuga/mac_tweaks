import AppKit
import CoreGraphics
import DockLockCore

struct ScreenInfo: Identifiable, Equatable {
    let id: CGDirectDisplayID
    /// Stable identifier of the display (survives reboots and reconnecting the cable).
    let uuid: String
    let name: String
    /// In global Quartz coordinates.
    let frame: CGRect

    var dockDisplay: DockDisplay { DockDisplay(id: id, frame: frame) }
}

enum ScreenManager {
    static func currentScreens() -> [ScreenInfo] {
        var seenNames: [String: Int] = [:]
        return NSScreen.screens.compactMap { screen in
            guard let id = displayID(of: screen) else { return nil }
            let count = (seenNames[screen.localizedName] ?? 0) + 1
            seenNames[screen.localizedName] = count
            let name = count > 1 ? "\(screen.localizedName) (\(count))" : screen.localizedName
            return ScreenInfo(id: id, uuid: uuid(of: id), name: name, frame: CGDisplayBounds(id))
        }
    }

    /// The Dock orientation configured in System Settings.
    static func dockEdge() -> DockEdge {
        let domain = "com.apple.dock" as CFString
        CFPreferencesAppSynchronize(domain)
        let value = CFPreferencesCopyAppValue("orientation" as CFString, domain) as? String
        return value.flatMap(DockEdge.init(rawValue:)) ?? .bottom
    }

    /// The display currently showing the Dock (inferred from the screen's usable area),
    /// or the main display if that cannot be told (for example, with the Dock hidden).
    static func screenShowingDock(edge: DockEdge) -> CGDirectDisplayID {
        let withDock = NSScreen.screens.first { screen in
            switch edge {
            case .bottom: return screen.visibleFrame.minY > screen.frame.minY + 1
            case .left: return screen.visibleFrame.minX > screen.frame.minX + 1
            case .right: return screen.visibleFrame.maxX < screen.frame.maxX - 1
            }
        }
        return withDock.flatMap(displayID(of:)) ?? CGMainDisplayID()
    }

    private static func displayID(of screen: NSScreen) -> CGDirectDisplayID? {
        (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
    }

    private static func uuid(of id: CGDirectDisplayID) -> String {
        guard let cfUUID = CGDisplayCreateUUIDFromDisplayID(id)?.takeRetainedValue(),
              let string = CFUUIDCreateString(kCFAllocatorDefault, cfUUID)
        else { return "display-\(id)" }
        return string as String
    }
}
