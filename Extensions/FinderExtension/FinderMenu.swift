import Cocoa
import FinderSync
import NewItemCore

/// Adds "New File ▸ .txt / .md / …" and "New Folder" to Finder's context menu.
/// The extension is sandboxed, so it only works out the destination and asks the
/// MacTweaks app to create the item.
final class FinderMenu: FIFinderSync {
    private static let cacheKey = "fileTypes"

    /// Finder starts and stops extension instances at will, so the last list received from
    /// the app is cached in the extension's own container.
    private var fileTypes: [String] = UserDefaults.standard.stringArray(forKey: FinderMenu.cacheKey)
        ?? NewItem.defaultFileTypes

    override init() {
        super.init()
        FIFinderSyncController.default().directoryURLs = [URL(fileURLWithPath: "/")]

        let center = DistributedNotificationCenter.default()
        center.addObserver(
            forName: Notification.Name(NewItem.configNotification), object: nil, queue: .main
        ) { [weak self] note in
            guard let payload = note.object as? String else { return }
            let types = NewItem.decodeConfig(payload)
            self?.fileTypes = types
            UserDefaults.standard.set(types, forKey: FinderMenu.cacheKey)
        }
        center.postNotificationName(
            Notification.Name(NewItem.configRequestNotification), object: nil, userInfo: nil, deliverImmediately: true
        )
    }

    /// Whether the last menu was opened on selected items (rather than on a window's background).
    private var menuWasForItems = false

    override func menu(for menuKind: FIMenuKind) -> NSMenu? {
        guard menuKind == .contextualMenuForContainer || menuKind == .contextualMenuForItems else { return nil }
        menuWasForItems = menuKind == .contextualMenuForItems
        let menu = NSMenu(title: "")

        if !fileTypes.isEmpty {
            let fileItem = NSMenuItem(title: "New File", action: nil, keyEquivalent: "")
            fileItem.image = NSImage(systemSymbolName: "doc.badge.plus", accessibilityDescription: nil)
            let submenu = NSMenu(title: "New File")
            for (index, type) in fileTypes.enumerated() {
                let item = NSMenuItem(title: ".\(type)", action: #selector(newFile(_:)), keyEquivalent: "")
                item.tag = index
                submenu.addItem(item)
            }
            fileItem.submenu = submenu
            menu.addItem(fileItem)
        }

        let folderItem = NSMenuItem(title: "New Folder", action: #selector(newFolder(_:)), keyEquivalent: "")
        folderItem.image = NSImage(systemSymbolName: "folder.badge.plus", accessibilityDescription: nil)
        menu.addItem(folderItem)
        return menu
    }

    @objc func newFile(_ sender: AnyObject?) {
        // Finder hands back a copy of the menu item; its title is what reliably survives.
        guard let item = sender as? NSMenuItem else { return }
        let type = NewItem.sanitize(fileType: item.title)
            ?? (fileTypes.indices.contains(item.tag) ? fileTypes[item.tag] : nil)
        guard let type else { return }
        send(.file(type: type))
    }

    @objc func newFolder(_ sender: AnyObject?) {
        send(.folder)
    }

    /// A single folder right-clicked directly is the destination; otherwise the folder being shown.
    /// (Finder can keep a selection while you right-click empty space, so the menu kind decides.)
    private func send(_ kind: NewItem.Kind) {
        let controller = FIFinderSyncController.default()
        var destination = controller.targetedURL()
        if menuWasForItems, let selected = controller.selectedItemURLs(), selected.count == 1 {
            let values = try? selected[0].resourceValues(forKeys: [.isDirectoryKey, .isPackageKey])
            if values?.isDirectory == true && values?.isPackage != true {
                destination = selected[0]
            }
        }
        guard let destination else { return }

        DistributedNotificationCenter.default().postNotificationName(
            Notification.Name(NewItem.createNotification),
            object: NewItem.encode(.init(kind: kind, directory: destination.path)),
            userInfo: nil,
            deliverImmediately: true
        )
    }
}
