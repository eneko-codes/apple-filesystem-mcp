import Foundation
import Testing

@testable import FilesystemMCPCore

private func path(_ url: URL) -> Value { .string(url.path) }

@Suite("The folders this server reaches")
struct FolderTests {

    @Test("A path outside the chosen folders is refused with an error that names them, and nothing is created there")
    func outsideIsRefused() async throws {
        let space = try Workspace()
        let secret = try space.file("secret.txt", in: space.outside, "secret")
        let calls: [(String, [String: Value])] = [
            (ToolCatalog.readTextName, ["path": path(secret)]),
            (ToolCatalog.contentsOfDirectoryName, ["path": path(space.outside)]),
            (ToolCatalog.getResourceValuesName, ["path": path(secret), "keys": ["name"]]),
            (ToolCatalog.getAttributesName, ["path": path(secret)]),
            (ToolCatalog.writeName, ["path": path(space.outside.appendingPathComponent("new.txt")), "contents": "x"]),
            (ToolCatalog.createDirectoryName, ["path": path(space.outside.appendingPathComponent("made"))]),
            (ToolCatalog.copyItemName, ["at": path(secret), "to": path(space.writable.appendingPathComponent("copy"))]),
            (ToolCatalog.copyItemName, ["at": path(try space.file("a.txt")), "to": path(space.outside.appendingPathComponent("copy"))]),
            (ToolCatalog.removeItemName, ["path": path(secret), "expected_name": "secret.txt", "confirm": true]),
            (ToolCatalog.setAttributesName, ["path": path(secret), "attributes": ["posixPermissions": 0o777]]),
        ]
        for (name, arguments) in calls {
            let result = await space.call(name, arguments)
            #expect(result.isError && result.text.contains("outside the folders the person chose") && result.text.contains(space.folders.paths.joined(separator: ", ")) && result.text.contains("filesystem_choose_folder"), "\(name): \(result.text.prefix(200))")
            #expect(result.text.utf16.count <= ToolStandard.longestError, "\(name)")
        }
        #expect(try String(contentsOf: secret, encoding: .utf8) == "secret")
        for name in ["new.txt", "made", "copy"] { #expect(!space.exists(space.outside.appendingPathComponent(name)), "\(name)") }
        #expect(!space.exists(space.writable.appendingPathComponent("copy")))
    }

    @Test("A path that climbs out with dot-dot is refused")
    func dotDot() async throws {
        let space = try Workspace()
        let secret = try space.file("secret.txt", in: space.outside)
        let climbing = space.writable.path + "/../../outside/" + secret.lastPathComponent
        let result = await space.call(ToolCatalog.readTextName, ["path": .string(climbing)])
        #expect(result.isError && result.text.contains("outside the folders the person chose"))
    }

    @Test("A path in one folder reaches another folder through a link, and a link that leads out is refused without saying where it leads")
    func links() async throws {
        let space = try Workspace()
        let secret = try space.file("secret.txt", in: space.outside, "secret target text")
        let linkToFile = space.writable.appendingPathComponent("file-link")
        let linkToFolder = space.writable.appendingPathComponent("folder-link")
        try FileManager.default.createSymbolicLink(at: linkToFile, withDestinationURL: secret)
        try FileManager.default.createSymbolicLink(at: linkToFolder, withDestinationURL: space.outside)
        let following: [(String, [String: Value])] = [
            (ToolCatalog.readTextName, ["path": path(linkToFile)]),
            (ToolCatalog.contentsOfDirectoryName, ["path": path(linkToFolder)]),
            (ToolCatalog.enumerateName, ["path": path(linkToFolder)]),
            (ToolCatalog.grepName, ["path": path(linkToFolder), "pattern": "s"]),
            (ToolCatalog.getRelationshipName, ["directory": path(linkToFolder), "item": path(linkToFile)]),
            (ToolCatalog.listVersionsName, ["path": path(linkToFile)]),
            (ToolCatalog.writeName, ["path": path(linkToFile), "contents": "x", "overwrite": true]),
            (ToolCatalog.editName, ["path": path(linkToFile), "find": "secret", "replace": "x"]),
            (ToolCatalog.createDirectoryName, ["path": path(linkToFolder.appendingPathComponent("made"))]),
            (ToolCatalog.setAttributesName, ["path": path(linkToFile), "attributes": ["posixPermissions": 0o777]]),
            (ToolCatalog.setResourceValuesName, ["path": path(linkToFile), "values": ["isHidden": true]]),
            (ToolCatalog.createAliasName, ["at": path(space.writable.appendingPathComponent("alias")), "to": path(linkToFile)]),
            (ToolCatalog.createSymbolicLinkName, ["at": path(space.writable.appendingPathComponent("again")), "withDestinationURL": path(linkToFile)]),
            (ToolCatalog.addVersionName, ["path": path(linkToFile), "contentsOf": path(try space.file("v.txt"))]),
        ]
        for (name, arguments) in following {
            let result = await space.call(name, arguments)
            #expect(result.isError && result.text.contains("leads outside the folders the person chose"), "\(name): \(result.text.prefix(200))")
            #expect(!result.text.contains("filesystem_choose_folder"), "\(name) asks for a folder that is already chosen")
            #expect(!result.text.contains(space.outside.path), "\(name) names where the link leads")
            #expect(!result.text.contains("secret.txt"), "\(name) names where the link leads")
        }
        #expect(try String(contentsOf: secret, encoding: .utf8) == "secret target text")
        #expect(!space.exists(space.outside.appendingPathComponent("made")))
    }

    @Test("A link is acted on itself by the tools that say so, and what it points at stays")
    func linkIsTheItem() async throws {
        let space = try Workspace()
        let secret = try space.file("secret.txt", in: space.outside, "kept")
        let link = space.writable.appendingPathComponent("link")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: secret)
        let values = await space.call(ToolCatalog.getResourceValuesName, ["path": path(link), "keys": ["isSymbolicLink"]])
        #expect(!values.isError && (values.object["values"] as? [String: Any])?["isSymbolicLink"] as? Bool == true)
        let moved = await space.call(ToolCatalog.renameItemName, ["at": path(link), "new_name": "moved-link"])
        #expect(!moved.isError, "\(moved.text)")
        let removed = await space.call(ToolCatalog.removeItemName, ["path": path(space.writable.appendingPathComponent("moved-link")), "confirm": true])
        #expect(!removed.isError)
        #expect(try String(contentsOf: secret, encoding: .utf8) == "kept")
    }

    @Test("An alias that leads outside is refused, and the error does not say where it leads")
    func aliasLeavingTheFolders() async throws {
        let space = try Workspace()
        let secret = try space.file("secret.txt", in: space.outside)
        let planted = space.writable.appendingPathComponent("planted")
        try URL.writeBookmarkData(
            try secret.bookmarkData(options: .suitableForBookmarkFile, includingResourceValuesForKeys: nil, relativeTo: nil), to: planted)
        let leading = await space.call(ToolCatalog.resolveAliasName, ["path": path(planted)])
        #expect(leading.isError && leading.text.contains("is a Finder alias whose original this server cannot read"))
        #expect(!leading.text.contains("secret.txt") && !leading.text.contains(space.outside.path))
        let toFolder = space.writable.appendingPathComponent("folder alias")
        try URL.writeBookmarkData(
            try space.outside.bookmarkData(options: .suitableForBookmarkFile, includingResourceValuesForKeys: nil, relativeTo: nil), to: toFolder)
        let folderLeading = await space.call(ToolCatalog.resolveAliasName, ["path": path(toFolder)])
        #expect(folderLeading.isError && !folderLeading.text.contains(space.outside.path))
    }

    @Test("A hard link that leads into the folders from outside is not followed in place")
    func hardLinkedFilesAreNotChangedInPlace() async throws {
        let space = try Workspace()
        let inside = try space.file("a.txt", "shared")
        let other = space.desktop.appendingPathComponent("other-name.txt")
        try FileManager.default.linkItem(at: inside, to: other)
        let before = try FileManager.default.attributesOfItem(atPath: inside.path)
        let calls: [(String, [String: Value])] = [
            (ToolCatalog.setAttributesName, ["path": path(inside), "attributes": ["posixPermissions": 0o600]]),
            (ToolCatalog.setAttributesName, ["path": path(other), "attributes": ["posixPermissions": 0o600]]),
            (ToolCatalog.setResourceValuesName, ["path": path(inside), "values": ["isHidden": true]]),
            (ToolCatalog.setResourceValuesName, ["path": path(other), "values": ["tagNames": ["Red"]]]),
            (ToolCatalog.writeName, ["path": path(inside), "contents": "x", "append": true]),
            (ToolCatalog.writeName, ["path": path(other), "contents": "x", "offset": 0]),
            (ToolCatalog.replaceVersionName, ["path": path(inside), "versionIdentifier": "a.txt#version-1", "confirm": true]),
        ]
        for (name, arguments) in calls {
            let result = await space.call(name, arguments)
            #expect(result.isError && result.text.contains("2 names (hard links)"), "\(name): \(result.text.prefix(200))")
        }
        let after = try FileManager.default.attributesOfItem(atPath: inside.path)
        #expect(before[.posixPermissions] as? Int == after[.posixPermissions] as? Int)
        #expect(try URL(fileURLWithPath: inside.path).resourceValues(forKeys: [.isHiddenKey]).isHidden == false)
        #expect(try URL(fileURLWithPath: other.path).resourceValues(forKeys: [.tagNamesKey]).tagNames ?? [] == [])
        #expect(try String(contentsOf: inside, encoding: .utf8) == "shared")
        let folder = await space.call(ToolCatalog.setAttributesName, ["path": path(space.writable), "attributes": ["posixPermissions": 0o755]])
        #expect(!folder.isError, "\(folder.text)")
    }

    @Test("The chosen folders are never removed, moved, renamed, replaced or trashed", arguments: ["Desktop", "Documents", "Downloads"])
    func chosenFolders(name: String) async throws {
        let space = try Workspace()
        let folder = space.root.appendingPathComponent(name)
        let elsewhere = (name == "Desktop" ? space.documents : space.desktop).appendingPathComponent("renamed")
        let other = try space.file("other.txt")
        let calls: [(String, [String: Value])] = [
            (ToolCatalog.removeItemName, ["path": path(folder), "confirm": true]),
            (ToolCatalog.trashItemName, ["path": path(folder), "confirm": true]),
            (ToolCatalog.moveItemName, ["at": path(folder), "to": path(elsewhere)]),
            (ToolCatalog.replaceItemName, ["at": path(folder), "withItemAt": path(other), "confirm": true]),
            (ToolCatalog.replaceItemName, ["at": path(other), "withItemAt": path(folder), "expected_name": "other.txt", "confirm": true]),
        ]
        for (tool, arguments) in calls {
            let result = await space.call(tool, arguments)
            #expect(result.isError && result.text.contains("never removed, moved, renamed, replaced or trashed"), "\(tool): \(result.text.prefix(200))")
        }
        #expect(space.exists(folder) && space.exists(other) && !space.exists(elsewhere))
    }

    @Test("A folder inside a chosen one is an ordinary folder")
    func subfolders() async throws {
        let space = try Workspace()
        let inner = space.documents.appendingPathComponent("inner")
        try FileManager.default.createDirectory(at: inner, withIntermediateDirectories: true)
        let moved = await space.call(ToolCatalog.moveItemName, ["at": path(inner), "to": path(space.desktop.appendingPathComponent("inner"))])
        #expect(!moved.isError, "\(moved.text)")
        let removed = await space.call(ToolCatalog.removeItemName, ["path": path(space.desktop.appendingPathComponent("inner")), "confirm": true])
        #expect(!removed.isError)
    }
}

@Suite("A chosen folder inside another")
struct NestedFolderTests {

    @Test("A folder that holds a chosen one is never removed, moved or trashed, in any letter case, and its neighbour is ordinary")
    func holdingAChosenFolder() async throws {
        let space = try Workspace()
        let parent = try space.directory("parent")
        let inner = parent.appendingPathComponent("inner")
        let neighbour = try space.directory("par")
        try FileManager.default.createDirectory(at: inner, withIntermediateDirectories: true)
        let tools = FilesystemTools(
            folders: ChosenFolders(paths: [space.documents.path, inner.path], canWrite: true), volumes: FakeVolumes())
        for given in [parent, space.writable.appendingPathComponent("PARENT"), inner] where space.exists(given) {
            let name = Value.string(given.lastPathComponent)
            let calls: [(String, [String: Value])] = [
                (ToolCatalog.removeItemName, ["path": path(given), "expected_name": name, "confirm": true]),
                (ToolCatalog.trashItemName, ["path": path(given), "expected_name": name, "confirm": true]),
                (ToolCatalog.renameItemName, ["at": path(given), "expected_name": name, "new_name": "other"]),
            ]
            for (tool, arguments) in calls {
                let result = await tools.handle(ToolCall(name: tool, arguments: arguments))
                #expect(result.failure == "ToolError.protectedFolder", "\(tool) \(given.lastPathComponent): \(result.text)")
            }
        }
        #expect(space.exists(inner))
        let removed = await tools.handle(
            ToolCall(name: ToolCatalog.removeItemName, arguments: ["path": path(neighbour), "expected_name": "par", "confirm": true]))
        #expect(!removed.isError, "\(removed.text)")
    }
}

@Suite("Names of the objects")
struct NameTests {

    @Test("Every tool that removes, trashes, moves, replaces or unmounts refuses a name that differs, giving both, and changes nothing")
    func mismatch() async throws {
        let volumes = FakeVolumes()
        let space = try Workspace(volumes: volumes)
        let file = try space.file("report.txt", "keep")
        let other = try space.file("other.txt", "other")
        let stick = space.writable.appendingPathComponent("STICK")
        try FileManager.default.createDirectory(at: stick, withIntermediateDirectories: true)
        volumes.register(VolumeFacts(mountPoint: stick.path, isRootFileSystem: false, isEjectable: true, isRemovable: false))
        let calls: [(String, [String: Value])] = [
            (ToolCatalog.removeItemName, ["path": path(file), "confirm": true]),
            (ToolCatalog.trashItemName, ["path": path(file), "confirm": true]),
            (ToolCatalog.moveItemName, ["at": path(file), "to": path(space.writable.appendingPathComponent("moved.txt"))]),
            (ToolCatalog.replaceItemName, ["at": path(file), "withItemAt": path(other), "confirm": true]),
            (ToolCatalog.writeName, ["path": path(file), "contents": "x", "overwrite": true]),
            (ToolCatalog.unmountVolumeName, ["path": path(stick), "confirm": true]),
            (ToolCatalog.replaceVersionName, ["path": path(file), "versionIdentifier": "report.txt#version-1", "confirm": true]),
            (ToolCatalog.removeVersionName, ["path": path(file), "others": true, "confirm": true]),
            (ToolCatalog.replaceWithLatestRemoteVersionName, ["path": path(file), "confirm": true]),
            (ToolCatalog.uploadLocalVersionName, ["path": path(file), "confirm": true]),
            (ToolCatalog.writeName, ["path": path(file), "contents": "x", "offset": 0]),
        ]
        for (name, arguments) in calls {
            var wrong = arguments
            wrong["expected_name"] = "invoice.txt"
            let result = await space.call(name, wrong, naming: false)
            let present = name == ToolCatalog.unmountVolumeName ? "STICK" : "report.txt"
            #expect(result.isError, "\(name)")
            #expect(result.text.contains("'invoice.txt'") && result.text.contains("'\(present)'"), "\(name): \(result.text.prefix(300))")
            #expect(result.output.failure == "ToolError.nameMismatch", "\(name): \(result.output.failure ?? "")")
        }
        #expect(try String(contentsOf: file, encoding: .utf8) == "keep")
        #expect(try String(contentsOf: other, encoding: .utf8) == "other")
        #expect(!space.exists(space.writable.appendingPathComponent("moved.txt")))
        #expect(volumes.unmounted.isEmpty)
    }

    @Test("A name that differs only in letter case or surrounding spaces is the same name")
    func caseAndSpaces() async throws {
        let space = try Workspace()
        let file = try space.file("Report.TXT")
        let result = await space.call(
            ToolCatalog.removeItemName,
            ["path": path(file), "expected_name": "  report.txt ", "confirm": true], naming: false)
        #expect(!result.isError, "\(result.text)")
        #expect(!space.exists(file))
    }

    @Test("A missing expected_name is refused, and so is overwrite=true without it")
    func missingName() async throws {
        let space = try Workspace()
        let file = try space.file("a.txt", "keep")
        let removal = await space.call(ToolCatalog.removeItemName, ["path": path(file), "confirm": true], naming: false)
        #expect(removal.isError && removal.text.contains("Missing required argument 'expected_name'"))
        let overwrite = await space.call(ToolCatalog.writeName, ["path": path(file), "contents": "x", "overwrite": true], naming: false)
        #expect(overwrite.isError && overwrite.text.contains("expected_name"))
        #expect(try String(contentsOf: file, encoding: .utf8) == "keep")
    }

    @Test("Without confirm the call is refused before anything is read: a missing item is still a missing confirmation")
    func confirmComesFirst() async throws {
        let space = try Workspace()
        let missing = space.writable.appendingPathComponent("none.txt")
        for name in [ToolCatalog.removeItemName, ToolCatalog.trashItemName] {
            let result = await space.call(name, ["path": path(missing), "expected_name": "none.txt"], naming: false)
            #expect(result.isError && result.text.contains("requires confirm=true"), "\(name): \(result.text)")
        }
    }

    @Test("Results name the item beside its path, and a receipt says in words what was done")
    func receipts() async throws {
        let space = try Workspace()
        let file = space.writable.appendingPathComponent("made.txt")
        let written = await space.call(ToolCatalog.writeName, ["path": path(file), "contents": "hello"])
        #expect(written.object["name"] as? String == "made.txt" && written.object["path"] as? String == file.path)
        #expect((written.object["summary"] as? String)?.contains("Created 'made.txt' with 5 bytes") == true)
        #expect(written.output.objects == [TouchedObject(name: "made.txt", identifier: file.path)])

        let moved = space.writable.appendingPathComponent("moved.txt")
        let move = await space.call(ToolCatalog.renameItemName, ["at": path(file), "new_name": "moved.txt"])
        #expect(move.object["atName"] as? String == "made.txt" && move.object["toName"] as? String == "moved.txt")
        #expect((move.object["summary"] as? String)?.contains("Renamed 'made.txt'") == true)
        #expect(move.output.objects.map(\.name) == ["made.txt", "moved.txt"])

        let removed = await space.call(ToolCatalog.removeItemName, ["path": path(moved), "confirm": true])
        #expect((removed.object["summary"] as? String)?.contains("Deleted 'moved.txt'") == true)
        #expect(removed.output.objects == [TouchedObject(name: "moved.txt", identifier: moved.path)])

        let listing = await space.call(ToolCatalog.contentsOfDirectoryName, ["path": path(space.writable)])
        #expect(listing.output.objects == [TouchedObject(name: "work", identifier: space.writable.path)])
    }

    @Test("A failure names the items it was about, and carries its kind and not its text")
    func failureObjects() async throws {
        let space = try Workspace()
        let missing = space.writable.appendingPathComponent("none.txt")
        let result = await space.call(ToolCatalog.readTextName, ["path": path(missing)])
        #expect(result.isError)
        #expect(result.output.failure == "ToolError.notFound")
        #expect(result.output.objects == [TouchedObject(name: "none.txt", identifier: missing.path)])
        let outside = await space.call(ToolCatalog.readTextName, ["path": path(space.outside.appendingPathComponent("x.txt"))])
        #expect(outside.output.failure == "ToolError.outsideFolders")
        #expect(outside.output.objects.map(\.name) == ["x.txt"])
    }
}

@Suite("Errors of the sandbox and of the file")
struct RefusalTests {

    private func error(posix code: Int32, cocoa: Int) -> NSError {
        NSError(
            domain: NSCocoaErrorDomain, code: cocoa,
            userInfo: [NSUnderlyingErrorKey: NSError(domain: NSPOSIXErrorDomain, code: Int(code))])
    }

    @Test("EPERM is macOS, and EACCES is the file's own permissions")
    func kinds() {
        let folders = ChosenFolders(paths: ["/Users/user/Work"], canWrite: true)
        let perm = FileErrors.map(error(posix: EPERM, cocoa: NSFileReadNoPermissionError), path: "/Users/user/Work/a.txt")
        #expect(perm == .macOSRefused(path: "/Users/user/Work/a.txt", writing: false))
        let access = FileErrors.map(error(posix: EACCES, cocoa: NSFileWriteNoPermissionError), path: "/Users/user/Work/a.txt")
        #expect(access == .filePermissionRefused(path: "/Users/user/Work/a.txt", writing: true))

        let inside = perm.message(folders: folders)
        #expect(inside.contains("macOS refused access") && inside.contains("Privacy & Security → Files & Folders"))
        #expect(!inside.contains("filesystem_choose_folder"))
        let outside = FileErrors.map(error(posix: EPERM, cocoa: NSFileReadNoPermissionError), path: "/etc/hosts").message(folders: folders)
        #expect(outside.contains("outside the folders the person chose") && outside.contains("/Users/user/Work"))
        let own = access.message(folders: folders)
        #expect(own.contains("EACCES") && own.contains("not a sandbox or privacy refusal"))
    }

    @Test("A missing file is not a permission error, and an unknown one is passed on without its path in the text")
    func others() {
        let missing = NSError(domain: NSCocoaErrorDomain, code: NSFileReadNoSuchFileError, userInfo: [NSUnderlyingErrorKey: NSError(domain: NSPOSIXErrorDomain, code: Int(ENOENT))])
        #expect(FileErrors.map(missing, path: "/x") == .notFound(path: "/x"))
        let strange = NSError(domain: NSCocoaErrorDomain, code: 9999)
        if case .storeFailure = FileErrors.map(strange, path: "/x") {} else { Issue.record("expected storeFailure") }
    }
}
