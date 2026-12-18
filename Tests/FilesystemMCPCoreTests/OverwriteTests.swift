import Foundation
import Testing

@testable import FilesystemMCPCore

private func extendedAttributes(of path: String) -> [String: Data] {
    let size = listxattr(path, nil, 0, XATTR_NOFOLLOW)
    guard size > 0 else { return [:] }
    var names = [CChar](repeating: 0, count: size)
    listxattr(path, &names, size, XATTR_NOFOLLOW)
    var result: [String: Data] = [:]
    var start = 0
    for index in 0..<size where names[index] == 0 {
        let name = String(cString: Array(names[start...index]))
        start = index + 1
        let length = getxattr(path, name, nil, 0, 0, XATTR_NOFOLLOW)
        guard length >= 0 else { continue }
        var value = [UInt8](repeating: 0, count: length)
        getxattr(path, name, &value, length, 0, XATTR_NOFOLLOW)
        result[name] = Data(value)
    }
    return result
}

private struct Metadata: Equatable {
    let attributes: [String: Data]
    let creationDate: Date
    let permissions: Int
    let group: String
    let tags: [String]
    let isHidden: Bool

    init(_ url: URL) throws {
        let values = try url.resourceValues(forKeys: [.creationDateKey, .tagNamesKey, .isHiddenKey])
        let item = try FileManager.default.attributesOfItem(atPath: url.path)
        attributes = extendedAttributes(of: url.path).filter { $0.key != "com.apple.provenance" }
        creationDate = values.creationDate ?? .distantPast
        permissions = item[.posixPermissions] as? Int ?? -1
        group = item[.groupOwnerAccountName] as? String ?? ""
        tags = values.tagNames ?? []
        isHidden = values.isHidden ?? false
    }
}

private func decorate(_ url: URL) throws {
    var item = url
    var values = URLResourceValues()
    values.tagNames = ["Red", "Project"]
    values.isHidden = true
    values.creationDate = Date(timeIntervalSince1970: 1_000_000_000)
    values.contentModificationDate = Date(timeIntervalSince1970: 1_100_000_000)
    try item.setResourceValues(values)
    try FileManager.default.setAttributes([.posixPermissions: 0o640], ofItemAtPath: url.path)
    #expect(setxattr(url.path, "com.example.invented", "kept", 4, 0, 0) == 0)
    #expect(setxattr(url.path, "com.apple.quarantine", "0081;5f000000;Invented;", 23, 0, 0) == 0)
}

@Suite("Overwrite and edit replace the file and keep what belongs to it")
struct OverwriteTests {

    @Test("In a folder whose group is not the temporary folder's, overwrite keeps the permissions and the group")
    func groupAndPermissionsInAnotherFolder() async throws {
        let folder = URL(fileURLWithPath: "/private/tmp").appendingPathComponent("TESTING: filesystem-mcp-group-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let folders = [ReachableFolder(name: "invented", path: folder.path, isProtectedByPrivacy: false)]
        let tools = FilesystemTools(folders: folders, volumes: FakeVolumes())
        let file = folder.appendingPathComponent("a.txt")
        try Data("old".utf8).write(to: file)
        try FileManager.default.setAttributes([.posixPermissions: 0o640], ofItemAtPath: file.path)
        let before = try Metadata(file)
        let output = await tools.handle(
            ToolCall(
                name: ToolCatalog.writeName,
                arguments: ["path": .string(file.path), "contents": "new", "overwrite": true, "expected_name": "a.txt"]))
        #expect(!output.isError)
        #expect(try String(contentsOf: file, encoding: .utf8) == "new")
        #expect(try Metadata(file) == before)
        #expect(try Metadata(file).permissions == 0o640)
    }

    @Test("overwrite keeps tags, extended attributes, flags, permissions and the creation date, and changes the contents")
    func overwriteKeepsMetadata() async throws {
        let space = try Workspace()
        let file = try space.file("a.txt", "original contents")
        try decorate(file)
        let before = try Metadata(file)
        let result = await space.call(
            ToolCatalog.writeName, ["path": .string(file.path), "contents": "new contents", "overwrite": true])
        #expect(!result.isError, "\(result.text)")
        #expect(try String(contentsOf: file, encoding: .utf8) == "new contents")
        let after = try Metadata(file)
        #expect(after == before)
        #expect(after.tags == ["Red", "Project"])
        #expect(after.attributes["com.example.invented"] == Data("kept".utf8))
        #expect(after.attributes["com.apple.quarantine"] != nil)
        #expect(after.isHidden)
        #expect(after.permissions == 0o640)
        #expect(after.creationDate == Date(timeIntervalSince1970: 1_000_000_000))
        let modified = try URL(fileURLWithPath: file.path).resourceValues(forKeys: [.contentModificationDateKey])
            .contentModificationDate
        #expect(try #require(modified) > Date(timeIntervalSince1970: 1_100_000_000))
    }

    @Test("edit keeps the same metadata")
    func editKeepsMetadata() async throws {
        let space = try Workspace()
        let file = try space.file("a.txt", "alpha beta")
        try decorate(file)
        let before = try Metadata(file)
        let result = await space.call(
            ToolCatalog.editName, ["path": .string(file.path), "find": "beta", "replace": "gamma"])
        #expect(!result.isError, "\(result.text)")
        #expect(try String(contentsOf: file, encoding: .utf8) == "alpha gamma")
        #expect(try Metadata(file) == before)
    }

    @Test("A replacement that cannot be finished leaves the original, whole, and leaves nothing behind")
    func failureKeepsTheOriginal() async throws {
        let space = try Workspace()
        let name = "kept-\(UUID().uuidString).txt"
        let file = try space.file(name, "the original")
        try decorate(file)
        let before = try Metadata(file)
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: space.writable.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: space.writable.path) }

        let overwritten = await space.call(
            ToolCatalog.writeName, ["path": .string(file.path), "contents": "lost?", "overwrite": true])
        let edited = await space.call(
            ToolCatalog.editName, ["path": .string(file.path), "find": "original", "replace": "lost?"])
        #expect(overwritten.isError)
        #expect(edited.isError)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: space.writable.path)
        #expect(try String(contentsOf: file, encoding: .utf8) == "the original")
        #expect(try Metadata(file) == before)
        let siblings = try FileManager.default.contentsOfDirectory(atPath: space.writable.path)
        #expect(siblings == [name])
    }

    @Test("A file that may not be written is not replaced by overwrite")
    func readOnlyFileStaysAsItIs() async throws {
        let space = try Workspace()
        let file = try space.file("locked.txt", "locked")
        try FileManager.default.setAttributes([.posixPermissions: 0o444], ofItemAtPath: file.path)
        let result = await space.call(
            ToolCatalog.writeName, ["path": .string(file.path), "contents": "x", "overwrite": true])
        #expect(result.isError)
        #expect(try String(contentsOf: file, encoding: .utf8) == "locked")
    }

    @Test("A hard link keeps the old contents when its other name is overwritten or edited")
    func hardLinksAreNotWrittenThrough() async throws {
        let space = try Workspace()
        let file = try space.file("a.txt", "shared")
        let other = space.writable.appendingPathComponent("other-name.txt")
        try FileManager.default.linkItem(at: file, to: other)
        let overwritten = await space.call(
            ToolCatalog.writeName, ["path": .string(file.path), "contents": "changed", "overwrite": true])
        #expect(!overwritten.isError)
        #expect(try String(contentsOf: file, encoding: .utf8) == "changed")
        #expect(try String(contentsOf: other, encoding: .utf8) == "shared")
        let edited = await space.call(
            ToolCatalog.editName, ["path": .string(other.path), "find": "shared", "replace": "edited"])
        #expect(!edited.isError)
        #expect(try String(contentsOf: other, encoding: .utf8) == "edited")
        #expect(try String(contentsOf: file, encoding: .utf8) == "changed")
    }

    @Test("Appending and writing at an offset refuse a file that has other names, and change nothing")
    func hardLinksAreNotAppendedTo() async throws {
        let space = try Workspace()
        let file = try space.file("a.txt", "shared")
        let other = space.writable.appendingPathComponent("other-name.txt")
        try FileManager.default.linkItem(at: file, to: other)
        let appended = await space.call(
            ToolCatalog.writeName, ["path": .string(file.path), "contents": "+more", "append": true])
        let patched = await space.call(
            ToolCatalog.writeName, ["path": .string(other.path), "contents": "X", "offset": 0])
        #expect(appended.isError && appended.text.contains("2 names"))
        #expect(patched.isError && patched.text.contains("2 names"))
        #expect(try String(contentsOf: file, encoding: .utf8) == "shared")
        try FileManager.default.removeItem(at: other)
        let alone = await space.call(
            ToolCatalog.writeName, ["path": .string(file.path), "contents": "+more", "append": true])
        #expect(!alone.isError)
        #expect(try String(contentsOf: file, encoding: .utf8) == "shared+more")
    }

    @Test("An overwrite of a file with no other names does not leave a stray file beside it")
    func nothingIsLeftBeside() async throws {
        let space = try Workspace()
        let name = "only-\(UUID().uuidString).txt"
        let file = try space.file(name, "one")
        _ = await space.call(
            ToolCatalog.writeName, ["path": .string(file.path), "contents": "two", "overwrite": true])
        _ = await space.call(
            ToolCatalog.editName, ["path": .string(file.path), "find": "two", "replace": "three"])
        #expect(try FileManager.default.contentsOfDirectory(atPath: space.writable.path) == [name])
        #expect(try String(contentsOf: file, encoding: .utf8) == "three")
    }
}
