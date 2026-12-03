import Foundation
import Testing

@testable import FilesystemMCPCore

/// The real store against files these tests make in a temporary folder of their own and
/// remove afterwards: what only the disk can show, such as a symbolic link, a refusal by
/// macOS, and a file where a folder is expected. Nothing outside that folder is touched,
/// and nothing is moved to the Trash.
@Suite("System store")
struct SystemStoreTests {

    /// Runs `body` with a new folder holding `scratch/`, which is writable, and removes the
    /// folder afterwards.
    private func withTemporaryFolder(_ body: (String) async throws -> Void) async throws {
        let manager = FileManager.default
        let root = manager.temporaryDirectory
            .appending(path: "TESTING: apple-filesystem-mcp \(UUID().uuidString)")
        try manager.createDirectory(at: root.appending(path: "scratch"), withIntermediateDirectories: true)
        defer {
            // A folder a test locked has to be opened again before it can be removed.
            // Only `scratch/locked` is ever locked, and it is a folder.
            try? manager.setAttributes(
                [.posixPermissions: 0o755], ofItemAtPath: root.appending(path: "scratch/locked").path)
            try? manager.removeItem(at: root)
        }
        try await body(root.path)
    }

    private func call(
        _ tool: String, _ arguments: [String: Value], in root: String
    ) async -> ToolOutput {
        var configuration = Configuration()
        configuration.readRoots = [root]
        configuration.writeRoots = [root + "/scratch"]
        return await FilesystemTools(store: SystemFilesystemStore(), configuration: configuration)
            .handle(ToolCall(name: tool, arguments: arguments))
    }

    @Test("A symbolic link is described and moved as itself, and the file it points at stays")
    func symbolicLinkIsItself() async throws {
        try await withTemporaryFolder { root in
            let scratch = root + "/scratch"
            try "target".write(toFile: scratch + "/target.txt", atomically: true, encoding: .utf8)
            try FileManager.default.createSymbolicLink(
                atPath: scratch + "/link.txt", withDestinationPath: scratch + "/target.txt")

            let stat = await call(ToolCatalog.statName, ["path": .string(scratch + "/link.txt")], in: root)
            #expect(!stat.isError, "\(stat.text)")
            #expect(stat.text.contains("/scratch/link.txt\n"))
            #expect(stat.text.contains("symlink to \(scratch)/target.txt"))

            let moved = await call(
                ToolCatalog.moveName,
                ["from": .string(scratch + "/link.txt"), "to": .string(scratch + "/renamed.txt")], in: root)
            #expect(!moved.isError, "\(moved.text)")
            let destination = try FileManager.default.destinationOfSymbolicLink(atPath: scratch + "/renamed.txt")
            #expect(destination == scratch + "/target.txt")
            #expect(FileManager.default.fileExists(atPath: scratch + "/target.txt"))
        }
    }

    @Test("A link inside the writable folder to a file outside it cannot be moved")
    func linkOutOfScopeIsRefused() async throws {
        try await withTemporaryFolder { root in
            let scratch = root + "/scratch"
            try "kept".write(toFile: root + "/readable.txt", atomically: true, encoding: .utf8)
            try FileManager.default.createSymbolicLink(
                atPath: scratch + "/out.txt", withDestinationPath: root + "/readable.txt")
            let moved = await call(
                ToolCatalog.moveName,
                ["from": .string(scratch + "/out.txt"), "to": .string(scratch + "/kept.txt")], in: root)
            #expect(moved.isError && moved.text.contains("is outside the write scope"), "\(moved.text)")
            #expect(FileManager.default.fileExists(atPath: scratch + "/out.txt"))
        }
    }

    @Test("A path macOS refuses is reported as refused, not as missing")
    func refusalStaysARefusal() async throws {
        try await withTemporaryFolder { root in
            let locked = root + "/scratch/locked"
            try FileManager.default.createDirectory(atPath: locked, withIntermediateDirectories: true)
            try "x".write(toFile: locked + "/inside.txt", atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: locked)

            for (tool, arguments) in [
                (ToolCatalog.statName, ["path": Value.string(locked + "/inside.txt")]),
                (ToolCatalog.readTextName, ["path": .string(locked + "/inside.txt")]),
                (ToolCatalog.listName, ["path": .string(locked)]),
            ] {
                let result = await call(tool, arguments, in: root)
                #expect(result.isError && result.text.hasPrefix("macOS refused access to"), "\(tool): \(result.text)")
            }
        }
    }

    @Test("A file where a folder is made, and a folder where a file is written, are refused")
    func wrongKind() async throws {
        try await withTemporaryFolder { root in
            let scratch = root + "/scratch"
            try "x".write(toFile: scratch + "/file.txt", atomically: true, encoding: .utf8)
            let made = await call(ToolCatalog.makeDirectoryName, ["path": .string(scratch + "/file.txt")], in: root)
            #expect(made.isError && made.text.hasSuffix("is a file, and this tool needs a folder."), "\(made.text)")
            let written = await call(
                ToolCatalog.writeName, ["path": .string(scratch), "content": "x", "overwrite": true], in: root)
            #expect(written.isError && written.text.hasSuffix("is a folder, and this tool needs a file."), "\(written.text)")
        }
    }

    @Test("A PDF is refused by its signature, with the tool that reads it")
    func pdfIsRefused() async throws {
        try await withTemporaryFolder { root in
            try "%PDF-1.7\nplain enough to pass for text\n".write(
                toFile: root + "/synthetic.pdf", atomically: true, encoding: .utf8)
            let result = await call(ToolCatalog.readTextName, ["path": .string(root + "/synthetic.pdf")], in: root)
            #expect(result.isError && result.text.contains("is a PDF") && result.text.contains("pdf_read"))
        }
    }
}
