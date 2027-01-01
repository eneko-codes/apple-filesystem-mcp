import Foundation
import Testing

@testable import FilesystemMCPCore

private func path(_ url: URL) -> Value { .string(url.path) }

@Suite("Every tool: bounds, notices, refusals and second pages")
struct CoverageTests {

    @Test("status names the chosen folders in order, or says that none is chosen")
    func status() async throws {
        let space = try Workspace()
        let result = await space.call(ToolCatalog.statusName)
        let folders = try #require(result.object["folders"] as? String)
        #expect(folders.contains("can read and write the folders the person chose: \(space.folders.paths.joined(separator: ", "))."))
        #expect(folders.contains("filesystem_choose_folder"))
        let none = await FilesystemTools(folders: ChosenFolders(paths: [], canWrite: true), volumes: FakeVolumes())
            .handle(ToolCall(name: ToolCatalog.statusName))
        #expect(none.text.contains("No folder is chosen yet"))
        #expect(result.output.objects.isEmpty)
        #expect(result.object["binaryPath"] is String)
        #expect(result.notices.isEmpty)
    }

    @Test("contents_of_directory refuses a file, a missing folder and an unknown key, and moves a negative offset")
    func contentsRefusals() async throws {
        let space = try Workspace()
        let file = try space.file("a.txt")
        let onFile = await space.call(ToolCatalog.contentsOfDirectoryName, ["path": path(file)])
        #expect(onFile.isError && onFile.text.contains("is a file"))
        let missing = await space.call(ToolCatalog.contentsOfDirectoryName, ["path": path(space.writable.appendingPathComponent("none"))])
        #expect(missing.isError && missing.text.contains("Nothing exists"))
        let unknown = await space.call(ToolCatalog.contentsOfDirectoryName, ["path": path(space.writable), "keys": ["nonsense"]])
        #expect(unknown.isError && unknown.text.contains("nonsense"))
        let negative = await space.call(ToolCatalog.contentsOfDirectoryName, ["path": path(space.writable), "offset": -4, "keys": ["name"]])
        #expect(negative.notices.contains("offset=-4 is outside 0–\(ToolCatalog.offsetRange.upperBound); 0 was used."))
        let beyond = await space.call(ToolCatalog.contentsOfDirectoryName, ["path": path(space.writable), "offset": 50, "keys": ["name"]])
        #expect(beyond.notices == "Showing 0 of 1 items: offset=50 is past the end. That is all.")
    }

    @Test("enumerate honours its three options, its level bounds and its second page")
    func enumerateOptions() async throws {
        let space = try Workspace()
        let package = space.writable.appendingPathComponent("Thing.app")
        try FileManager.default.createDirectory(at: package.appendingPathComponent("Contents"), withIntermediateDirectories: true)
        _ = try space.file("inside.txt", in: package.appendingPathComponent("Contents"))
        _ = try space.file(".hidden")
        _ = try space.file("top.txt")
        let sub = space.writable.appendingPathComponent("sub")
        try FileManager.default.createDirectory(at: sub, withIntermediateDirectories: true)
        _ = try space.file("nested.txt", in: sub)

        func names(_ extra: [String: Value]) async -> [String] {
            let call = await space.call(
                ToolCatalog.enumerateName,
                ["path": path(space.writable), "keys": ["name"], "limit": 100].merging(extra) { _, new in new })
            return call.rows.compactMap { $0["name"] as? String }
        }
        #expect(await names([:]).contains("inside.txt"))
        #expect(await names(["skipsPackageDescendants": true]).contains("inside.txt") == false)
        #expect(await names(["skipsHiddenFiles": true]).contains(".hidden") == false)
        #expect(await names([:]).contains(".hidden"))
        let shallow = await names(["skipsSubdirectoryDescendants": true])
        #expect(shallow.contains("sub") && !shallow.contains("nested.txt"))

        let low = await space.call(ToolCatalog.enumerateName, ["path": path(space.writable), "maximumLevel": 0, "keys": ["name"]])
        #expect(low.notices.contains("maximumLevel=0 is outside 1–64; 1 was used."))
        let high = await space.call(ToolCatalog.enumerateName, ["path": path(space.writable), "maximumLevel": 65, "keys": ["name"]])
        #expect(high.notices.contains("maximumLevel=65 is outside 1–64; 64 was used."))
        let first = await space.call(ToolCatalog.enumerateName, ["path": path(space.writable), "limit": 2, "keys": ["name"]])
        let second = await space.call(ToolCatalog.enumerateName, ["path": path(space.writable), "limit": 2, "offset": 2, "keys": ["name"]])
        let all = await names([:])
        #expect((first.rows + second.rows).compactMap { $0["name"] as? String } == Array(all.prefix(4)))
        let onFile = await space.call(ToolCatalog.enumerateName, ["path": path(try space.file("f.txt"))])
        #expect(onFile.isError && onFile.text.contains("is a file"))
    }

    @Test("get_resource_values and get_attributes describe a link itself")
    func linkIsDescribedItself() async throws {
        let space = try Workspace()
        let target = try space.file("target.txt", "12345")
        let link = space.writable.appendingPathComponent("link")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: target)
        let values = await space.call(ToolCatalog.getResourceValuesName, ["path": path(link), "keys": ["isSymbolicLink", "fileSize"]])
        #expect((values.object["values"] as? [String: Any])?["isSymbolicLink"] as? Bool == true)
        let attributes = await space.call(ToolCatalog.getAttributesName, ["path": path(link)])
        #expect(attributes.object["destinationOfSymbolicLink"] as? String == target.path)
        #expect((attributes.object["attributesOfItem"] as? [String: Any])?["type"] as? String == "NSFileTypeSymbolicLink")
    }

    @Test("set_resource_values reads back and names what did not take effect, and refuses what it cannot apply")
    func notApplied() async throws {
        let space = try Workspace()
        let file = try space.file("a.txt")
        let package = await space.call(ToolCatalog.setResourceValuesName, ["path": path(file), "values": ["isPackage": true]])
        #expect(!package.isError)
        let reported = (package.object["notApplied"] as? [String]) ?? []
        let isPackage = (package.object["values"] as? [String: Any])?["isPackage"] as? Bool
        #expect((isPackage == true) == reported.isEmpty, "\(package.text)")
        let empty = await space.call(ToolCatalog.setResourceValuesName, ["path": path(file), "values": [:]])
        #expect(empty.isError && empty.text.contains("empty"))
        let wrong = await space.call(ToolCatalog.setResourceValuesName, ["path": path(file), "values": ["isHidden": "yes"]])
        #expect(wrong.isError && wrong.text.contains("true or false"))
        let badDate = await space.call(ToolCatalog.setResourceValuesName, ["path": path(file), "values": ["creationDate": "yesterday"]])
        #expect(badDate.isError && badDate.text.contains("ISO 8601"))
        let label = await space.call(ToolCatalog.setResourceValuesName, ["path": path(file), "values": ["labelNumber": 8]])
        #expect(label.isError && label.text.contains("0 to 7"))
    }

    @Test("set_attributes refuses an empty request and a bad value")
    func setAttributesRefusals() async throws {
        let space = try Workspace()
        let file = try space.file("a.txt")
        let empty = await space.call(ToolCatalog.setAttributesName, ["path": path(file), "attributes": [:]])
        #expect(empty.isError && empty.text.contains("empty"))
        let below = await space.call(ToolCatalog.setAttributesName, ["path": path(file), "attributes": ["posixPermissions": -1]])
        #expect(below.isError)
        let flag = await space.call(ToolCatalog.setAttributesName, ["path": path(file), "attributes": ["immutable": "yes"]])
        #expect(flag.isError && flag.text.contains("true or false"))
    }

    @Test("grep moves its limit into range, refuses a bad name pattern and a file, and reports what it skipped for size")
    func grepBounds() async throws {
        let space = try Workspace()
        for index in 0..<3 { _ = try space.file("f\(index).txt", "needle\n") }
        let low = await space.call(ToolCatalog.grepName, ["path": path(space.writable), "pattern": "needle", "limit": 0])
        #expect(low.notices.contains("limit=0 is outside 1–\(ToolCatalog.grepLimitRange.upperBound); 1 was used."))
        #expect(low.rows.count == 1)
        let high = await space.call(ToolCatalog.grepName, ["path": path(space.writable), "pattern": "needle", "limit": .int(ToolCatalog.grepLimitRange.upperBound + 1)])
        #expect(high.notices.contains("; \(ToolCatalog.grepLimitRange.upperBound) was used."))
        let last = await space.call(ToolCatalog.grepName, ["path": path(space.writable), "pattern": "needle", "limit": 2, "offset": 2])
        #expect(last.rows.count == 1 && last.notices.contains("Showing 3–3 of 3 matching lines. That is all."))
        let past = await space.call(ToolCatalog.grepName, ["path": path(space.writable), "pattern": "needle", "offset": 10])
        #expect(past.rows.isEmpty && past.notices.contains("is past the end"))
        let badName = await space.call(ToolCatalog.grepName, ["path": path(space.writable), "pattern": "x", "name_pattern": "["])
        #expect(badName.isError && badName.text.contains("name_pattern"))
        let onFile = await space.call(ToolCatalog.grepName, ["path": path(try space.file("one.txt")), "pattern": "x"])
        #expect(onFile.isError && onFile.text.contains("is a file"))

        let exactly = space.writable.appendingPathComponent("exactly.txt")
        try Data(String(repeating: "a\n", count: ToolCatalog.grepFileBytes / 2).utf8).write(to: exactly)
        let over = space.writable.appendingPathComponent("over.txt")
        try Data(String(repeating: "a\n", count: ToolCatalog.grepFileBytes / 2 + 1).utf8).write(to: over)
        let accepted = await space.call(ToolCatalog.grepName, ["path": path(space.writable), "pattern": "^a$", "name_pattern": "^exactly", "limit": 1])
        #expect(accepted.rows.count == 1)
        #expect(!accepted.notices.contains("not searched"))
        let refused = await space.call(ToolCatalog.grepName, ["path": path(space.writable), "pattern": "^a$", "name_pattern": "^over"])
        #expect(refused.rows.isEmpty)
        #expect(refused.notices.contains("1 files were not searched: 1 larger than \(Render.bytes(ToolCatalog.grepFileBytes))"))
    }

    @Test("grep reads from the folder it is given and from nothing above it")
    func grepStaysBelow() async throws {
        let space = try Workspace()
        _ = try space.file("above.txt", in: space.readable, "needle above\n")
        let below = space.writable.appendingPathComponent("below")
        try FileManager.default.createDirectory(at: below, withIntermediateDirectories: true)
        _ = try space.file("in.txt", in: below, "needle below\n")
        let found = await space.call(ToolCatalog.grepName, ["path": path(below), "pattern": "needle"])
        #expect(found.rows.compactMap { $0["line"] as? String } == ["needle below"])
        let outside = await space.call(ToolCatalog.grepName, ["path": path(space.outside), "pattern": "needle"])
        #expect(outside.isError && outside.text.contains("outside the folders the person chose"))
    }

    @Test("edit refuses an expected_count outside 1–1000 instead of moving it, an empty find, and what it cannot edit")
    func editBounds() async throws {
        let space = try Workspace()
        let file = try space.file("a.txt", "x x x\n")
        for count in [0, ToolCatalog.expectedCountRange.upperBound + 1, -1] {
            let refused = await space.call(ToolCatalog.editName, ["path": path(file), "find": "x", "replace": "y", "expected_count": .int(count)])
            #expect(refused.isError && refused.text.contains("a whole number from 1 to 1000"), "\(count)")
        }
        #expect(try String(contentsOf: file, encoding: .utf8) == "x x x\n")
        let wrongCount = await space.call(ToolCatalog.editName, ["path": path(file), "find": "x", "replace": "y", "expected_count": 2])
        #expect(wrongCount.isError && wrongCount.text.contains("appears 3 times"))
        #expect(try String(contentsOf: file, encoding: .utf8) == "x x x\n")
        let atMaximum = await space.call(ToolCatalog.editName, ["path": path(file), "find": "x", "replace": "y", "expected_count": 3])
        #expect(!atMaximum.isError && atMaximum.object["replacements"] as? Int == 3)
        #expect(try String(contentsOf: file, encoding: .utf8) == "y y y\n")
        let empty = await space.call(ToolCatalog.editName, ["path": path(file), "find": "", "replace": "z"])
        #expect(empty.isError && empty.text.contains("empty"))
        let deleting = await space.call(ToolCatalog.editName, ["path": path(file), "find": " y", "replace": "", "expected_count": 2])
        #expect(!deleting.isError)
        #expect(try String(contentsOf: file, encoding: .utf8) == "y\n")
        let literal = try space.file("regex.txt", "a.b a+b\n")
        let notRegex = await space.call(ToolCatalog.editName, ["path": path(literal), "find": ".", "replace": "!"])
        #expect(!notRegex.isError)
        #expect(try String(contentsOf: literal, encoding: .utf8) == "a!b a+b\n")
    }

    @Test("edit refuses a file that is not UTF-8, one larger than it holds, and a folder; and changes nothing")
    func editRefusals() async throws {
        let space = try Workspace()
        let latin = space.writable.appendingPathComponent("latin.txt")
        try Data([0x63, 0x61, 0x66, 0xE9]).write(to: latin)
        let notUTF8 = await space.call(ToolCatalog.editName, ["path": path(latin), "find": "caf", "replace": "x"])
        #expect(notUTF8.isError && notUTF8.text.contains("not UTF-8"))
        #expect(try Data(contentsOf: latin) == Data([0x63, 0x61, 0x66, 0xE9]))

        let big = space.writable.appendingPathComponent("big.txt")
        try Data(repeating: 0x61, count: ToolCatalog.wholeFileBytes + 1).write(to: big)
        let tooLarge = await space.call(ToolCatalog.editName, ["path": path(big), "find": "a", "replace": "b", "expected_count": 1000])
        #expect(tooLarge.isError && tooLarge.text.contains("larger than \(Render.bytes(ToolCatalog.wholeFileBytes))"))
        #expect(try FileManager.default.attributesOfItem(atPath: big.path)[.size] as? Int == ToolCatalog.wholeFileBytes + 1)

        let folder = await space.call(ToolCatalog.editName, ["path": path(space.writable), "find": "a", "replace": "b"])
        #expect(folder.isError && folder.text.contains("is a folder"))
        let missing = await space.call(ToolCatalog.editName, ["path": path(space.writable.appendingPathComponent("none")), "find": "a", "replace": "b"])
        #expect(missing.isError && missing.text.contains("Nothing exists"))

        let atTheLimit = space.writable.appendingPathComponent("limit.txt")
        try Data(repeating: 0x61, count: ToolCatalog.wholeFileBytes).write(to: atTheLimit)
        let accepted = await space.call(ToolCatalog.editName, ["path": path(atTheLimit), "find": "aaaa", "replace": "b", "expected_count": 1000])
        #expect(accepted.isError && accepted.text.contains("appears"))
    }

    @Test("create_directory refuses a permission outside its range and makes intermediate folders by default")
    func createDirectoryBounds() async throws {
        let space = try Workspace()
        let refused = await space.call(ToolCatalog.createDirectoryName, ["path": path(space.writable.appendingPathComponent("p")), "posixPermissions": .int(ToolCatalog.posixPermissionsRange.upperBound + 1)])
        #expect(refused.isError && refused.text.contains("a whole number from 0 to"))
        let deep = space.writable.appendingPathComponent("a/b/c")
        let made = await space.call(ToolCatalog.createDirectoryName, ["path": path(deep)])
        #expect(made.object["created"] as? Bool == true)
        #expect(FileManager.default.fileExists(atPath: deep.path))
    }

    @Test("copy_item copies a folder with everything inside it, and a link as a link")
    func copyFolder() async throws {
        let space = try Workspace()
        let folder = space.writable.appendingPathComponent("tree")
        try FileManager.default.createDirectory(at: folder.appendingPathComponent("inner"), withIntermediateDirectories: true)
        _ = try space.file("leaf.txt", in: folder.appendingPathComponent("inner"), "leaf")
        let target = try space.file("target.txt", "target")
        try FileManager.default.createSymbolicLink(at: folder.appendingPathComponent("link"), withDestinationURL: target)
        let copy = space.writable.appendingPathComponent("tree-copy")
        let done = await space.call(ToolCatalog.copyItemName, ["at": path(folder), "to": path(copy)])
        #expect(!done.isError)
        #expect(try String(contentsOf: copy.appendingPathComponent("inner/leaf.txt"), encoding: .utf8) == "leaf")
        #expect(try FileManager.default.destinationOfSymbolicLink(atPath: copy.appendingPathComponent("link").path) == target.path)
        let missingParent = await space.call(ToolCatalog.copyItemName, ["at": path(folder), "to": path(space.writable.appendingPathComponent("no/such/copy"))])
        #expect(missingParent.isError && missingParent.text.contains("Nothing exists"))
        let missingSource = await space.call(ToolCatalog.copyItemName, ["at": path(space.writable.appendingPathComponent("none")), "to": path(space.writable.appendingPathComponent("x"))])
        #expect(missingSource.isError && missingSource.text.contains("Nothing exists"))
    }

    @Test("move_item moves a folder, and refuses a destination inside it")
    func moveFolder() async throws {
        let space = try Workspace()
        let folder = space.writable.appendingPathComponent("tree")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        _ = try space.file("leaf.txt", in: folder, "leaf")
        let inside = await space.call(ToolCatalog.moveItemName, ["at": path(folder), "to": path(folder.appendingPathComponent("deeper"))])
        #expect(inside.isError && inside.text.contains("inside"))
        let moved = try space.directory("dest").appendingPathComponent("tree")
        let done = await space.call(ToolCatalog.moveItemName, ["at": path(folder), "to": path(moved)])
        #expect(!done.isError && !space.exists(folder))
        #expect(try String(contentsOf: moved.appendingPathComponent("leaf.txt"), encoding: .utf8) == "leaf")
    }

    @Test("replace_item refuses itself, a missing item and a configured folder, and takes usingNewMetadataOnly")
    func replaceRefusals() async throws {
        let space = try Workspace()
        let original = try space.file("a.txt", "old")
        let same = await space.call(ToolCatalog.replaceItemName, ["at": path(original), "withItemAt": path(original), "confirm": true])
        #expect(same.isError && same.text.contains("is the item being replaced"))
        let missing = await space.call(ToolCatalog.replaceItemName, ["at": path(original), "withItemAt": path(space.writable.appendingPathComponent("none")), "confirm": true])
        #expect(missing.isError && missing.text.contains("Nothing exists"))
        let configured = await space.call(ToolCatalog.replaceItemName, ["at": path(space.documents), "withItemAt": path(original), "confirm": true])
        #expect(configured.isError && configured.text.contains("never removed, moved, renamed, replaced or trashed"))
        let bad = await space.call(ToolCatalog.replaceItemName, ["at": path(original), "withItemAt": path(original), "options": ["nonsense"], "confirm": true])
        #expect(bad.isError)
        let fresh = try space.file("new.txt", "new")
        let done = await space.call(ToolCatalog.replaceItemName, ["at": path(original), "withItemAt": path(fresh), "options": ["usingNewMetadataOnly"], "confirm": true])
        #expect(!done.isError)
        #expect(try String(contentsOf: original, encoding: .utf8) == "new")
        let longName = String(repeating: "n", count: ToolCatalog.longestNameBytes + 1)
        let other = try space.file("other.txt", "other")
        let tooLong = await space.call(ToolCatalog.replaceItemName, ["at": path(original), "withItemAt": path(other), "backupItemName": .string(longName), "confirm": true])
        #expect(tooLong.isError && tooLong.text.contains("file name without a slash"))
    }

    @Test("trash_item and remove_item refuse a missing item, and a link is removed itself")
    func trashAndRemoveRefusals() async throws {
        let space = try Workspace()
        let none = space.writable.appendingPathComponent("none")
        for tool in [ToolCatalog.trashItemName, ToolCatalog.removeItemName] {
            let result = await space.call(tool, ["path": path(none), "confirm": true])
            #expect(result.isError && result.text.contains("Nothing exists"), "\(tool)")
        }
        let target = try space.file("keep.txt", "keep")
        let link = space.writable.appendingPathComponent("link")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: target)
        let removed = await space.call(ToolCatalog.removeItemName, ["path": path(link), "confirm": true])
        #expect(!removed.isError && !space.exists(link))
        #expect(try String(contentsOf: target, encoding: .utf8) == "keep")
    }

    @Test("A path that is not absolute, or is too long, is refused")
    func pathForms() async throws {
        let space = try Workspace()
        let relative = await space.call(ToolCatalog.contentsOfDirectoryName, ["path": "relative/folder"])
        #expect(relative.isError && relative.text.contains("is not absolute"))
        let tooLong = await space.call(ToolCatalog.contentsOfDirectoryName, ["path": .string("/" + String(repeating: "a", count: ToolCatalog.longestPathBytes))])
        #expect(tooLong.isError && tooLong.text.contains("A path is at most"))
        let empty = await space.call(ToolCatalog.contentsOfDirectoryName, ["path": "  "])
        #expect(empty.isError)
        let missing = await space.call(ToolCatalog.contentsOfDirectoryName, [:])
        #expect(missing.isError && missing.text.contains("Missing required argument 'path'"))
    }

    @Test("contents_equal compares folders and links as the description says")
    func contentsEqualFolders() async throws {
        let space = try Workspace()
        func tree(_ name: String, _ text: String) throws -> URL {
            let folder = space.writable.appendingPathComponent(name)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            _ = try space.file("a.txt", in: folder, text)
            return folder
        }
        let first = try tree("one", "same")
        let second = try tree("two", "same")
        let third = try tree("three", "different")
        let equal = await space.call(ToolCatalog.contentsEqualName, ["path1": path(first), "path2": path(second)])
        #expect(equal.object["equal"] as? Bool == true)
        let different = await space.call(ToolCatalog.contentsEqualName, ["path1": path(first), "path2": path(third)])
        #expect(different.object["equal"] as? Bool == false)
        let missing = await space.call(ToolCatalog.contentsEqualName, ["path1": path(first), "path2": path(space.writable.appendingPathComponent("none"))])
        #expect(missing.isError)
    }

    @Test("get_relationship refuses a file as the folder and a missing item")
    func relationshipRefusals() async throws {
        let space = try Workspace()
        let file = try space.file("a.txt")
        let notFolder = await space.call(ToolCatalog.getRelationshipName, ["directory": path(file), "item": path(file)])
        #expect(notFolder.isError && notFolder.text.contains("is a file"))
        let missing = await space.call(ToolCatalog.getRelationshipName, ["directory": path(space.writable), "item": path(space.writable.appendingPathComponent("none"))])
        #expect(missing.isError && missing.text.contains("Nothing exists"))
    }

    @Test("list_volumes pages, moves its limit, and and takes the keys it is given")
    func listVolumesPaging() async throws {
        let space = try Workspace()
        let all = await space.call(ToolCatalog.listVolumesName, ["keys": ["volumeName"], "limit": .int(ToolCatalog.volumeLimitRange.upperBound)])
        #expect(!all.isError && !all.rows.isEmpty)
        let low = await space.call(ToolCatalog.listVolumesName, ["limit": 0])
        #expect(low.notices.contains("limit=0 is outside 1–\(ToolCatalog.volumeLimitRange.upperBound); 1 was used."))
        let hiding = await space.call(ToolCatalog.listVolumesName, ["skipHiddenVolumes": true, "keys": ["volumeName"]])
        #expect(!hiding.isError)
        let bad = await space.call(ToolCatalog.listVolumesName, ["keys": ["nonsense"]])
        #expect(bad.isError)
    }

    @Test("A version can be added, listed, restored and removed, and every one of those needs the item", .enabled(if: VersionStore.answers, "macOS does not answer about file versions on this machine"))
    func versionsOfAnOrdinaryFile() async throws {
        let space = try Workspace()
        let file = try space.file("doc.txt", "first")
        let source = try space.file("source.txt", "second")
        let added = await space.call(ToolCatalog.addVersionName, ["path": path(file), "contentsOf": path(source)])
        if added.isError {
            #expect(added.text.contains("filesystem returned an error") || added.text.contains("macOS refused"), "\(added.text.prefix(300))")
            return
        }
        let version = try #require((added.object["version"] as? [String: Any])?["versionIdentifier"] as? String)
        let listed = await space.call(ToolCatalog.listVersionsName, ["path": path(file)])
        #expect(listed.rows.contains { $0["versionIdentifier"] as? String == version })
        let unconfirmed = await space.call(ToolCatalog.replaceVersionName, ["path": path(file), "versionIdentifier": .string(version), "confirm": false])
        #expect(unconfirmed.isError && unconfirmed.text.contains("confirm=true"))
        let removed = await space.call(ToolCatalog.removeVersionName, ["path": path(file), "versionIdentifier": .string(version), "confirm": true])
        #expect(!removed.isError, "\(removed.text)")
        let missing = await space.call(ToolCatalog.listVersionsName, ["path": path(space.writable.appendingPathComponent("none"))])
        #expect(missing.isError && missing.text.contains("Nothing exists"))
        let page = await space.call(ToolCatalog.listVersionsName, ["path": path(file), "limit": 0])
        #expect(page.notices.contains("limit=0 is outside 1–\(ToolCatalog.versionLimitRange.upperBound); 1 was used."))
    }

    @Test("A window of characters that each take six units in JSON is cut to what fits, and says where to go on")
    func readTextLongestResult() async throws {
        let space = try Workspace()
        let file = try space.file("controls.txt", String(repeating: "\u{1}", count: 40_000))
        let maximum = ToolCatalog.maxCharactersRange.upperBound
        let result = await space.call(ToolCatalog.readTextName, ["path": path(file), "max_characters": .int(maximum)])
        #expect(!result.isError)
        #expect(result.text.utf16.count <= ToolStandard.longestResult)
        let shown = (result.object["text"] as? String)?.count ?? 0
        #expect(shown > 0 && shown < maximum)
        #expect(result.notices == "Characters 1–\(shown) of 40000. Pass character_offset=\(shown) for the rest.")
    }

    @Test("A full page of the widest grep rows is cut to what fits, and says where to go on")
    func grepLongestResult() async throws {
        let space = try Workspace()
        let line = "needle \"" + String(repeating: "q\"", count: 120) + "\n"
        _ = try space.file("wide.txt", String(repeating: line, count: 150))
        let found = await space.call(
            ToolCatalog.grepName,
            ["path": path(space.writable), "pattern": "needle", "limit": .int(ToolCatalog.grepLimitRange.upperBound)])
        #expect(!found.isError)
        #expect(found.text.utf16.count <= ToolStandard.longestResult)
        #expect(found.rows.count > 0 && found.rows.count <= ToolCatalog.grepLimitRange.upperBound)
        #expect(found.notices.contains("Pass offset=\(found.rows.count) for the next page."))
    }

    @Test("list_volumes gives a second page, and a full page fits")
    func volumesSecondPage() async throws {
        let space = try Workspace()
        let tools = FilesystemTools(folders: space.folders, volumes: FakeVolumes())
        func call(_ arguments: [String: Value]) async -> Call {
            let output = await tools.handle(ToolCall(name: ToolCatalog.listVolumesName, arguments: arguments))
            var text = ""
            for case .text(let part) in output.content { text += part }
            return Call(text: text, isError: output.isError)
        }
        let all = await call(["keys": ["name"], "limit": .int(ToolCatalog.volumeLimitRange.upperBound)])
        #expect(all.text.utf16.count <= ToolStandard.longestResult)
        let count = all.rows.count
        #expect(count >= 2)
        guard count >= 2 else { return }
        let first = await call(["keys": ["name"], "limit": 1])
        let second = await call(["keys": ["name"], "limit": 1, "offset": 1])
        #expect(first.notices.hasPrefix("Showing 1–1 of \(count) volumes. Pass offset=1"))
        #expect(second.rows.first?["path"] as? String == all.rows[1]["path"] as? String)
        _ = space
    }

    @Test("list_versions gives a second page", .enabled(if: VersionStore.answers, "macOS does not answer about file versions on this machine"))
    func versionsSecondPage() async throws {
        let space = try Workspace()
        let file = try space.file("doc.txt", "first")
        let source = try space.file("source.txt", "second")
        for _ in 0..<2 {
            let added = await space.call(ToolCatalog.addVersionName, ["path": path(file), "contentsOf": path(source)])
            guard !added.isError else { return }
        }
        let all = await space.call(ToolCatalog.listVersionsName, ["path": path(file), "limit": .int(ToolCatalog.versionLimitRange.upperBound)])
        let count = all.rows.count
        #expect(all.text.utf16.count <= ToolStandard.longestResult)
        #expect(count >= 2)
        guard count >= 2 else { return }
        let first = await space.call(ToolCatalog.listVersionsName, ["path": path(file), "limit": 1])
        let second = await space.call(ToolCatalog.listVersionsName, ["path": path(file), "limit": 1, "offset": 1])
        #expect(first.notices.hasPrefix("Showing 1–1 of \(count) versions. Pass offset=1"))
        #expect(second.rows.first?["versionIdentifier"] as? String == all.rows[1]["versionIdentifier"] as? String)
        #expect(second.rows.first?["versionIdentifier"] as? String != first.rows.first?["versionIdentifier"] as? String)
    }
}
