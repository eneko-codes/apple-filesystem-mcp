import Foundation
import Testing

@testable import FilesystemMCPCore

@Suite("Tool standard")
struct BoundsTests {

    @Test("Every description is within the limit as sent")
    func textLengths() {
        for tool in ToolCatalog.all() {
            #expect((tool.description ?? "").utf16.count <= ToolStandard.longestDescription, "\(tool.name)")
            #expect(!(tool.description ?? "").isEmpty, "\(tool.name)")
        }
        #expect(ToolStandard.overlongDescriptions(ToolCatalog.all()).isEmpty)
    }

    @Test("Names are unique, carry the filesystem prefix and every schema refuses extra arguments")
    func names() {
        let names = ToolCatalog.all().map(\.name)
        #expect(Set(names).count == names.count)
        #expect(names.allSatisfy { $0.hasPrefix("filesystem_") })
        for tool in ToolCatalog.all() {
            #expect(tool.inputSchema.objectValue?["additionalProperties"]?.boolValue == false, "\(tool.name)")
        }
    }

    @Test("Every tool that deletes, replaces or unmounts is marked destructive, takes confirm and names its object")
    func destructiveTools() {
        let confirming = [
            ToolCatalog.trashItemName, ToolCatalog.removeItemName, ToolCatalog.replaceItemName,
            ToolCatalog.unmountVolumeName, ToolCatalog.replaceVersionName, ToolCatalog.removeVersionName,
            ToolCatalog.replaceWithLatestRemoteVersionName,
        ]
        for tool in ToolCatalog.all() where confirming.contains(tool.name) {
            #expect(tool.annotations.destructiveHint == true, "\(tool.name)")
            let schema = tool.inputSchema.objectValue
            let properties = schema?["properties"]?.objectValue ?? [:]
            let required = schema?["required"]?.arrayValue?.compactMap(\.stringValue) ?? []
            #expect(properties["confirm"] != nil && required.contains("confirm"), "\(tool.name)")
            #expect(properties["expected_name"] != nil && required.contains("expected_name"), "\(tool.name)")
        }
    }

    @Test("Moving and renaming are tools of their own and each takes the item's expected name")
    func movingAndRenamingNameTheirItem() {
        for tool in [ToolCatalog.moveItem, ToolCatalog.renameItem] {
            let required = tool.inputSchema.objectValue?["required"]?.arrayValue?.compactMap(\.stringValue) ?? []
            #expect(required.contains("expected_name"), "\(tool.name)")
            #expect(tool.annotations.readOnlyHint == false, "\(tool.name)")
        }
        let settable = ToolCatalog.setResourceValues.inputSchema.objectValue?["properties"]?.objectValue ?? [:]
        #expect(settable["name"] == nil)
    }

    @Test("The tool that replaces the local item with the remote one is spelled as a write")
    func replaceWithLatestRemoteVersionWrites() {
        let tool = ToolCatalog.replaceWithLatestRemoteVersion
        #expect(tool.annotations.readOnlyHint == false)
        #expect(tool.annotations.destructiveHint == true)
        #expect(tool.effect == .update)
        #expect(!tool.name.contains("fetch"))
    }

    @Test("Tools that re-permission or re-own are destructive, and the iCloud tools say they reach outside")
    func annotationsOfTheWideningTools() {
        for tool in [ToolCatalog.setResourceValues, ToolCatalog.setAttributes] {
            #expect(tool.annotations.destructiveHint == true, "\(tool.name)")
            #expect(tool.annotations.readOnlyHint == false, "\(tool.name)")
            #expect(tool.unconfirmedBecause?.isEmpty == false, "\(tool.name)")
        }
        let cloud = [
            ToolCatalog.startDownloading, ToolCatalog.evict, ToolCatalog.pauseSync, ToolCatalog.resumeSync,
            ToolCatalog.uploadLocalVersion, ToolCatalog.replaceWithLatestRemoteVersion,
        ]
        for tool in cloud { #expect(tool.annotations.openWorldHint == true, "\(tool.name)") }
        for tool in ToolCatalog.all() where !cloud.contains(where: { $0.name == tool.name }) {
            #expect(tool.annotations.openWorldHint == false, "\(tool.name)")
        }
    }

    @Test("Read tools are read-only and write tools are not")
    func readOnlyHints() {
        let reads: Set = [
            ToolCatalog.statusName, ToolCatalog.contentsOfDirectoryName, ToolCatalog.enumerateName,
            ToolCatalog.getResourceValuesName, ToolCatalog.getAttributesName, ToolCatalog.readTextName,
            ToolCatalog.grepName, ToolCatalog.resolveAliasName, ToolCatalog.contentsEqualName,
            ToolCatalog.getRelationshipName, ToolCatalog.listVolumesName, ToolCatalog.listVersionsName,
        ]
        for tool in ToolCatalog.all() {
            #expect((tool.annotations.readOnlyHint == true) == reads.contains(tool.name), "\(tool.name)")
        }
    }

    @Test("A full default page of the widest ordinary rows fits the longest result")
    func fullPages() async throws {
        let space = try Workspace()
        for index in 0..<(ToolCatalog.contentsLimitRange.upperBound + 5) {
            _ = try space.file("ordinary file name \(index).txt")
        }
        let maximum = ToolCatalog.contentsLimitRange.upperBound
        let full = await space.call(
            ToolCatalog.contentsOfDirectoryName,
            ["path": .string(space.writable.path), "limit": .int(maximum)])
        #expect(full.rows.count == maximum)
        #expect(full.text.utf16.count <= ToolStandard.longestResult)
        let walked = await space.call(
            ToolCatalog.enumerateName,
            ["path": .string(space.writable.path), "limit": .int(ToolCatalog.enumerateLimitRange.upperBound)])
        #expect(walked.rows.count == ToolCatalog.enumerateLimitRange.upperBound)
        #expect(walked.text.utf16.count <= ToolStandard.longestResult)
        let defaults = await space.call(ToolCatalog.contentsOfDirectoryName, ["path": .string(space.writable.path)])
        #expect(defaults.text.utf16.count <= ToolStandard.usualPage * 6 / 5)
        let wide = ResourceKeys.names.prefix(40).map { Value.string($0) }
        let squeezed = await space.call(
            ToolCatalog.contentsOfDirectoryName,
            ["path": .string(space.writable.path), "keys": .array(wide), "limit": .int(maximum)])
        #expect(squeezed.text.utf16.count <= ToolStandard.longestResult)
        #expect(squeezed.notices.contains("Pass offset="))
    }

    @Test("A second page starts where the first ended")
    func secondPage() async throws {
        let space = try Workspace()
        for index in 0..<7 { _ = try space.file("f\(index).txt") }
        let first = await space.call(ToolCatalog.contentsOfDirectoryName, ["path": .string(space.writable.path), "keys": ["name"], "limit": 4])
        let second = await space.call(ToolCatalog.contentsOfDirectoryName, ["path": .string(space.writable.path), "keys": ["name"], "limit": 4, "offset": 4])
        let names = (first.rows + second.rows).compactMap { $0["name"] as? String }
        #expect(names == (0..<7).map { "f\($0).txt" })
        #expect(second.notices == "Showing 5–7 of 7 items. That is all.")
    }

    @Test("Time running out in a walk is said, with what was read")
    func partialWalk() async throws {
        let space = try Workspace()
        for index in 0..<5 { _ = try space.file("f\(index).txt") }
        let expiring = FilesystemTools(
            folders: space.folders,
            scanClock: .init { { true } }, volumes: FakeVolumes())
        let output = await expiring.handle(ToolCall(name: ToolCatalog.enumerateName, arguments: ["path": .string(space.writable.path)]))
        #expect(output.text.contains("Partial: the time limit was reached after 0 items."))
    }

    @Test("A path outside the four folders is refused with an error that names them and is within the longest error")
    func outsideTheFolders() async throws {
        let space = try Workspace()
        let output = await space.tools.handle(ToolCall(name: ToolCatalog.readTextName, arguments: ["path": "/tmp/x"]))
        #expect(output.isError && output.text.contains("not inside the folders this server can reach"))
        #expect(output.text.contains("~/Desktop, ~/Documents, ~/Code and ~/Downloads"))
        #expect(output.text.utf16.count <= ToolStandard.longestError)
    }

    @Test("A limit below its minimum is moved up and said so; max_characters past its maximum is moved down")
    func edges() async throws {
        let space = try Workspace()
        let file = try space.file("a.txt", "0123456789")
        let low = await space.call(ToolCatalog.contentsOfDirectoryName, ["path": .string(space.writable.path), "limit": 0])
        #expect(low.notices.contains("limit=0 is outside 1–100; 1 was used."))
        let tooMany = ToolCatalog.maxCharactersRange.upperBound + 1
        let high = await space.call(ToolCatalog.readTextName, ["path": .string(file.path), "max_characters": .int(tooMany)])
        #expect(high.notices.contains("max_characters=\(tooMany) is outside 1–\(ToolCatalog.maxCharactersRange.upperBound); \(ToolCatalog.maxCharactersRange.upperBound) was used."))
        let past = await space.call(ToolCatalog.readTextName, ["path": .string(file.path), "character_offset": 50])
        #expect(past.notices == "Characters 0 of 10: character_offset=50 is past the end. That is all.")
        let first = await space.call(ToolCatalog.readTextName, ["path": .string(file.path), "max_characters": 4])
        let second = await space.call(ToolCatalog.readTextName, ["path": .string(file.path), "character_offset": 4, "max_characters": 4])
        #expect(first.object["text"] as? String == "0123" && second.object["text"] as? String == "4567")
        #expect(first.notices == "Characters 1–4 of 10. Pass character_offset=4 for the rest.")
    }

    @Test("A long matching line is clipped and says how to read it")
    func clippedLine() async throws {
        let space = try Workspace()
        _ = try space.file("a.txt", "needle " + String(repeating: "x", count: ToolCatalog.grepLineWidth * 2) + "\n")
        let found = await space.call(ToolCatalog.grepName, ["path": .string(space.writable.path), "pattern": "needle"])
        #expect(found.notices.contains("Line is clipped to \(ToolCatalog.grepLineWidth) characters in each row. Read one in full with \(ToolCatalog.readTextName)."))
        #expect((found.rows.first?["line"] as? String)?.count == ToolCatalog.grepLineWidth)
    }

    @Test("grep says it never searched hidden items, packages and links, and stops at its time limit")
    func grepNeverSearched() async throws {
        let space = try Workspace()
        _ = try space.file("a.txt", "needle\n")
        _ = try space.file(".hidden", "needle\n")
        let package = space.writable.appendingPathComponent("Thing.app")
        try FileManager.default.createDirectory(at: package, withIntermediateDirectories: true)
        _ = try space.file("inside.txt", in: package, "needle\n")
        try FileManager.default.createSymbolicLink(at: space.writable.appendingPathComponent("link"), withDestinationURL: space.writable.appendingPathComponent("a.txt"))
        let found = await space.call(ToolCatalog.grepName, ["path": .string(space.writable.path), "pattern": "needle"])
        #expect(found.rows.count == 1)
        #expect(found.notices.contains("1 hidden items, 1 packages and 1 symbolic links were not searched"))
        let expiring = FilesystemTools(folders: space.folders, scanClock: .init { { true } }, volumes: FakeVolumes())
        let output = await expiring.handle(ToolCall(name: ToolCatalog.grepName, arguments: ["path": .string(space.writable.path), "pattern": "needle"]))
        #expect(output.text.contains("Partial: the time limit was reached after 0 files."))
    }

    @Test("grep stops at its file ceiling and says so")
    func grepCeiling() async throws {
        let space = try Workspace()
        for index in 0...ToolCatalog.grepFileCeiling { _ = try space.file("f\(index).txt", "x\n") }
        let found = await space.call(ToolCatalog.grepName, ["path": .string(space.writable.path), "pattern": "nothing"])
        #expect(found.notices.contains("The scan stopped after \(ToolCatalog.grepFileCeiling) files; more may exist. Narrow by path or name_pattern."))
    }

    @Test("The timeout errors are within the longest error and say what may have happened")
    func timeoutErrors() {
        let write = ToolError.timedOut(readOnly: false, seconds: 180).message
        #expect(write.contains("may still finish") && write.utf16.count <= ToolStandard.longestError)
        #expect(ToolError.timedOut(readOnly: true, seconds: 180).message.contains("nothing was changed"))
    }
}
