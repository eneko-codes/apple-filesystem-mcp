import Foundation
import Synchronization

@testable import FilesystemMCPCore

/// An invented folder tree held in memory. No file in it exists anywhere.
///
/// It lists folders and serves bytes; the walks, the paging, the hashing ceiling, the stops
/// and the checks of an edit are the real ones in `FolderScan`, `TextReader` and
/// `TextEdit`, the same code `SystemFilesystemStore` runs. The write methods change nothing
/// and answer with a plausible outcome, which is all a test of what a tool says needs.
struct InMemoryStore: FilesystemStore {

    struct Item {
        var kind: FileKind = .file
        var data = Data()
        var isHidden = false
        var isSymbolicLink = false
        var isPackage = false
        var tags: [String] = []
        /// Reported instead of `data.count`, for a file that only has to look large.
        var statedSize: Int?
        /// A folder that cannot be listed or a file that cannot be opened, as one macOS
        /// refuses.
        var isUnreadable = false
        /// Where a symbolic link made with `Builder.link` points.
        var linkTarget: String?
    }

    /// Fills a tree. Parent folders are made as needed.
    final class Builder {
        fileprivate var items: [String: Item] = ["/": Item(kind: .directory)]

        func folder(
            _ path: String, hidden: Bool = false, symbolicLink: Bool = false, package: Bool = false,
            unreadable: Bool = false
        ) {
            parents(of: path)
            items[path] = Item(
                kind: .directory, isHidden: hidden, isSymbolicLink: symbolicLink, isPackage: package,
                isUnreadable: unreadable)
        }

        func file(
            _ path: String, _ text: String = "", hidden: Bool = false, symbolicLink: Bool = false,
            tags: [String] = [], statedSize: Int? = nil, unreadable: Bool = false
        ) {
            file(
                path, data: Data(text.utf8), hidden: hidden, symbolicLink: symbolicLink, tags: tags,
                statedSize: statedSize, unreadable: unreadable)
        }

        func file(
            _ path: String, data: Data, hidden: Bool = false, symbolicLink: Bool = false,
            tags: [String] = [], statedSize: Int? = nil, unreadable: Bool = false
        ) {
            parents(of: path)
            items[path] = Item(
                data: data, isHidden: hidden, isSymbolicLink: symbolicLink, tags: tags,
                statedSize: statedSize, isUnreadable: unreadable)
        }

        /// A symbolic link at `path` to `target`, which need not exist.
        func link(_ path: String, to target: String) {
            parents(of: path)
            items[path] = Item(isSymbolicLink: true, linkTarget: target)
        }

        private func parents(of path: String) {
            var parent = (path as NSString).deletingLastPathComponent
            while parent != "/", items[parent] == nil {
                items[parent] = Item(kind: .directory)
                parent = (parent as NSString).deletingLastPathComponent
            }
        }
    }

    /// Counts calls from inside the store, which is a value and cannot count for itself.
    final class Counter: Sendable {
        private let count = Mutex(0)
        var value: Int { count.withLock { $0 } }
        @discardableResult func next() -> Int {
            count.withLock {
                $0 += 1
                return $0
            }
        }
    }

    private let items: [String: Item]
    private let childrenByFolder: [String: [FileEntry]]
    /// How many files were hashed, so a test can see that only a page's rows are read.
    let hashed = Counter()
    /// Seconds every call waits before answering, for the tests of the deadline.
    var delay: TimeInterval = 0

    init(_ fill: (Builder) -> Void = { _ in }) {
        let builder = Builder()
        fill(builder)
        let items = builder.items
        self.items = items
        var children: [String: [FileEntry]] = [:]
        // Deliberately not in name order: the order of a listing is the scan's to make.
        for path in items.keys.sorted(by: >) where path != "/" {
            guard let item = items[path] else { continue }
            children[(path as NSString).deletingLastPathComponent, default: []]
                .append(Self.entry(path, item, in: items))
        }
        childrenByFolder = children
    }

    private static let modified = Date(timeIntervalSince1970: 1_800_000_000)

    /// A link is described as what it points at, as the real store describes one, or as
    /// broken when that is not there.
    private static func entry(_ path: String, _ item: Item, in items: [String: Item]) -> FileEntry {
        var described = item
        if let target = item.linkTarget {
            described = items[normalised(target)] ?? Item(kind: .brokenSymlink)
        }
        return FileEntry(
            path: path, name: (path as NSString).lastPathComponent, kind: described.kind,
            sizeBytes: described.statedSize ?? described.data.count, modifiedAt: modified,
            isHidden: item.isHidden, isSymbolicLink: item.isSymbolicLink, isPackage: described.isPackage)
    }

    private func wait() {
        if delay > 0 { Thread.sleep(forTimeInterval: delay) }
    }

    private func item(_ path: ScopedPath) throws -> Item {
        guard let item = items[path.path] else { throw ToolError.notFound(path: path.path) }
        return item
    }

    private func folder(_ path: ScopedPath) throws {
        guard try item(path).kind == .directory else { throw ToolError.notADirectory(path: path.path) }
    }

    // MARK: Resolution and status

    /// Follows each link on the way, the last one only with `LastLink.follow`.
    func canonicalise(_ path: String, lastLink: LastLink) throws -> CanonicalPath {
        let components = normalised(path).split(separator: "/").map(String.init)
        var resolved = "/"
        for (index, component) in components.enumerated() {
            resolved = (resolved as NSString).appendingPathComponent(component)
            let isLast = index == components.count - 1
            if let target = items[resolved]?.linkTarget, !(isLast && lastLink == .keep) {
                resolved = normalised(target)
            }
        }
        let item = items[resolved]
        return CanonicalPath(
            path: resolved, exists: item != nil,
            parentExists: items[(resolved as NSString).deletingLastPathComponent] != nil,
            isDirectory: item?.kind == .directory && item?.linkTarget == nil,
            isSymbolicLink: item?.linkTarget != nil)
    }

    /// What a walk gets for a folder it opens: `nil` for one that cannot be listed.
    private func children(_ folder: String) -> [FileEntry]? {
        items[folder]?.isUnreadable == true ? nil : childrenByFolder[folder] ?? []
    }

    /// A stand-in for the content hash: the size, which is enough to tell rows apart.
    private func hashing(_ entry: FileEntry, ceilingBytes: Int) -> FileEntry {
        FolderScan.hashed(entry, ceilingBytes: ceilingBytes) { entry in
            hashed.next()
            return items[entry.path]?.isUnreadable == true
                ? nil : fakeHash(entry.sizeBytes)
        }
    }

    func probe(_ path: String) -> RootState {
        wait()
        return items[path] == nil ? .missing : .reachable
    }

    // MARK: Reads

    func list(
        _ path: ScopedPath, includeHidden: Bool, hashCeilingBytes: Int, limit: Int, offset: Int,
        expired: () -> Bool
    ) throws -> FileListing {
        wait()
        try folder(path)
        return FolderScan.listing(
            children: childrenByFolder[path.path] ?? [], includeHidden: includeHidden, limit: limit,
            offset: offset, expired: expired
        ) { hashing($0, ceilingBytes: hashCeilingBytes) }
    }

    func stat(_ path: ScopedPath, hashCeilingBytes: Int) throws -> FileStat {
        let item = try item(path)
        return FileStat(
            entry: hashing(Self.entry(path.path, item, in: items), ceilingBytes: hashCeilingBytes),
            symlinkDestination: item.linkTarget, tags: item.tags)
    }

    func tree(
        _ path: ScopedPath, maximumDepth: Int, includeHidden: Bool, limit: Int, offset: Int,
        countCeiling: Int, expired: () -> Bool
    ) throws -> FileTree {
        try folder(path)
        return FolderScan.tree(
            root: path.path, rootChildren: childrenByFolder[path.path] ?? [],
            maximumDepth: maximumDepth, includeHidden: includeHidden, limit: limit,
            offset: offset, countCeiling: countCeiling, expired: expired,
            children: children)
    }

    func read(_ path: ScopedPath, chunkBytes: Int, _ body: (Data) throws -> Bool) throws {
        let item = try item(path)
        guard item.kind != .directory else { throw ToolError.notAFile(path: path.path) }
        var start = 0
        while start < item.data.count {
            let end = min(start + chunkBytes, item.data.count)
            guard try body(item.data.subdata(in: start..<end)) else { return }
            start = end
        }
    }

    func grep(
        _ scope: ScopedPath, expression: NSRegularExpression, nameExpression: NSRegularExpression?,
        limit: Int, offset: Int, maximumFiles: Int, maximumFileBytes: Int, lineWidth: Int,
        expired: () -> Bool
    ) throws -> GrepPage {
        try folder(scope)
        return FolderScan.grep(
            rootChildren: childrenByFolder[scope.path] ?? [], expression: expression, nameExpression: nameExpression, limit: limit,
            offset: offset, maximumFiles: maximumFiles, maximumFileBytes: maximumFileBytes,
            lineWidth: lineWidth, expired: expired,
            children: children,
            contents: { items[$0.path].flatMap { $0.isUnreadable ? nil : $0.data } })
    }

    func tags(of path: ScopedPath) throws -> [String] {
        try item(path).tags
    }

    // MARK: Writes, which change nothing

    func write(_ text: String, to path: ScopedPath, append: Bool) throws -> WriteOutcome {
        guard items[path.path]?.kind != .directory else { throw ToolError.notAFile(path: path.path) }
        return WriteOutcome(
            path: path.path, bytesWritten: text.utf8.count, created: items[path.path] == nil,
            previousSizeBytes: items[path.path]?.data.count)
    }

    func edit(
        _ path: ScopedPath, find: String, replace: String, expectedCount: Int, maximumBytes: Int
    ) throws -> EditOutcome {
        let item = try item(path)
        guard item.kind != .directory else { throw ToolError.notAFile(path: path.path) }
        // A file that only states a large size is as large as it says.
        let data = item.statedSize.map { Data(count: $0) } ?? item.data
        let edited = try TextEdit.apply(
            to: data, path: path.path, find: find, replace: replace, expectedCount: expectedCount,
            maximumBytes: maximumBytes)
        return EditOutcome(path: path.path, replacements: edited.replacements, bytesWritten: edited.data.count)
    }

    func makeDirectory(_ path: ScopedPath, createIntermediates: Bool) throws -> FileStat {
        if let there = items[path.path], there.kind != .directory {
            throw ToolError.notADirectory(path: path.path)
        }
        let entry = FileEntry(
            path: path.path, name: (path.path as NSString).lastPathComponent, kind: .directory, sizeBytes: 0,
            modifiedAt: Self.modified, isHidden: false)
        return FileStat(entry: entry, tags: items[path.path]?.tags ?? [])
    }

    func move(from source: ScopedPath, to destination: ScopedPath, overwrite: Bool) throws
        -> TransferOutcome
    {
        wait()
        return try transferred(from: source, to: destination, overwrite: overwrite)
    }

    func copy(from source: ScopedPath, to destination: ScopedPath, overwrite: Bool) throws
        -> TransferOutcome
    {
        wait()
        return try transferred(from: source, to: destination, overwrite: overwrite)
    }

    /// What a move or a copy would answer. Something at the destination is replaced only
    /// with `overwrite`, as the real store does.
    private func transferred(from source: ScopedPath, to destination: ScopedPath, overwrite: Bool) throws
        -> TransferOutcome
    {
        let occupied = items[destination.path] != nil
        if occupied, !overwrite { throw ToolError.alreadyExists(path: destination.path) }
        return TransferOutcome(from: source.path, to: destination.path, replacedExisting: occupied)
    }

    func setTags(_ tags: [String], on path: ScopedPath) throws -> [String] { tags }

    func trash(_ path: ScopedPath) throws -> TrashOutcome {
        TrashOutcome(originalPath: path.path, trashPath: "/invented/.Trash/\((path.path as NSString).lastPathComponent)")
    }
}

/// `path` with `~` expanded and `.` and `..` removed, worked out from the text alone:
/// `NSString.standardizingPath` would look at the disk to resolve links.
func normalised(_ path: String) -> String {
    var parts: [Substring] = []
    for part in (path as NSString).expandingTildeInPath.split(separator: "/") {
        switch part {
        case ".": continue
        case "..": _ = parts.popLast()
        default: parts.append(part)
        }
    }
    return "/" + parts.joined(separator: "/")
}

/// The content hash the in-memory store gives a file of `size` bytes: the size in hex, as
/// long as a real one.
func fakeHash(_ size: Int) -> String {
    String(format: "%0\(ToolCatalog.contentHashCharacters)llx", UInt64(size))
}

/// Calls one tool against an invented tree. Everything under `/invented` may be read, and
/// `/invented/scratch` may be written, unless the test says otherwise.
func call(
    _ tool: String, _ arguments: [String: Value] = [:], store: InMemoryStore,
    readRoots: [String] = ["/invented"], writeRoots: [String] = ["/invented/scratch"],
    timeout: Duration = FilesystemTools.defaultTimeout,
    scanClock: FilesystemTools.ScanClock? = nil
) async -> ToolOutput {
    var configuration = Configuration()
    configuration.readRoots = readRoots
    configuration.writeRoots = writeRoots
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
    let tools = FilesystemTools(
        store: store, configuration: configuration, calendar: calendar, timeout: timeout,
        scanClock: scanClock ?? FilesystemTools.ScanClock { { false } })
    return await tools.handle(ToolCall(name: tool, arguments: arguments))
}

/// A scan clock that runs out after it has been asked `checks` times.
func expiring(after checks: Int) -> FilesystemTools.ScanClock {
    FilesystemTools.ScanClock {
        let asked = InMemoryStore.Counter()
        return { asked.next() > checks }
    }
}
