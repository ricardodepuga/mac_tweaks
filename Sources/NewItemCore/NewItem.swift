/// Shared between the MacTweaks app and its Finder extension: the messages they exchange
/// and the rules for naming new items.
///
/// The extension is sandboxed and cannot write to arbitrary folders, so it asks the app
/// through distributed notifications. Sandboxed senders lose `userInfo`, so every
/// message is a single string carried in the notification's `object`.
public enum NewItem {
    public static let createNotification = "local.mactweaks.new-item.create"
    public static let configRequestNotification = "local.mactweaks.new-item.config-request"
    public static let configNotification = "local.mactweaks.new-item.config"

    public static let defaultFileTypes = ["txt", "md", "json", "html", "sh", "py"]

    public enum Kind: Equatable, Sendable {
        case folder
        case file(type: String)
    }

    public struct Request: Equatable, Sendable {
        public let kind: Kind
        /// Absolute path of the folder the item is created in.
        public let directory: String

        public init(kind: Kind, directory: String) {
            self.kind = kind
            self.directory = directory
        }
    }

    // MARK: - File types

    /// Normalises a user-typed file type (" .MD " -> "md"). Returns `nil` unless the result is
    /// 1–16 lowercase ASCII letters or digits, so a type can never smuggle in a path.
    public static func sanitize(fileType: String) -> String? {
        var value = Substring(fileType.lowercased())
        while value.first?.isWhitespace == true { value = value.dropFirst() }
        while value.last?.isWhitespace == true { value = value.dropLast() }
        while value.first == "." { value = value.dropFirst() }
        guard (1...16).contains(value.count),
              value.unicodeScalars.allSatisfy({ ("a"..."z").contains($0) || ("0"..."9").contains($0) })
        else { return nil }
        return String(value)
    }

    // MARK: - Messages

    /// "folder|/path" or "file:md|/path". Paths may contain "|", so only the first one separates.
    public static func encode(_ request: Request) -> String {
        switch request.kind {
        case .folder: return "folder|\(request.directory)"
        case .file(let type): return "file:\(type)|\(request.directory)"
        }
    }

    public static func decode(_ payload: String) -> Request? {
        guard let bar = payload.firstIndex(of: "|") else { return nil }
        let head = payload[..<bar]
        let directory = String(payload[payload.index(after: bar)...])
        guard directory.hasPrefix("/") else { return nil }

        if head == "folder" {
            return Request(kind: .folder, directory: directory)
        }
        guard head.hasPrefix("file:"),
              let type = sanitize(fileType: String(head.dropFirst("file:".count))),
              type == head.dropFirst("file:".count)
        else { return nil }
        return Request(kind: .file(type: type), directory: directory)
    }

    public static func encodeConfig(fileTypes: [String]) -> String {
        fileTypes.joined(separator: ",")
    }

    /// Invalid entries and duplicates are dropped; order is kept.
    public static func decodeConfig(_ payload: String) -> [String] {
        var seen = Set<String>()
        return payload.split(separator: ",").compactMap { sanitize(fileType: String($0)) }.filter { seen.insert($0).inserted }
    }

    // MARK: - Naming

    /// "untitled.txt", "untitled 2.txt", … or "untitled folder", "untitled folder 2", …
    /// `exists` is asked about a name inside the destination folder.
    public static func uniqueName(for kind: Kind, exists: (String) -> Bool) -> String {
        let (base, suffix): (String, String)
        switch kind {
        case .folder: (base, suffix) = ("untitled folder", "")
        case .file(let type): (base, suffix) = ("untitled", ".\(type)")
        }
        var candidate = base + suffix
        var number = 2
        while exists(candidate) {
            candidate = "\(base) \(number)\(suffix)"
            number += 1
        }
        return candidate
    }
}
