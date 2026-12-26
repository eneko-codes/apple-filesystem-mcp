import Foundation
import Testing

@testable import FilesystemMCPCore

private func path(_ url: URL) -> Value { .string(url.path) }

private func text(_ url: URL) throws -> String { try String(contentsOf: url, encoding: .utf8) }

private func makeAlias(_ url: URL, to original: URL) throws {
    try URL.writeBookmarkData(try original.bookmarkData(options: .suitableForBookmarkFile), to: url)
}

@Suite("Finder aliases")
struct AliasDispatchTests {

    private let space: Workspace
    private let originals: URL
    private let original: URL
    private let alias: URL
    private let folderAlias: URL

    init() throws {
        space = try Workspace()
        originals = try space.directory("originals")
        original = try space.file("note.txt", in: originals, "needle")
        alias = space.writable.appendingPathComponent("note alias")
        folderAlias = space.writable.appendingPathComponent("folder alias")
        try makeAlias(alias, to: original)
        try makeAlias(folderAlias, to: originals)
    }

    private func expectUntouched() throws {
        #expect(try text(original) == "needle")
        #expect(FinderAlias.isAlias(alias.path))
        #expect(FinderAlias.original(ofAliasAt: alias.path) != .notFound)
    }

    private var followedNotice: String { "'\(alias.path)' is a Finder alias of '" }

    private func actedNotice(_ url: URL) -> String {
        "'\(url.path)' is a Finder alias; the call acted on the alias itself, not on its original."
    }

    @Test("Reading follows an alias at the end and in the middle, and says so")
    func readingFollows() async throws {
        let read = await space.call(ToolCatalog.readTextName, ["path": path(alias)])
        #expect(!read.isError && read.object["text"] as? String == "needle")
        #expect(read.notices.contains(followedNotice) && read.notices.contains("the alias was followed."))
        let through = await space.call(ToolCatalog.readTextName, ["path": path(folderAlias.appendingPathComponent("note.txt"))])
        #expect(!through.isError && through.object["text"] as? String == "needle" && through.notices.contains("folder alias"))
        let listed = await space.call(ToolCatalog.contentsOfDirectoryName, ["path": path(folderAlias), "keys": ["name"]])
        #expect(listed.rows.compactMap { $0["name"] as? String } == ["note.txt"])
        let failed = await space.call(ToolCatalog.readTextName, ["path": path(folderAlias)])
        #expect(failed.isError && failed.text.contains("Finder alias of") && failed.text.contains("needs a file"))
    }

    @Test("A tool that writes content refuses an alias and changes neither it nor its original")
    func writingIsRefused() async throws {
        let bytes = try Data(contentsOf: alias)
        let calls: [(String, [String: Value])] = [
            (ToolCatalog.writeName, ["path": path(alias), "contents": "x"]),
            (ToolCatalog.writeName, ["path": path(alias), "contents": "x", "overwrite": true]),
            (ToolCatalog.writeName, ["path": path(alias), "contents": "x", "append": true]),
            (ToolCatalog.writeName, ["path": path(alias), "contents": "x", "offset": 0]),
            (ToolCatalog.editName, ["path": path(alias), "find": "needle", "replace": "x"]),
            (ToolCatalog.addVersionName, ["path": path(alias), "contentsOf": path(original)]),
            (ToolCatalog.replaceVersionName, ["path": path(alias), "versionIdentifier": "x", "confirm": true]),
            (ToolCatalog.resolveVersionName, ["path": path(alias), "versionIdentifier": "x"]),
            (ToolCatalog.removeVersionName, ["path": path(alias), "others": true, "confirm": true]),
        ]
        for (name, arguments) in calls {
            let result = await space.call(name, arguments)
            #expect(
                result.isError && result.text.contains("'\(alias.path)' is a Finder alias of '")
                    && result.text.contains("Nothing was changed. To change the original, call again with its path."),
                "\(name): \(result.text)")
        }
        #expect(try Data(contentsOf: alias) == bytes)
        try expectUntouched()
    }

    @Test("Acting on an alias acts on the alias alone and says so")
    func actingStaysOnTheAlias() async throws {
        let values = await space.call(ToolCatalog.getResourceValuesName, ["path": path(alias), "keys": ["isAliasFile"]])
        #expect(values.notices == actedNotice(alias))
        #expect((values.object["aliasOf"] as? String)?.hasSuffix("originals/note.txt") == true)
        let attributes = await space.call(ToolCatalog.getAttributesName, ["path": path(alias)])
        #expect((attributes.object["aliasOf"] as? String)?.hasSuffix("originals/note.txt") == true)

        let before = try FileManager.default.attributesOfItem(atPath: original.path)[.posixPermissions] as? Int
        let mode = await space.call(ToolCatalog.setAttributesName, ["path": path(alias), "attributes": ["posixPermissions": 0o600]])
        let hidden = await space.call(ToolCatalog.setResourceValuesName, ["path": path(alias), "values": ["isHidden": false, "tagNames": ["Red"]]])
        #expect(mode.notices == actedNotice(alias) && hidden.notices == actedNotice(alias), "\(mode.text) \(hidden.text)")
        #expect(try FileManager.default.attributesOfItem(atPath: original.path)[.posixPermissions] as? Int == before)
        #expect(try original.resourceValues(forKeys: [.tagNamesKey]).tagNames?.isEmpty != false)

        let copy = space.writable.appendingPathComponent("copy")
        let copied = await space.call(ToolCatalog.copyItemName, ["at": path(alias), "to": path(copy)])
        #expect(copied.notices == actedNotice(alias) && FinderAlias.isAlias(copy.path), "\(copied.text)")
        let renamed = await space.call(ToolCatalog.renameItemName, ["at": path(copy), "new_name": "renamed"])
        let removed = await space.call(ToolCatalog.removeItemName, ["path": path(space.writable.appendingPathComponent("renamed")), "confirm": true])
        #expect(!renamed.isError && !removed.isError, "\(renamed.text) \(removed.text)")
        try expectUntouched()

        let replacement = try space.file("replacement.txt", "other")
        let replaced = await space.call(ToolCatalog.replaceItemName, ["at": path(alias), "withItemAt": path(replacement), "confirm": true])
        #expect(!replaced.isError && replaced.notices == actedNotice(alias), "\(replaced.text)")
        #expect(try text(original) == "needle")
        #expect(try text(alias) == "other")
    }

    @Test("An item is never replaced by an alias of itself or of something inside it")
    func replacingWithAnAliasOfItself() async throws {
        let bytes = try Data(contentsOf: alias)
        for (at, replacement) in [(original, alias), (originals, alias), (originals, folderAlias)] {
            let result = await space.call(
                ToolCatalog.replaceItemName,
                ["at": path(at), "withItemAt": path(replacement), "expected_name": .string(at.lastPathComponent), "confirm": true])
            #expect(result.isError && result.text.contains("content would be lost"), "\(result.text)")
        }
        #expect(try Data(contentsOf: alias) == bytes)
        #expect(FinderAlias.isAlias(folderAlias.path))
        try expectUntouched()
    }

    @Test("Changing the original by its own path leaves the alias an alias")
    func originalIsNotTheAlias() async throws {
        let bytes = try Data(contentsOf: alias)
        let written = await space.call(ToolCatalog.writeName, ["path": path(original), "contents": "new", "overwrite": true])
        #expect(!written.isError && written.notices.isEmpty)
        #expect(try Data(contentsOf: alias) == bytes)
    }

    @Test("An alias that leads outside the folders, or nowhere, is never followed and never names its original")
    func unreachableOriginals() async throws {
        let secret = try space.file("secret.txt", in: space.outside, "needle")
        let leading = space.writable.appendingPathComponent("leading")
        try makeAlias(leading, to: secret)
        let gone = try space.file("gone.txt")
        let dangling = space.writable.appendingPathComponent("dangling")
        try makeAlias(dangling, to: gone)
        try FileManager.default.removeItem(at: gone)

        for (item, sentence) in [(leading, "cannot read"), (dangling, "cannot be found")] {
            for (name, arguments): (String, [String: Value]) in [
                (ToolCatalog.readTextName, ["path": path(item)]),
                (ToolCatalog.writeName, ["path": path(item), "contents": "x", "overwrite": true]),
                (ToolCatalog.resolveAliasName, ["path": path(item)]),
            ] {
                let result = await space.call(name, arguments)
                #expect(result.isError, "\(name): \(result.text)")
                #expect(!result.text.contains("secret.txt") && !result.text.contains(space.outside.path), "\(name)")
                if name != ToolCatalog.resolveAliasName || item == dangling {
                    #expect(result.text.contains(sentence), "\(name): \(result.text)")
                }
            }
        }
        let listed = await space.call(ToolCatalog.contentsOfDirectoryName, ["path": path(space.writable), "keys": ["name"]])
        let rows = Dictionary(uniqueKeysWithValues: listed.rows.map { ($0["name"] as? String ?? "", $0) })
        #expect(rows["leading"]?["aliasProblem"] as? String == "originalNotReadable")
        #expect(rows["dangling"]?["aliasProblem"] as? String == "originalNotFound")
        #expect(rows["note alias"]?["aliasOf"] != nil)
        #expect(rows["originals"]?["aliasOf"] == nil && rows["originals"]?["aliasProblem"] == nil)
        #expect(!listed.text.contains(space.outside.path))

        let found = await space.call(ToolCatalog.grepName, ["path": path(space.writable), "pattern": "needle"])
        #expect(found.rows.compactMap { $0["name"] as? String } == ["note.txt"])
        #expect(found.notices.contains("4 Finder aliases were not searched"), "\(found.notices)")
    }
}
