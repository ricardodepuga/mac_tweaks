import AppKit
import Carbon.HIToolbox
import NewItemCore

/// Provides two ways to create files and folders that also work in iCloud Drive / File Provider
/// folders (where macOS suppresses third-party FinderSync extensions):
///
/// 1. macOS Services ("MacTweaks: New File…" and "MacTweaks: New Folder") in Finder's right-click menu.
/// 2. A Finder-only keyboard shortcut (⌥⌘N) that opens a quick popup menu at the cursor.
@MainActor
final class FinderQuickCreate: NSObject {
    private let getFileTypes: () -> [String]
    private let createItem: (NewItem.Kind, String) -> Void

    private var hotKeyRef: EventHotKeyRef?
    private var eventHandlerRef: EventHandlerRef?
    private var workspaceObserver: NSObjectProtocol?
    private var isShortcutEnabled = false

    private static let hotKeySignature: OSType = 0x4D54_574B // 'MTWK'
    private static let hotKeyID: UInt32 = 1

    init(
        getFileTypes: @escaping () -> [String],
        createItem: @escaping (NewItem.Kind, String) -> Void
    ) {
        self.getFileTypes = getFileTypes
        self.createItem = createItem
        super.init()

        installHotKeyHandler()
        workspaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.syncHotKeyRegistration() }
        }
    }

    func setShortcutEnabled(_ enabled: Bool) {
        isShortcutEnabled = enabled
        syncHotKeyRegistration()
    }

    // MARK: - macOS Services (NSServices)

    @objc func newFileFromService(
        _ pboard: NSPasteboard,
        userData: String?,
        error: AutoreleasingUnsafeMutablePointer<NSString?>
    ) {
        guard let directory = targetDirectory(from: pboard) else {
            NSSound.beep()
            return
        }
        showPopupMenu(in: directory, includeFolder: false)
    }

    @objc func newFolderFromService(
        _ pboard: NSPasteboard,
        userData: String?,
        error: AutoreleasingUnsafeMutablePointer<NSString?>
    ) {
        guard let directory = targetDirectory(from: pboard) else {
            NSSound.beep()
            return
        }
        createItem(.folder, directory)
    }

    private func targetDirectory(from pboard: NSPasteboard) -> String? {
        let urls = pboard.readObjects(
            forClasses: [NSURL.self],
            options: [.urlReadingFileURLsOnly: true]
        ) as? [URL]
        guard let first = urls?.first else { return nil }
        if urls?.count == 1 {
            let values = try? first.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey])
            if values?.isDirectory == true && values?.isPackage != true {
                return first.path
            }
        }
        return first.deletingLastPathComponent().path
    }

    // MARK: - Finder-only Hotkey (⌥⌘N)

    private func installHotKeyHandler() {
        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        let selfPtr = Unmanaged.passUnretained(self).toOpaque()
        InstallEventHandler(
            GetApplicationEventTarget(),
            { _, _, userData in
                guard let userData else { return noErr }
                let instance = Unmanaged<FinderQuickCreate>.fromOpaque(userData).takeUnretainedValue()
                Task { @MainActor in instance.handleHotKey() }
                return noErr
            },
            1,
            &eventType,
            selfPtr,
            &eventHandlerRef
        )
    }

    private func syncHotKeyRegistration() {
        let isFinderActive = NSWorkspace.shared.frontmostApplication?.bundleIdentifier == "com.apple.finder"
        if isShortcutEnabled && isFinderActive {
            registerHotKeyIfNeeded()
        } else {
            unregisterHotKey()
        }
    }

    private func registerHotKeyIfNeeded() {
        guard hotKeyRef == nil else { return }
        let id = EventHotKeyID(signature: Self.hotKeySignature, id: Self.hotKeyID)
        RegisterEventHotKey(
            UInt32(kVK_ANSI_N),
            UInt32(optionKey | cmdKey),
            id,
            GetApplicationEventTarget(),
            0,
            &hotKeyRef
        )
    }

    private func unregisterHotKey() {
        guard let hotKeyRef else { return }
        UnregisterEventHotKey(hotKeyRef)
        self.hotKeyRef = nil
    }

    private func handleHotKey() {
        guard let directory = currentFinderDirectory() else {
            NSSound.beep()
            return
        }
        showPopupMenu(in: directory, includeFolder: true)
    }

    /// Queries Finder for the active window's folder (or Desktop if no window is open).
    private func currentFinderDirectory() -> String? {
        let source = """
        tell application "Finder"
            try
                return POSIX path of (insertion location as alias)
            on error
                return POSIX path of (path to desktop folder)
            end try
        end tell
        """
        guard let script = NSAppleScript(source: source) else { return nil }
        var errorInfo: NSDictionary?
        let result = script.executeAndReturnError(&errorInfo)
        if let errorInfo {
            NSLog("MacTweaks: Finder AppleScript failed: \(errorInfo)")
            return nil
        }
        guard let path = result.stringValue, path.hasPrefix("/") else { return nil }
        return path
    }

    // MARK: - Popup Menu

    private func showPopupMenu(in directory: String, includeFolder: Bool) {
        let menu = NSMenu(title: "New Item")
        let types = getFileTypes()

        for type in types {
            let item = NSMenuItem(title: "New .\(type) File", action: #selector(menuItemPicked(_:)), keyEquivalent: "")
            item.target = self
            item.image = NSImage(systemSymbolName: "doc.badge.plus", accessibilityDescription: nil)
            item.representedObject = MenuAction(kind: .file(type: type), directory: directory)
            menu.addItem(item)
        }

        if includeFolder {
            if !types.isEmpty {
                menu.addItem(.separator())
            }
            let folderItem = NSMenuItem(title: "New Folder", action: #selector(menuItemPicked(_:)), keyEquivalent: "")
            folderItem.target = self
            folderItem.image = NSImage(systemSymbolName: "folder.badge.plus", accessibilityDescription: nil)
            folderItem.representedObject = MenuAction(kind: .folder, directory: directory)
            menu.addItem(folderItem)
        }

        guard !menu.items.isEmpty else { return }
        menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
    }

    @objc private func menuItemPicked(_ sender: NSMenuItem) {
        guard let action = sender.representedObject as? MenuAction else { return }
        createItem(action.kind, action.directory)
    }
}

private final class MenuAction: NSObject {
    let kind: NewItem.Kind
    let directory: String

    init(kind: NewItem.Kind, directory: String) {
        self.kind = kind
        self.directory = directory
    }
}
