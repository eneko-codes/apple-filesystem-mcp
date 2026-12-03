import Foundation
import Testing

@testable import FilesystemMCPCore

/// Checks on the advertised surface itself. None of these open a file.
@Suite("Catalogue")
struct CatalogueTests {

    /// Claude Desktop's schema sanitiser drops a property whose `type` is a union such as
    /// `["string", "null"]` and hands the model a bare `{}` in its place. An untyped array
    /// is then serialised to a string before it leaves the client and rejected on arrival.
    /// The fault is invisible until a caller happens to use that field, so the whole
    /// catalogue is walked here rather than trusted to review.
    @Test("No property declares a union type")
    func noUnionTypesInSchemas() {
        for tool in ToolCatalog.all() {
            guard case .object(let schema) = tool.inputSchema,
                case .object(let properties)? = schema["properties"]
            else { continue }
            for (property, definition) in properties {
                guard case .object(let fields) = definition else { continue }
                if case .array = fields["type"] {
                    Issue.record("\(tool.name).\(property) declares a union type")
                }
            }
        }
    }

    /// The annotation is what the client's permission switch and this server's own
    /// time-out message go by, so it is held to what each tool does: with no writable
    /// folder configured, every tool not marked read-only is refused for want of one, and
    /// no tool marked read-only is.
    @Test("A tool is marked read-only exactly when it needs no writable folder")
    func annotationsAreHonest() async throws {
        let store = InMemoryStore { tree in
            tree.file("/invented/scratch/a.txt", "x")
            tree.folder("/invented/scratch/folder")
        }
        let refused = ToolError.noWriteRootsConfigured.message
        for tool in ToolCatalog.all() {
            let schema = try #require(tool.inputSchema.objectValue)
            let required = schema["required"]?.arrayValue?.compactMap(\.stringValue) ?? []
            var arguments: [String: Value] = [:]
            for name in required {
                switch name {
                case "path", "from": arguments[name] = "/invented/scratch/a.txt"
                case "to": arguments[name] = "/invented/scratch/b.txt"
                case "tags": arguments[name] = []
                case "confirm": arguments[name] = true
                default: arguments[name] = "x"
                }
            }
            if tool.name == ToolCatalog.listName || tool.name == ToolCatalog.treeName
                || tool.name == ToolCatalog.grepName
            {
                arguments["path"] = "/invented/scratch/folder"
            }
            let result = await call(tool.name, arguments, store: store, writeRoots: [])
            if tool.annotations.readOnlyHint == true {
                #expect(!result.isError, "\(tool.name): \(result.text)")
            } else {
                #expect(result.isError && result.text == refused, "\(tool.name) is not marked read-only")
            }
        }
    }

    /// Nothing here deletes: `filesystem_trash` and an overwrite both move what they
    /// displace to the Trash, where it can be put back. The one file that touches the disk
    /// is held to that by what it calls, not by what its tools are named.
    @Test("No code path deletes a file for good")
    func noDeleteCall() throws {
        let sources = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "Sources")
        let files = try #require(FileManager.default.enumerator(at: sources, includingPropertiesForKeys: nil))
        var read = 0
        for case let file as URL in files where file.pathExtension == "swift" {
            let text = try String(contentsOf: file, encoding: .utf8)
            read += 1
            for call in ["removeItem(", "unlink(", "rmdir(", "remove("] {
                #expect(!text.contains(call), "\(file.lastPathComponent) calls \(call)")
            }
        }
        #expect(read > 0)
    }
}
