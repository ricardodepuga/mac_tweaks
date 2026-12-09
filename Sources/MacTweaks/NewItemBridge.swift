import AppKit
import NewItemCore

/// Receives "create" requests from the Finder extension and creates the items, since the
/// sandboxed extension cannot. Also keeps the extension's list of file types up to date.
@MainActor
final class NewItemBridge {
    /// Types offered under "New File". Only these are accepted in requests.
    var fileTypes: [String] {
        didSet { broadcastConfig() }
    }

    private var observers: [NSObjectProtocol] = []

    init(fileTypes: [String]) {
        self.fileTypes = fileTypes
        let center = DistributedNotificationCenter.default()

        observers.append(center.addObserver(
            forName: Notification.Name(NewItem.createNotification), object: nil, queue: .main
        ) { [weak self] note in
            let payload = note.object as? String
            Task { @MainActor in
                if let payload { self?.handle(payload) }
            }
        })
        observers.append(center.addObserver(
            forName: Notification.Name(NewItem.configRequestNotification), object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.broadcastConfig() }
        })

        broadcastConfig()
    }

    func broadcastConfig() {
        DistributedNotificationCenter.default().postNotificationName(
            Notification.Name(NewItem.configNotification),
            object: NewItem.encodeConfig(fileTypes: fileTypes),
            userInfo: nil,
            deliverImmediately: true
        )
    }

    /// Any local process can post this notification, so the request is checked before acting on it.
    private func handle(_ payload: String) {
        guard let request = NewItem.decode(payload) else { return }
        if case .file(let type) = request.kind, !fileTypes.contains(type) { return }
        create(kind: request.kind, in: request.directory)
    }

    func create(kind: NewItem.Kind, in directoryPath: String) {
        let fileManager = FileManager.default
        let directory = URL(fileURLWithPath: directoryPath, isDirectory: true).standardizedFileURL
        var isDirectory: ObjCBool = false
        guard fileManager.fileExists(atPath: directory.path, isDirectory: &isDirectory), isDirectory.boolValue,
              fileManager.isWritableFile(atPath: directory.path)
        else {
            NSSound.beep()
            return
        }

        let name = NewItem.uniqueName(for: kind) {
            fileManager.fileExists(atPath: directory.appendingPathComponent($0).path)
        }
        let url = directory.appendingPathComponent(name)
        do {
            switch kind {
            case .folder:
                try fileManager.createDirectory(at: url, withIntermediateDirectories: false)
            case .file:
                try Data().write(to: url, options: .withoutOverwriting)
            }
            NSWorkspace.shared.activateFileViewerSelecting([url])
        } catch {
            NSLog("MacTweaks: could not create \(url.path): \(error)")
            NSSound.beep()
        }
    }
}
