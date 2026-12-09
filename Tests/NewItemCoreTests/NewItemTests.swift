import Testing
@testable import NewItemCore

@Test func sanitizeNormalisesTypedTypes() {
    #expect(NewItem.sanitize(fileType: " .MD ") == "md")
    #expect(NewItem.sanitize(fileType: "..json") == "json")
    #expect(NewItem.sanitize(fileType: "mp4") == "mp4")
}

@Test func sanitizeRejectsAnythingThatIsNotAPlainType() {
    #expect(NewItem.sanitize(fileType: "") == nil)
    #expect(NewItem.sanitize(fileType: ".") == nil)
    #expect(NewItem.sanitize(fileType: "../etc") == nil)
    #expect(NewItem.sanitize(fileType: "a/b") == nil)
    #expect(NewItem.sanitize(fileType: "tar.gz") == nil)
    #expect(NewItem.sanitize(fileType: "café") == nil)
    #expect(NewItem.sanitize(fileType: String(repeating: "a", count: 17)) == nil)
}

@Test func requestsRoundTrip() {
    let requests = [
        NewItem.Request(kind: .folder, directory: "/Users/me/Desktop"),
        NewItem.Request(kind: .file(type: "md"), directory: "/Users/me/odd | name"),
    ]
    for request in requests {
        #expect(NewItem.decode(NewItem.encode(request)) == request)
    }
}

@Test func decodeRejectsMalformedOrUnsafePayloads() {
    #expect(NewItem.decode("folder") == nil)
    #expect(NewItem.decode("folder|relative/path") == nil)
    #expect(NewItem.decode("file:|/tmp") == nil)
    #expect(NewItem.decode("file:../x|/tmp") == nil)
    #expect(NewItem.decode("file:MD|/tmp") == nil)
    #expect(NewItem.decode("delete|/tmp") == nil)
}

@Test func configDropsInvalidAndDuplicateTypes() {
    #expect(NewItem.decodeConfig("txt,md,../x,MD,,json") == ["txt", "md", "json"])
    #expect(NewItem.decodeConfig(NewItem.encodeConfig(fileTypes: NewItem.defaultFileTypes)) == NewItem.defaultFileTypes)
    #expect(NewItem.decodeConfig("") == [])
}

@Test func uniqueNamesCountUpFromTwo() {
    let taken: Set = ["untitled.txt", "untitled 2.txt", "untitled folder"]
    #expect(NewItem.uniqueName(for: .file(type: "txt"), exists: taken.contains) == "untitled 3.txt")
    #expect(NewItem.uniqueName(for: .file(type: "md"), exists: taken.contains) == "untitled.md")
    #expect(NewItem.uniqueName(for: .folder, exists: taken.contains) == "untitled folder 2")
}
