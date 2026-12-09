import AppKit
import ApplicationServices
import Combine
import FinderSync
import NewItemCore
import ServiceManagement

@MainActor
final class AppState: ObservableObject {
    private enum Keys {
        static let enabled = "enabled"
        static let anchorUUID = "anchorUUID"
        static let fileTypes = "fileTypes"
        static let customFileTypes = "customFileTypes"
        static let finderShortcutEnabled = "finderShortcutEnabled"
        static let migrated = "migratedFromDockLock"
    }

    // MARK: Dock lock

    @Published var isEnabled: Bool {
        didSet {
            UserDefaults.standard.set(isEnabled, forKey: Keys.enabled)
            refresh()
        }
    }
    @Published private(set) var screens: [ScreenInfo] = []
    @Published private(set) var hasPermission = false
    @Published private(set) var isTapActive = false
    @Published private(set) var launchAtLogin = false

    // MARK: New File / New Folder

    /// Types currently offered in Finder, in menu order.
    @Published private(set) var fileTypes: [String]
    /// Types the user added beyond the defaults (kept even while switched off).
    @Published private(set) var customFileTypes: [String]
    @Published private(set) var isFinderExtensionEnabled = false
    @Published var isFinderShortcutEnabled: Bool {
        didSet {
            UserDefaults.standard.set(isFinderShortcutEnabled, forKey: Keys.finderShortcutEnabled)
            quickCreate?.setShortcutEnabled(isFinderShortcutEnabled)
        }
    }

    /// Every type shown in the settings submenu: defaults first, then custom ones.
    var knownFileTypes: [String] { NewItem.defaultFileTypes + customFileTypes }

    /// The user's saved choice; it may refer to a display that is not connected right now.
    private var savedAnchorUUID: String?
    private let tapManager = EventTapManager()
    private let bridge: NewItemBridge
    private var quickCreate: FinderQuickCreate?
    private var observers: [NSObjectProtocol] = []
    private var statusTimer: Timer?

    init() {
        let defaults = UserDefaults.standard
        Self.migrateFromDockLock(into: defaults)
        defaults.register(defaults: [
            Keys.enabled: true,
            Keys.fileTypes: NewItem.defaultFileTypes,
            Keys.finderShortcutEnabled: true,
        ])

        isEnabled = defaults.bool(forKey: Keys.enabled)
        isFinderShortcutEnabled = defaults.bool(forKey: Keys.finderShortcutEnabled)
        savedAnchorUUID = defaults.string(forKey: Keys.anchorUUID)
        let customs = (defaults.stringArray(forKey: Keys.customFileTypes) ?? []).compactMap(NewItem.sanitize(fileType:))
        customFileTypes = customs
        let types = (defaults.stringArray(forKey: Keys.fileTypes) ?? []).compactMap(NewItem.sanitize(fileType:))
        fileTypes = types
        bridge = NewItemBridge(fileTypes: types)
        launchAtLogin = SMAppService.mainApp.status == .enabled
        hasPermission = AXIsProcessTrusted()
        isFinderExtensionEnabled = FIFinderSyncController.isExtensionEnabled

        let quickCreate = FinderQuickCreate(
            getFileTypes: { [weak self] in self?.fileTypes ?? NewItem.defaultFileTypes },
            createItem: { [weak self] kind, directory in self?.bridge.create(kind: kind, in: directory) }
        )
        quickCreate.setShortcutEnabled(isFinderShortcutEnabled)
        self.quickCreate = quickCreate
        DispatchQueue.main.async {
            NSApplication.shared.servicesProvider = quickCreate
            NSUpdateDynamicServices()
        }

        if savedAnchorUUID == nil {
            let dockScreen = ScreenManager.screenShowingDock(edge: ScreenManager.dockEdge())
            savedAnchorUUID = ScreenManager.currentScreens().first { $0.id == dockScreen }?.uuid
            defaults.set(savedAnchorUUID, forKey: Keys.anchorUUID)
        }

        observers.append(NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        })
        observers.append(DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name("com.apple.dock.prefchanged"), object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        })

        // Neither the Accessibility permission nor the extension's on/off state sends a notification.
        statusTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                let extensionEnabled = FIFinderSyncController.isExtensionEnabled
                if extensionEnabled != self.isFinderExtensionEnabled {
                    self.isFinderExtensionEnabled = extensionEnabled
                }
                let trusted = AXIsProcessTrusted()
                if trusted != self.hasPermission || (trusted && self.isEnabled && !self.isTapActive) {
                    self.refresh()
                }
            }
        }

        if !hasPermission { requestPermission() }
        refresh()
    }

    /// Carries the Dock settings over from the app's previous name, once.
    private static func migrateFromDockLock(into defaults: UserDefaults) {
        guard !defaults.bool(forKey: Keys.migrated) else { return }
        defaults.set(true, forKey: Keys.migrated)
        guard let old = UserDefaults(suiteName: "local.docklock.DockLock") else { return }
        if let anchor = old.string(forKey: Keys.anchorUUID) {
            defaults.set(anchor, forKey: Keys.anchorUUID)
        }
        if old.object(forKey: Keys.enabled) != nil {
            defaults.set(old.bool(forKey: Keys.enabled), forKey: Keys.enabled)
        }
    }

    // MARK: Dock

    /// UUID of the anchor display in use: the saved choice or, if that display is not connected, the main one.
    /// Setting it also moves the Dock to that display.
    var anchorUUID: String {
        get {
            if let savedAnchorUUID, screens.contains(where: { $0.uuid == savedAnchorUUID }) {
                return savedAnchorUUID
            }
            return screens.first { $0.id == CGMainDisplayID() }?.uuid ?? screens.first?.uuid ?? ""
        }
        set {
            guard newValue != anchorUUID else { return }
            objectWillChange.send()
            savedAnchorUUID = newValue
            UserDefaults.standard.set(newValue, forKey: Keys.anchorUUID)
            // Refresh first so the new anchor's edge is no longer blocked when the Dock is pushed there.
            refresh()
            moveDockToAnchor()
        }
    }

    func moveDockToAnchor() {
        guard hasPermission, let anchor = screens.first(where: { $0.uuid == anchorUUID }) else { return }
        DockMover.moveDock(to: anchor.frame, edge: ScreenManager.dockEdge())
    }

    func requestPermission() {
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }

    func openAccessibilitySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: New File types

    func isFileTypeOn(_ type: String) -> Bool { fileTypes.contains(type) }

    func setFileType(_ type: String, on: Bool) {
        var types = fileTypes.filter { $0 != type }
        if on {
            // Keep the menu in the same order as the settings list.
            types.append(type)
            let order = knownFileTypes
            types.sort { (order.firstIndex(of: $0) ?? .max) < (order.firstIndex(of: $1) ?? .max) }
        }
        saveFileTypes(types)
    }

    /// Returns `false` if the text is not a valid file type.
    @discardableResult
    func addCustomFileType(_ text: String) -> Bool {
        guard let type = NewItem.sanitize(fileType: text) else { return false }
        if !knownFileTypes.contains(type) {
            customFileTypes.append(type)
            UserDefaults.standard.set(customFileTypes, forKey: Keys.customFileTypes)
        }
        setFileType(type, on: true)
        return true
    }

    func resetFileTypes() {
        customFileTypes = []
        UserDefaults.standard.set(customFileTypes, forKey: Keys.customFileTypes)
        saveFileTypes(NewItem.defaultFileTypes)
    }

    private func saveFileTypes(_ types: [String]) {
        fileTypes = types
        bridge.fileTypes = types
        UserDefaults.standard.set(types, forKey: Keys.fileTypes)
    }

    func openFinderExtensionSettings() {
        FIFinderSyncController.showExtensionManagementInterface()
    }

    // MARK: General

    func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            NSLog("MacTweaks: could not change the launch-at-login setting: \(error)")
        }
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }

    /// Re-reads displays, Dock orientation and permission, and starts or stops the tap accordingly.
    func refresh() {
        screens = ScreenManager.currentScreens()
        hasPermission = AXIsProcessTrusted()

        if let anchor = screens.first(where: { $0.uuid == anchorUUID }) {
            tapManager.configuration = .init(
                displays: screens.map(\.dockDisplay),
                anchorID: anchor.id,
                edge: ScreenManager.dockEdge()
            )
        } else {
            tapManager.configuration = nil
        }

        if isEnabled && hasPermission {
            tapManager.start()
        } else {
            tapManager.stop()
        }
        isTapActive = tapManager.isRunning
    }
}
