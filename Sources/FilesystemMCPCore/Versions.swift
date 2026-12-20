import Foundation
import Synchronization

struct Unchecked<Wrapped>: @unchecked Sendable {
    let value: Wrapped
}

enum Versions {

    static let handleCapacity = 5_000

    private struct Entry {
        let handle: String
        let item: String
        let identifier: Unchecked<any NSCoding>
    }

    private struct Registry {
        var counter = 0
        var entries: [Entry] = []
    }

    private static let registry = Mutex(Registry())

    static func handle(for version: NSFileVersion, item: URL) -> String {
        let identifier = version.persistentIdentifier
        return registry.withLock { registry in
            if let known = registry.entries.first(where: {
                $0.item == item.path && ($0.identifier.value as AnyObject).isEqual(identifier as AnyObject)
            }) {
                return known.handle
            }
            registry.counter += 1
            let handle = "\(item.lastPathComponent)#version-\(registry.counter)"
            registry.entries.append(Entry(handle: handle, item: item.path, identifier: Unchecked(value: identifier)))
            if registry.entries.count > handleCapacity { registry.entries.removeFirst() }
            return handle
        }
    }

    static func version(at url: URL, handle: String) throws -> NSFileVersion {
        let identifier = registry.withLock { registry in
            registry.entries.first { $0.handle == handle && $0.item == url.path }?.identifier
        }
        guard let identifier, let version = NSFileVersion.version(itemAt: url, forPersistentIdentifier: identifier.value)
        else {
            throw ToolError.badArgument(
                name: "versionIdentifier",
                reason: "no version of this item has that identifier, or this server restarted since it was listed. List the versions again with \(ToolCatalog.listVersionsName)")
        }
        return version
    }

    static func row(_ version: NSFileVersion, kind: String?, item: URL, render: Render) -> Value {
        var row: [String: Value] = [
            "versionIdentifier": .string(handle(for: version, item: item)),
            "localizedName": Render.text(version.localizedName),
            "localizedNameOfSavingComputer": Render.text(version.localizedNameOfSavingComputer),
            "originatorNameComponents": render.value(version.originatorNameComponents),
            "modificationDate": render.date(version.modificationDate),
            "isConflict": .bool(version.isConflict), "isResolved": .bool(version.isResolved),
            "isDiscardable": .bool(version.isDiscardable),
            "hasLocalContents": .bool(version.hasLocalContents),
            "hasThumbnail": .bool(version.hasThumbnail),
        ]
        if let kind { row["kind"] = .string(kind) }
        return .object(row)
    }

    static func nonlocal(_ url: URL) async throws -> [NSFileVersion] {
        let fetched: Unchecked<[NSFileVersion]> = try await withCheckedThrowingContinuation {
            continuation in
            NSFileVersion.getNonlocalVersionsOfItem(at: url) { versions, error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume(returning: Unchecked(value: versions ?? []))
                }
            }
        }
        return fetched.value
    }

    static func all(_ url: URL, kinds: [String]) async throws -> [(kind: String, version: NSFileVersion)] {
        var rows: [(String, NSFileVersion)] = []
        if kinds.contains("current"), let current = NSFileVersion.currentVersionOfItem(at: url) {
            rows.append(("current", current))
        }
        if kinds.contains("other") {
            rows += (NSFileVersion.otherVersionsOfItem(at: url) ?? []).map { ("other", $0) }
        }
        if kinds.contains("unresolvedConflict") {
            rows += (NSFileVersion.unresolvedConflictVersionsOfItem(at: url) ?? []).map {
                ("unresolvedConflict", $0)
            }
        }
        if kinds.contains("nonlocal") {
            do {
                rows += try await nonlocal(url).map { ("nonlocal", $0) }
            } catch {
                throw ToolError.badArgument(
                    name: "kinds",
                    reason: "nonlocal asks the file provider for versions held only in the cloud, and it has none for this item. Leave nonlocal out")
            }
        }
        return rows
    }

    static func coordinatedWrite<Result>(
        _ url: URL, options: NSFileCoordinator.WritingOptions = [], _ body: (URL) throws -> Result
    ) throws -> Result {
        var coordinationError: NSError?
        var outcome: Swift.Result<Result, Error>?
        NSFileCoordinator(filePresenter: nil).coordinate(
            writingItemAt: url, options: options, error: &coordinationError
        ) { coordinated in
            outcome = Swift.Result { try body(coordinated) }
        }
        if let coordinationError { throw coordinationError }
        guard let outcome else {
            throw ToolError.storeFailure("file coordination did not run")
        }
        return try outcome.get()
    }
}

enum Ubiquity {

    static let stateKeys: [(name: String, key: URLResourceKey)] = [
        ("isUbiquitousItem", .isUbiquitousItemKey),
        ("ubiquitousItemDownloadingStatus", .ubiquitousItemDownloadingStatusKey),
        ("ubiquitousItemIsDownloading", .ubiquitousItemIsDownloadingKey),
        ("ubiquitousItemIsUploading", .ubiquitousItemIsUploadingKey),
    ]

    static func state(_ url: URL, render: Render, only names: [String]? = nil) -> [String: Value] {
        let keys = stateKeys.filter { names?.contains($0.name) ?? true }
        return (try? ResourceKeys.read(URL(fileURLWithPath: url.path), keys: keys, render: render)) ?? [:]
    }
}
