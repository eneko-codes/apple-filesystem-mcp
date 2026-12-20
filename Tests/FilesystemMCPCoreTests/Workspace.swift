import Foundation
import Testing

@testable import FilesystemMCPCore

struct Call {
    let text: String
    let isError: Bool
    var output = ToolOutput(text: "", objects: [])

    var notices: String {
        guard let first = text.first, first != "{", first != "[" else { return "" }
        return String(text[..<(text.range(of: "\n\n")?.lowerBound ?? text.endIndex)])
    }

    var json: Any {
        let body: Substring
        if let first = text.first, first == "{" || first == "[" {
            body = Substring(text)
        } else if let split = text.range(of: "\n\n") {
            body = text[split.upperBound...]
        } else {
            body = Substring(text)
        }
        return (try? JSONSerialization.jsonObject(with: Data(body.utf8), options: [.fragmentsAllowed])) ?? NSNull()
    }

    var object: [String: Any] { json as? [String: Any] ?? [:] }
    var rows: [[String: Any]] { json as? [[String: Any]] ?? object["versions"] as? [[String: Any]] ?? [] }
}

final class FakeVolumes: VolumeControlling, @unchecked Sendable {
    private let lock = NSLock()
    private var known: [String: VolumeFacts]
    private var calls: [(path: String, options: FileManager.UnmountOptions)] = []

    init(_ volumes: [VolumeFacts] = []) {
        known = Dictionary(uniqueKeysWithValues: volumes.map { ($0.mountPoint, $0) })
    }

    func register(_ volume: VolumeFacts) { lock.withLock { known[volume.mountPoint] = volume } }

    var unmounted: [String] { lock.withLock { calls.map(\.path) } }
    var lastOptions: FileManager.UnmountOptions? { lock.withLock { calls.last?.options } }

    func volume(mountedAt path: String) -> VolumeFacts? { lock.withLock { known[path] } }

    func unmount(at url: URL, options: FileManager.UnmountOptions) async throws {
        lock.withLock {
            calls.append((url.path, options))
            known[url.path] = nil
        }
    }
}

final class Workspace: @unchecked Sendable {
    let root: URL
    let desktop: URL
    let documents: URL
    let code: URL
    let downloads: URL
    let readable: URL
    let writable: URL
    let outside: URL
    let folders: [ReachableFolder]
    let volumes: FakeVolumes
    let tools: FilesystemTools

    init(volumes: FakeVolumes = FakeVolumes()) throws {
        let base = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("TESTING: filesystem-mcp-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        root = base.resolvingSymlinksInPath()
        desktop = root.appendingPathComponent("Desktop")
        documents = root.appendingPathComponent("Documents")
        code = root.appendingPathComponent("Code")
        downloads = root.appendingPathComponent("Downloads")
        readable = documents
        writable = documents.appendingPathComponent("work")
        outside = root.appendingPathComponent("outside")
        self.volumes = volumes
        for folder in [desktop, documents, code, downloads, writable, outside] {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        }
        folders = Folders.reachable(home: root.path)
        tools = FilesystemTools(folders: folders, timeZone: TimeZone(identifier: "UTC")!, timeout: .seconds(45), volumes: volumes)
    }

    deinit { try? FileManager.default.removeItem(at: root) }

    func file(_ name: String, in folder: URL? = nil, _ contents: String = "invented text\n") throws -> URL {
        let url = (folder ?? writable).appendingPathComponent(name)
        try Data(contents.utf8).write(to: url)
        return url
    }

    private static let naming: Set<String> = [
        ToolCatalog.moveItemName, ToolCatalog.renameItemName, ToolCatalog.replaceItemName, ToolCatalog.trashItemName,
        ToolCatalog.removeItemName, ToolCatalog.unmountVolumeName, ToolCatalog.replaceVersionName,
        ToolCatalog.removeVersionName, ToolCatalog.replaceWithLatestRemoteVersionName,
        ToolCatalog.uploadLocalVersionName,
    ]

    func call(_ name: String, _ arguments: [String: Value] = [:], naming: Bool = true) async -> Call {
        var given = arguments
        let needsName =
            Self.naming.contains(name)
            || (name == ToolCatalog.writeName && (arguments["overwrite"]?.boolValue == true || arguments["offset"] != nil))
        if naming, needsName, given["expected_name"] == nil,
            let subject = (given["path"] ?? given["at"])?.stringValue
        {
            given["expected_name"] = .string(URL(fileURLWithPath: subject).lastPathComponent)
        }
        let output = await tools.handle(ToolCall(name: name, arguments: given))
        var text = ""
        for block in output.content {
            if case .text(let part) = block { text += part }
        }
        return Call(text: text, isError: output.isError, output: output)
    }

    func directory(_ name: String) throws -> URL {
        let url = writable.appendingPathComponent(name)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    func entries(_ folder: URL) -> [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []).sorted()
    }

    func exists(_ url: URL) -> Bool {
        (try? FileManager.default.attributesOfItem(atPath: url.path)) != nil
    }
}
