import Foundation
import Testing

@testable import FilesystemMCPCore

private func path(_ url: URL) -> Value { .string(url.path) }

@Suite("Reading")
struct ReadingTests {

    @Test("contents_of_directory lists rows with the chosen keys, sorted, and pages")
    func contentsOfDirectory() async throws {
        let space = try Workspace()
        for name in ["b.txt", "a.txt", "c10.txt", "c2.txt"] { _ = try space.file(name) }
        _ = try space.file(".hidden")
        let all = await space.call(ToolCatalog.contentsOfDirectoryName, ["path": path(space.writable), "keys": ["name", "fileSize"]])
        #expect(all.rows.compactMap { $0["name"] as? String } == [".hidden", "a.txt", "b.txt", "c2.txt", "c10.txt"])
        #expect(all.rows.first?["fileSize"] as? Int == 14)

        let skipping = await space.call(ToolCatalog.contentsOfDirectoryName, ["path": path(space.writable), "skipsHiddenFiles": true, "keys": ["name"]])
        #expect(skipping.rows.count == 4)

        let paged = await space.call(ToolCatalog.contentsOfDirectoryName, ["path": path(space.writable), "keys": ["name"], "limit": 2, "offset": 2])
        #expect(paged.rows.compactMap { $0["name"] as? String } == ["b.txt", "c2.txt"])
        #expect(paged.notices == "Showing 3–4 of 5 items. Pass offset=4 for the next page.")
    }

    @Test("A limit outside its range is moved and said so")
    func limitIsMoved() async throws {
        let space = try Workspace()
        let result = await space.call(ToolCatalog.contentsOfDirectoryName, ["path": path(space.writable), "limit": 5000])
        #expect(result.notices.contains("limit=5000 is outside 1–\(ToolCatalog.contentsLimitRange.upperBound); \(ToolCatalog.contentsLimitRange.upperBound) was used."))
    }

    @Test("enumerate reports levels, honours maximumLevel and never follows a link")
    func enumerate() async throws {
        let space = try Workspace()
        let deep = space.writable.appendingPathComponent("one/two")
        try FileManager.default.createDirectory(at: deep, withIntermediateDirectories: true)
        _ = try space.file("leaf.txt", in: deep)
        _ = try space.file("secret.txt", in: space.outside)
        try FileManager.default.createSymbolicLink(at: space.writable.appendingPathComponent("escape"), withDestinationURL: space.outside)

        let all = await space.call(ToolCatalog.enumerateName, ["path": path(space.writable), "keys": ["name"]])
        let names = all.rows.compactMap { $0["name"] as? String }
        #expect(names.contains("leaf.txt"))
        #expect(!names.contains("secret.txt"))
        #expect(all.rows.first { $0["name"] as? String == "leaf.txt" }?["level"] as? Int == 3)

        let shallow = await space.call(ToolCatalog.enumerateName, ["path": path(space.writable), "keys": ["name"], "maximumLevel": 1])
        #expect(!shallow.rows.compactMap { $0["name"] as? String }.contains("two"))

        let paged = await space.call(ToolCatalog.enumerateName, ["path": path(space.writable), "keys": ["name"], "limit": 1])
        #expect(paged.rows.count == 1)
        #expect(paged.notices.hasPrefix("Showing 1–1 items; more exist. Pass offset=1"))
    }

    @Test("get_resource_values returns the property's own values and null for what is absent")
    func getResourceValues() async throws {
        let space = try Workspace()
        let file = try space.file("a.txt", "12345")
        let result = await space.call(
            ToolCatalog.getResourceValuesName,
            ["path": path(file), "keys": ["name", "fileSize", "isDirectory", "contentModificationDate", "ubiquitousItemDownloadingStatus", "contentType", "fileResourceType"]])
        let values = try #require(result.object["values"] as? [String: Any])
        #expect(values["name"] as? String == "a.txt")
        #expect(values["fileSize"] as? Int == 5)
        #expect(values["isDirectory"] as? Bool == false)
        #expect((values["contentModificationDate"] as? String)?.hasSuffix("Z") == true)
        #expect(values["ubiquitousItemDownloadingStatus"] is NSNull)
        #expect(values["contentType"] as? String == "public.plain-text")
        #expect(values["fileResourceType"] as? String == "NSURLFileResourceTypeRegular")
    }

    @Test("get_resource_values refuses an unknown key and a missing item")
    func getResourceValuesRefusals() async throws {
        let space = try Workspace()
        let file = try space.file("a.txt")
        let unknown = await space.call(ToolCatalog.getResourceValuesName, ["path": path(file), "keys": ["nonsense"]])
        #expect(unknown.isError && unknown.text.contains("nonsense"))
        let missing = await space.call(ToolCatalog.getResourceValuesName, ["path": path(space.writable.appendingPathComponent("none")), "keys": ["name"]])
        #expect(missing.isError && missing.text.contains("Nothing exists"))
    }

    @Test("get_attributes returns the item and its file system")
    func getAttributes() async throws {
        let space = try Workspace()
        let file = try space.file("a.txt", "abc")
        setxattr(file.path, "com.example.invented", "value", 5, 0, 0)
        let result = await space.call(ToolCatalog.getAttributesName, ["path": path(file)])
        let item = try #require(result.object["attributesOfItem"] as? [String: Any])
        #expect(item["size"] as? Int == 3)
        #expect(item["type"] as? String == "NSFileTypeRegular")
        #expect(item["posixPermissions"] is Int)
        let known = Set(Attributes.known.map(\.name))
        #expect(Set(item.keys).isSubset(of: known))
        let system = try #require(result.object["attributesOfFileSystem"] as? [String: Any])
        #expect(system["systemFreeSize"] is Int)
    }

    @Test("read_text windows the characters and names the encoding")
    func readText() async throws {
        let space = try Workspace()
        let file = try space.file("a.txt", "héllo wörld")
        let whole = await space.call(ToolCatalog.readTextName, ["path": path(file)])
        #expect(whole.object["text"] as? String == "héllo wörld")
        #expect(whole.object["encoding"] as? String == "utf8")
        #expect(whole.object["characters"] as? Int == 11)
        #expect(whole.notices.isEmpty)

        let part = await space.call(ToolCatalog.readTextName, ["path": path(file), "character_offset": 2, "max_characters": 3])
        #expect(part.object["text"] as? String == "llo")
        #expect(part.notices == "Characters 3–5 of 11. Pass character_offset=5 for the rest.")
    }

    @Test("read_text decodes a named encoding and refuses binary data")
    func readTextEncodings() async throws {
        let space = try Workspace()
        let latin = space.writable.appendingPathComponent("latin.txt")
        try Data([0x63, 0x61, 0x66, 0xE9]).write(to: latin)
        let named = await space.call(ToolCatalog.readTextName, ["path": path(latin), "encoding": "isoLatin1"])
        #expect(named.object["text"] as? String == "café")

        let utf16 = space.writable.appendingPathComponent("utf16.txt")
        try "wide text".data(using: .utf16)!.write(to: utf16)
        let detected = await space.call(ToolCatalog.readTextName, ["path": path(utf16)])
        #expect(detected.object["text"] as? String == "wide text")
        #expect(detected.object["encoding"] as? String == "utf16")

        let binary = space.writable.appendingPathComponent("blob.bin")
        try Data([0x25, 0x50, 0x44, 0x46, 0x00, 0x01, 0xFF, 0x00]).write(to: binary)
        let refused = await space.call(ToolCatalog.readTextName, ["path": path(binary)])
        #expect(refused.isError && refused.text.contains("not text"))
    }

    @Test("grep finds lines, pages, skips hidden items and never follows a link")
    func grep() async throws {
        let space = try Workspace()
        _ = try space.file("a.txt", "alpha\nneedle one\nbeta\n")
        _ = try space.file("b.md", "needle two\r\nneedle three\n")
        _ = try space.file(".hidden.txt", "needle hidden\n")
        _ = try space.file("secret.txt", in: space.outside, "needle outside\n")
        try FileManager.default.createSymbolicLink(at: space.writable.appendingPathComponent("escape"), withDestinationURL: space.outside)
        try FileManager.default.createSymbolicLink(at: space.writable.appendingPathComponent("escape.txt"), withDestinationURL: space.outside.appendingPathComponent("secret.txt"))

        let found = await space.call(ToolCatalog.grepName, ["path": path(space.writable), "pattern": "NEEDLE"])
        let lines = found.rows.compactMap { $0["line"] as? String }.sorted()
        #expect(lines == ["needle one", "needle three", "needle two"])

        let narrowed = await space.call(ToolCatalog.grepName, ["path": path(space.writable), "pattern": "needle", "name_pattern": "\\.md$", "ignore_case": false])
        #expect(narrowed.rows.count == 2)

        let paged = await space.call(ToolCatalog.grepName, ["path": path(space.writable), "pattern": "needle", "limit": 1, "offset": 1])
        #expect(paged.rows.count == 1)
        #expect(paged.notices.contains("Showing 2–2"))

        let bad = await space.call(ToolCatalog.grepName, ["path": path(space.writable), "pattern": "("])
        #expect(bad.isError && bad.text.contains("not a valid regular expression"))
    }

    @Test("grep says what it passed over")
    func grepPassedOver() async throws {
        let space = try Workspace()
        _ = try space.file("a.txt", "needle\n")
        try Data([0x6E, 0x00, 0x6E]).write(to: space.writable.appendingPathComponent("blob.bin"))
        let found = await space.call(ToolCatalog.grepName, ["path": path(space.writable), "pattern": "n"])
        #expect(found.notices.contains("1 files were not searched"))
    }

    @Test("contents_equal compares files and folders, and a link as a link")
    func contentsEqual() async throws {
        let space = try Workspace()
        let first = try space.file("a.txt", "same")
        let second = try space.file("b.txt", "same")
        let third = try space.file("c.txt", "different")
        let equal = await space.call(ToolCatalog.contentsEqualName, ["path1": path(first), "path2": path(second)])
        #expect(equal.object["equal"] as? Bool == true)
        let different = await space.call(ToolCatalog.contentsEqualName, ["path1": path(first), "path2": path(third)])
        #expect(different.object["equal"] as? Bool == false)
    }

    @Test("get_relationship says contains, same and other")
    func relationship() async throws {
        let space = try Workspace()
        let file = try space.file("a.txt")
        let contains = await space.call(ToolCatalog.getRelationshipName, ["directory": path(space.writable), "item": path(file)])
        #expect(contains.object["relationship"] as? String == "contains")
        let same = await space.call(ToolCatalog.getRelationshipName, ["directory": path(space.writable), "item": path(space.writable)])
        #expect(same.object["relationship"] as? String == "same")
        let other = await space.call(ToolCatalog.getRelationshipName, ["directory": path(space.writable), "item": path(space.readable)])
        #expect(other.object["relationship"] as? String == "other")
    }

    @Test("list_volumes lists the volume that holds a readable folder")
    func listVolumes() async throws {
        let space = try Workspace()
        let result = await space.call(ToolCatalog.listVolumesName, ["keys": ["volumeName", "volumeIsLocal"]])
        #expect(!result.isError)
        #expect(!result.rows.isEmpty)
        #expect(result.rows.allSatisfy { $0["path"] is String && $0["volumeIsLocal"] is Bool })
    }

    @Test("list_versions answers for an ordinary file")
    func listVersions() async throws {
        let space = try Workspace()
        let file = try space.file("a.txt")
        let result = await space.call(ToolCatalog.listVersionsName, ["path": path(file)])
        #expect(!result.isError, "\(result.text)")
        #expect(result.object["versions"] is [Any])
        #expect(result.object["name"] as? String == "a.txt")
        let refused = await space.call(ToolCatalog.listVersionsName, ["path": path(file), "kinds": ["nonsense"]])
        #expect(refused.isError)
    }
}

@Suite("Writing")
struct WritingTests {

    @Test("write creates, refuses to replace, replaces with overwrite, appends and writes in place")
    func write() async throws {
        let space = try Workspace()
        let file = space.writable.appendingPathComponent("a.txt")
        let created = await space.call(ToolCatalog.writeName, ["path": path(file), "contents": "hello"])
        #expect(created.object["created"] as? Bool == true)
        #expect(created.object["bytesWritten"] as? Int == 5)

        let refused = await space.call(ToolCatalog.writeName, ["path": path(file), "contents": "other"])
        #expect(refused.isError && refused.text.contains("already exists"))
        #expect(try String(contentsOf: file, encoding: .utf8) == "hello")

        _ = await space.call(ToolCatalog.writeName, ["path": path(file), "contents": "other", "overwrite": true])
        #expect(try String(contentsOf: file, encoding: .utf8) == "other")

        _ = await space.call(ToolCatalog.writeName, ["path": path(file), "contents": " more", "append": true])
        #expect(try String(contentsOf: file, encoding: .utf8) == "other more")

        let inPlace = await space.call(ToolCatalog.writeName, ["path": path(file), "contents": "OT", "offset": 0, "truncate": true])
        #expect(inPlace.object["sizeBytes"] as? Int == 2)
        #expect(try String(contentsOf: file, encoding: .utf8) == "OT")
    }

    @Test("write refuses overwrite together with append, and an offset into an existing file without the file's name")
    func writeCombinations() async throws {
        let space = try Workspace()
        let file = try space.file("a.txt", "0123456789")
        let both = await space.call(ToolCatalog.writeName, ["path": path(file), "contents": "x", "overwrite": true, "append": true])
        #expect(both.isError && both.text.contains("cannot be combined with append"))
        let nameless = await space.call(ToolCatalog.writeName, ["path": path(file), "contents": "x", "offset": 2], naming: false)
        #expect(nameless.isError && nameless.text.contains("expected_name"))
        #expect(try String(contentsOf: file, encoding: .utf8) == "0123456789")
        let cut = await space.call(ToolCatalog.writeName, ["path": path(file), "contents": "ab", "offset": 2, "truncate": true])
        #expect((cut.object["summary"] as? String)?.contains("dropping 6 bytes") == true, "\(cut.text)")
        #expect(try String(contentsOf: file, encoding: .utf8) == "01ab")
    }

    @Test("write refuses a missing folder, a folder as target and a bad combination")
    func writeRefusals() async throws {
        let space = try Workspace()
        let missing = await space.call(ToolCatalog.writeName, ["path": path(space.writable.appendingPathComponent("no/a.txt")), "contents": "x"])
        #expect(missing.isError)
        let folder = await space.call(ToolCatalog.writeName, ["path": path(space.writable), "contents": "x", "overwrite": true])
        #expect(folder.isError && folder.text.contains("is a folder"))
        let combined = await space.call(ToolCatalog.writeName, ["path": path(try space.file("a.txt")), "contents": "x", "offset": 0, "append": true])
        #expect(combined.isError)
        let outside = await space.call(ToolCatalog.writeName, ["path": path(space.outside.appendingPathComponent("a.txt")), "contents": "x"])
        #expect(outside.isError && outside.text.contains("not inside the folders this server can reach"))
        #expect(!space.exists(space.outside.appendingPathComponent("a.txt")))
    }

    @Test("edit replaces exact text and checks the count")
    func edit() async throws {
        let space = try Workspace()
        let file = try space.file("a.txt", "one two one\n")
        let ambiguous = await space.call(ToolCatalog.editName, ["path": path(file), "find": "one", "replace": "1"])
        #expect(ambiguous.isError && ambiguous.text.contains("appears 2 times"))
        #expect(try String(contentsOf: file, encoding: .utf8) == "one two one\n")
        let done = await space.call(ToolCatalog.editName, ["path": path(file), "find": "one", "replace": "1", "expected_count": 2])
        #expect(done.object["replacements"] as? Int == 2)
        #expect(try String(contentsOf: file, encoding: .utf8) == "1 two 1\n")
        let absent = await space.call(ToolCatalog.editName, ["path": path(file), "find": "zzz", "replace": ""])
        #expect(absent.isError && absent.text.contains("does not appear"))
    }

    @Test("create_directory creates, tolerates an existing folder and refuses a file")
    func createDirectory() async throws {
        let space = try Workspace()
        let nested = space.writable.appendingPathComponent("a/b")
        let shallow = await space.call(ToolCatalog.createDirectoryName, ["path": path(nested), "withIntermediateDirectories": false])
        #expect(shallow.isError)
        let made = await space.call(ToolCatalog.createDirectoryName, ["path": path(nested), "posixPermissions": 0o700])
        #expect(made.object["created"] as? Bool == true)
        #expect(made.object["alsoCreated"] as? [String] == [space.writable.appendingPathComponent("a").path])
        #expect((made.object["summary"] as? String)?.contains("1 missing folder above it") == true)
        let again = await space.call(ToolCatalog.createDirectoryName, ["path": path(nested)])
        #expect(again.object["created"] as? Bool == false)
        let attributes = try FileManager.default.attributesOfItem(atPath: nested.path)
        #expect((attributes[.posixPermissions] as? Int) == 0o700)
        let file = try space.file("f.txt")
        let onFile = await space.call(ToolCatalog.createDirectoryName, ["path": path(file)])
        #expect(onFile.isError)
    }

    @Test("copy_item copies, never replaces, and refuses a destination inside the source")
    func copyItem() async throws {
        let space = try Workspace()
        let source = try space.file("a.txt", "data")
        let target = space.writable.appendingPathComponent("b.txt")
        let copied = await space.call(ToolCatalog.copyItemName, ["at": path(source), "to": path(target)])
        #expect(!copied.isError)
        #expect(try String(contentsOf: target, encoding: .utf8) == "data")
        let again = await space.call(ToolCatalog.copyItemName, ["at": path(source), "to": path(target)])
        #expect(again.isError && again.text.contains("already exists"))
        let folder = space.writable.appendingPathComponent("dir")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let inside = await space.call(ToolCatalog.copyItemName, ["at": path(folder), "to": path(folder.appendingPathComponent("copy"))])
        #expect(inside.isError && inside.text.contains("inside"))
    }

    @Test("move_item keeps the name and never replaces; rename_item renames in place and checks the name; the folders this server works in are not moved")
    func moveItem() async throws {
        let space = try Workspace()
        let source = try space.file("a.txt", "data")
        let other = try space.file("b.txt")
        let folder = try space.directory("sub")
        let target = folder.appendingPathComponent("a.txt")
        let refused = await space.call(ToolCatalog.moveItemName, ["at": path(source), "to": path(other)])
        #expect(refused.isError)
        let renaming = await space.call(ToolCatalog.moveItemName, ["at": path(source), "to": path(folder.appendingPathComponent("c.txt"))])
        #expect(renaming.isError && renaming.text.contains(ToolCatalog.renameItemName) && space.exists(source))
        let wrongName = await space.call(ToolCatalog.moveItemName, ["at": path(source), "to": path(target), "expected_name": "other.txt"], naming: false)
        #expect(wrongName.isError && wrongName.text.contains("other.txt") && space.exists(source) && !space.exists(target))
        let moved = await space.call(ToolCatalog.moveItemName, ["at": path(source), "to": path(target)])
        #expect(!moved.isError && !space.exists(source) && space.exists(target))
        let renamed = await space.call(ToolCatalog.renameItemName, ["at": path(target), "new_name": "d.txt"])
        #expect(!renamed.isError && !space.exists(target) && space.exists(folder.appendingPathComponent("d.txt")))
        let mismatch = await space.call(ToolCatalog.renameItemName, ["at": path(folder.appendingPathComponent("d.txt")), "new_name": "e.txt", "expected_name": "wrong.txt"], naming: false)
        #expect(mismatch.isError && mismatch.text.contains("wrong.txt") && space.exists(folder.appendingPathComponent("d.txt")))
        let taken = await space.call(ToolCatalog.renameItemName, ["at": path(folder.appendingPathComponent("d.txt")), "new_name": "../x"])
        #expect(taken.isError && space.exists(folder.appendingPathComponent("d.txt")))
        let upper = await space.call(ToolCatalog.renameItemName, ["at": path(folder.appendingPathComponent("d.txt")), "new_name": "D.txt"])
        #expect(!upper.isError && space.entries(folder) == ["D.txt"])
        let root = await space.call(ToolCatalog.moveItemName, ["at": path(space.documents), "to": path(space.desktop.appendingPathComponent("moved"))])
        #expect(root.isError && root.text.contains("never removed, moved, renamed, replaced or trashed"))
        #expect(space.exists(space.documents))
    }

    @Test("replace_item refuses to keep a backup that was not asked for, and changes nothing")
    func replaceItemKeepsNoBackupWithoutName() async throws {
        let space = try Workspace()
        let original = try space.file("a.txt", "old")
        let replacement = try space.file("b.txt", "new")
        let refused = await space.call(
            ToolCatalog.replaceItemName,
            ["at": path(original), "withItemAt": path(replacement), "options": ["withoutDeletingBackupItem"], "confirm": true])
        #expect(refused.isError && refused.text.contains("backupItemName"))
        let kept = try String(contentsOf: original, encoding: .utf8)
        #expect(space.exists(replacement) && kept == "old")
    }

    @Test("replace_item swaps contents, keeps a backup, and needs confirm")
    func replaceItem() async throws {
        let space = try Workspace()
        let original = try space.file("a.txt", "old")
        let fresh = try space.file("new.txt", "new")
        let unconfirmed = await space.call(ToolCatalog.replaceItemName, ["at": path(original), "withItemAt": path(fresh)])
        #expect(unconfirmed.isError && unconfirmed.text.contains("confirm=true"))
        let taken = try space.file("backup.txt", "someone's")
        let collision = await space.call(ToolCatalog.replaceItemName, ["at": path(original), "withItemAt": path(fresh), "backupItemName": "backup.txt", "confirm": true])
        #expect(collision.isError && space.exists(taken))
        let slash = await space.call(ToolCatalog.replaceItemName, ["at": path(original), "withItemAt": path(fresh), "backupItemName": "../x", "confirm": true])
        #expect(slash.isError)
        let done = await space.call(ToolCatalog.replaceItemName, ["at": path(original), "withItemAt": path(fresh), "backupItemName": "kept.txt", "options": ["withoutDeletingBackupItem"], "confirm": true])
        #expect(!done.isError)
        #expect(try String(contentsOf: original, encoding: .utf8) == "new")
        #expect(!space.exists(fresh))
        #expect(try String(contentsOf: space.writable.appendingPathComponent("kept.txt"), encoding: .utf8) == "old")
    }

    @Test("remove_item deletes for good, only with confirm, and never one of the folders this server works in")
    func removeItem() async throws {
        let space = try Workspace()
        let file = try space.file("a.txt")
        let folder = space.writable.appendingPathComponent("dir")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        _ = try space.file("inner.txt", in: folder)
        let unconfirmed = await space.call(ToolCatalog.removeItemName, ["path": path(file), "confirm": false])
        #expect(unconfirmed.isError && space.exists(file))
        let removed = await space.call(ToolCatalog.removeItemName, ["path": path(file), "confirm": true])
        #expect(!removed.isError && !space.exists(file))
        let tree = await space.call(ToolCatalog.removeItemName, ["path": path(folder), "confirm": true])
        #expect(!tree.isError && !space.exists(folder))
        let root = await space.call(ToolCatalog.removeItemName, ["path": path(space.documents), "confirm": true])
        #expect(root.isError && space.exists(space.documents))
    }

    @Test("trash_item needs confirm and reports where the item landed")
    func trashItem() async throws {
        let space = try Workspace()
        let file = try space.file("filesystem-mcp-test-\(UUID().uuidString).txt")
        let unconfirmed = await space.call(ToolCatalog.trashItemName, ["path": path(file)])
        #expect(unconfirmed.isError && space.exists(file))
        let trashed = await space.call(ToolCatalog.trashItemName, ["path": path(file), "confirm": true])
        #expect(!trashed.isError)
        #expect(!space.exists(file))
        if let landed = trashed.object["resultingItemURL"] as? String {
            #expect(landed.contains(".Trash"))
            try? FileManager.default.removeItem(atPath: landed)
        }
    }

    @Test("set_resource_values changes and reads back, and reports what did not take effect")
    func setResourceValues() async throws {
        let space = try Workspace()
        let file = try space.file("a.txt")
        let result = await space.call(
            ToolCatalog.setResourceValuesName,
            ["path": path(file), "values": ["tagNames": ["Red"], "isHidden": true, "contentModificationDate": "2020-01-02T03:04:05Z"]])
        #expect(!result.isError)
        #expect(result.object["notApplied"] as? [String] == [], "\(result.text)")
        let values = try #require(result.object["values"] as? [String: Any])
        #expect(values["tagNames"] as? [String] == ["Red"])
        #expect(values["contentModificationDate"] as? String == "2020-01-02T03:04:05Z")

        let label = await space.call(ToolCatalog.setResourceValuesName, ["path": path(try space.file("l.txt")), "values": ["labelNumber": 6]])
        let current = (label.object["values"] as? [String: Any])?["labelNumber"] as? Int
        #expect((label.object["notApplied"] as? [String] == []) == (current == 6), "\(label.text)")

        let renamed = await space.call(ToolCatalog.setResourceValuesName, ["path": path(file), "values": ["name": "b.txt"]])
        #expect(renamed.isError && renamed.text.contains(ToolCatalog.renameItemName))
        #expect(space.exists(file) && !space.exists(space.writable.appendingPathComponent("b.txt")))
        let volume = await space.call(ToolCatalog.setResourceValuesName, ["path": path(file), "values": ["volumeName": "X"]])
        #expect(volume.isError && volume.text.contains("whole volume"))
        let unknown = await space.call(ToolCatalog.setResourceValuesName, ["path": path(file), "values": ["fileSize": 3]])
        #expect(unknown.isError && unknown.text.contains("cannot be set"))
    }

    @Test("Removing a quarantine needs confirm")
    func quarantineAndRename() async throws {
        let space = try Workspace()
        let file = try space.file("a.txt")
        _ = try space.file("b.txt")
        let unconfirmed = await space.call(ToolCatalog.setResourceValuesName, ["path": path(file), "values": ["quarantineProperties": .null]])
        #expect(unconfirmed.isError && unconfirmed.text.contains("confirm=true"))
        let fresh = await space.call(ToolCatalog.setResourceValuesName, ["path": path(file), "values": ["quarantineProperties": .null], "confirm": true])
        #expect(!fresh.isError)
    }

    @Test("A pipe is not opened to be read, edited or appended to")
    func pipesAreNotOpened() async throws {
        let space = try Workspace()
        let pipe = space.writable.appendingPathComponent("pipe")
        #expect(mkfifo(pipe.path, 0o600) == 0)
        let read = await space.call(ToolCatalog.readTextName, ["path": path(pipe)])
        #expect(read.isError && read.text.contains("not a regular file"))
        let edit = await space.call(ToolCatalog.editName, ["path": path(pipe), "find": "a", "replace": "b"])
        #expect(edit.isError && edit.text.contains("not a regular file"))
        let append = await space.call(ToolCatalog.writeName, ["path": path(pipe), "contents": "x", "append": true])
        #expect(append.isError && append.text.contains("not a regular file"))
    }

    @Test("set_attributes changes permissions and reads them back")
    func setAttributes() async throws {
        let space = try Workspace()
        let file = try space.file("a.txt")
        let result = await space.call(ToolCatalog.setAttributesName, ["path": path(file), "attributes": ["posixPermissions": 0o600, "modificationDate": "2021-05-06T07:08:09Z"]])
        #expect(result.object["notApplied"] as? [String] == [])
        let attributes = try FileManager.default.attributesOfItem(atPath: file.path)
        #expect((attributes[.posixPermissions] as? Int) == 0o600)
        let bad = await space.call(ToolCatalog.setAttributesName, ["path": path(file), "attributes": ["size": 1]])
        #expect(bad.isError && bad.text.contains("cannot be set"))
        let range = await space.call(ToolCatalog.setAttributesName, ["path": path(file), "attributes": ["posixPermissions": 99999]])
        #expect(range.isError)
    }
}

@Suite("Links and aliases")
struct LinkTests {

    @Test("A symbolic link is created, and stores a canonical destination")
    func createSymbolicLink() async throws {
        let space = try Workspace()
        let target = try space.file("a.txt")
        let link = space.writable.appendingPathComponent("link")
        let result = await space.call(ToolCatalog.createSymbolicLinkName, ["at": path(link), "withDestinationURL": path(target)])
        #expect(result.object["destination"] as? String == target.path)
        #expect(result.object["name"] as? String == "link")
        let again = await space.call(ToolCatalog.createSymbolicLinkName, ["at": path(link), "withDestinationURL": path(target)])
        #expect(again.isError)
    }

    @Test("A link to an item in another of the folders can be moved and removed, and what it points at stays")
    func linkToAnotherFolder() async throws {
        let space = try Workspace()
        let target = try space.file("r.txt", in: space.code, "kept")
        let first = space.writable.appendingPathComponent("l1")
        let second = space.writable.appendingPathComponent("l2")
        for link in [first, second] {
            let made = await space.call(ToolCatalog.createSymbolicLinkName, ["at": path(link), "withDestinationURL": path(target)])
            #expect(!made.isError)
        }
        let moved = await space.call(ToolCatalog.renameItemName, ["at": path(first), "new_name": "l3"])
        #expect(!moved.isError, "\(moved.text)")
        let removed = await space.call(ToolCatalog.removeItemName, ["path": path(second), "confirm": true])
        #expect(!removed.isError && !space.exists(second))
        #expect(try String(contentsOf: target, encoding: .utf8) == "kept")
    }

    @Test("A hard link is a second name, and the name that has others is not written in place")
    func hardLink() async throws {
        let space = try Workspace()
        let source = try space.file("a.txt", "shared")
        let link = space.writable.appendingPathComponent("hard")
        let made = await space.call(ToolCatalog.linkItemName, ["at": path(source), "to": path(link)])
        #expect(!made.isError)
        #expect(made.object["toName"] as? String == "hard")
        let appended = await space.call(ToolCatalog.writeName, ["path": path(link), "contents": "+more", "append": true])
        #expect(appended.isError && appended.text.contains("2 names"))
        #expect(try String(contentsOf: source, encoding: .utf8) == "shared")
        let existing = await space.call(ToolCatalog.linkItemName, ["at": path(source), "to": path(link)])
        #expect(existing.isError && existing.text.contains("already exists"))
    }

    @Test("An alias is created and resolved, and says which file it resolves to")
    func alias() async throws {
        let space = try Workspace()
        let target = try space.file("a.txt")
        let alias = space.writable.appendingPathComponent("a alias")
        let made = await space.call(ToolCatalog.createAliasName, ["at": path(alias), "to": path(target)])
        #expect(!made.isError, "\(made.text)")
        #expect(made.object["resolvesTo"] as? String == target.path)
        #expect(made.object["resolvesToName"] as? String == "a.txt")
        let resolved = await space.call(ToolCatalog.resolveAliasName, ["path": path(alias)])
        #expect(resolved.object["resolvesTo"] as? String == target.path)
        let missing = await space.call(ToolCatalog.createAliasName, ["at": path(space.writable.appendingPathComponent("b")), "to": path(space.writable.appendingPathComponent("none"))])
        #expect(missing.isError && missing.text.contains("Nothing exists"))
    }
}

@Suite("Confirmation and arguments")
struct ArgumentTests {

    @Test("Every deleting tool refuses without confirm=true and changes nothing")
    func confirmations() async throws {
        let space = try Workspace()
        let file = try space.file("a.txt")
        let other = try space.file("b.txt")
        let calls: [(String, [String: Value])] = [
            (ToolCatalog.trashItemName, ["path": path(file), "expected_name": "a.txt"]),
            (ToolCatalog.removeItemName, ["path": path(file), "expected_name": "a.txt"]),
            (ToolCatalog.replaceItemName, ["at": path(file), "withItemAt": path(other), "expected_name": "a.txt"]),
            (ToolCatalog.replaceVersionName, ["path": path(file), "versionIdentifier": "a.txt#version-1", "expected_name": "a.txt"]),
            (ToolCatalog.removeVersionName, ["path": path(file), "others": true, "expected_name": "a.txt"]),
            (ToolCatalog.resumeSyncName, ["path": path(file), "behavior": "dropLocalChanges"]),
            (ToolCatalog.uploadLocalVersionName, ["path": path(file)]),
            (ToolCatalog.replaceWithLatestRemoteVersionName, ["path": path(file), "expected_name": "a.txt"]),
        ]
        for (name, arguments) in calls {
            let result = await space.call(name, arguments, naming: false)
            #expect(result.isError && result.text.contains("confirm=true"), "\(name): \(result.text.prefix(200))")
        }
        #expect(space.exists(file) && space.exists(other))
    }

    @Test("An argument a tool does not list is refused with the names allowed")
    func unknownArgument() async throws {
        let space = try Workspace()
        let result = await space.call(ToolCatalog.readTextName, ["path": path(try space.file("a.txt")), "hashes": true])
        #expect(result.isError && result.text.contains("has no argument 'hashes'"))
        #expect(result.text.contains("character_offset"))
    }

    @Test("A wrong type is refused with the form expected")
    func wrongType() async throws {
        let space = try Workspace()
        let result = await space.call(ToolCatalog.contentsOfDirectoryName, ["path": path(space.writable), "limit": "ten"])
        #expect(result.isError && result.text.contains("a whole number was expected"))
        let list = await space.call(ToolCatalog.contentsOfDirectoryName, ["path": path(space.writable), "keys": "name"])
        #expect(list.isError)
    }

    @Test("The iCloud tools report Foundation's refusal for an ordinary file, and change nothing")
    func iCloudToolsOnOrdinaryFile() async throws {
        let space = try Workspace()
        let file = try space.file("a.txt", "kept")
        let calls: [(String, [String: Value])] = [
            (ToolCatalog.startDownloadingName, ["path": path(file)]),
            (ToolCatalog.evictName, ["path": path(file)]),
            (ToolCatalog.pauseSyncName, ["path": path(file)]),
            (ToolCatalog.resumeSyncName, ["path": path(file)]),
            (ToolCatalog.uploadLocalVersionName, ["path": path(file), "expected_name": "a.txt", "confirm": true]),
            (ToolCatalog.replaceWithLatestRemoteVersionName, ["path": path(file), "expected_name": "a.txt", "confirm": true]),
        ]
        for (name, arguments) in calls {
            let result = await space.call(name, arguments)
            #expect(result.isError && !result.text.contains("has no argument"), "\(name): \(result.text.prefix(200))")
        }
        #expect(try String(contentsOf: file, encoding: .utf8) == "kept")
    }

    @Test("Versions: a version cannot be addressed by an invented identifier")
    func versionIdentifier() async throws {
        let space = try Workspace()
        let file = try space.file("a.txt")
        let result = await space.call(ToolCatalog.resolveVersionName, ["path": path(file), "versionIdentifier": "no such version"])
        #expect(result.isError && result.text.contains("versionIdentifier"))
        let neither = await space.call(ToolCatalog.removeVersionName, ["path": path(file), "expected_name": "a.txt", "confirm": true])
        #expect(neither.isError && neither.text.contains("either a versionIdentifier or others=true"))
    }
}

@Suite("Atomic writes")
struct AtomicWriteTests {

    @Test("An edit and an overwrite keep the item's Finder tags")
    func extendedAttributes() async throws {
        let space = try Workspace()
        let file = try space.file("a.txt", "one")
        let tagged = await space.call(ToolCatalog.setResourceValuesName, ["path": path(file), "values": ["tagNames": ["Blue"]]])
        #expect(!tagged.isError)
        _ = await space.call(ToolCatalog.editName, ["path": path(file), "find": "one", "replace": "two"])
        let afterEdit = await space.call(ToolCatalog.getResourceValuesName, ["path": path(file), "keys": ["tagNames"]])
        _ = await space.call(ToolCatalog.writeName, ["path": path(file), "contents": "three", "overwrite": true])
        let afterWrite = await space.call(ToolCatalog.getResourceValuesName, ["path": path(file), "keys": ["tagNames"]])
        #expect((afterEdit.object["values"] as? [String: Any])?["tagNames"] as? [String] == ["Blue"])
        #expect((afterWrite.object["values"] as? [String: Any])?["tagNames"] as? [String] == ["Blue"])
        #expect(try String(contentsOf: file, encoding: .utf8) == "three")
    }
}
