import CryptoKit
import Foundation
import UniformTypeIdentifiers

/// The only file in this repository that touches the real disk.
///
/// Everything above the `FilesystemStore` seam is proven against an in-memory tree. This
/// is the part that cannot be, so it is kept as thin as it can be: no policy, no
/// formatting, no decisions about what is allowed — those all happen above, and by the
/// time a `ScopedPath` reaches any method here it has already passed the allow-list.
public struct SystemFilesystemStore: FilesystemStore {

    /// Computed rather than stored: `FileManager` is not `Sendable`, so it cannot be held
    /// by a type that is. The shared instance is the only one documented as safe to use
    /// from several threads, and nothing here ever wanted a different one.
    private var fileManager: FileManager { .default }

    public init() {}

    // MARK: - Resolution

    /// Expands `~`, standardises away `.` and `..`, and resolves every symlink, the last
    /// component's only with `LastLink.follow`.
    ///
    /// A missing leaf is normal — a write target usually does not exist yet — so
    /// resolution walks up to the deepest ancestor that does exist, canonicalises that,
    /// and re-appends the components below it. Canonicalising only what exists is what
    /// stops a symlinked parent from hiding the real destination from the scope check.
    ///
    /// A component macOS refuses to describe is taken as there, not as missing, so that
    /// the operation itself meets the refusal and reports it as one.
    public func canonicalise(_ path: String, lastLink: LastLink) throws -> CanonicalPath {
        let expanded = (path as NSString).expandingTildeInPath
        // A relative path has no meaning here: the process's working directory is
        // whatever Claude Desktop happened to spawn it in, which is nobody's intent.
        guard expanded.hasPrefix("/") else {
            throw ToolError.badArgument(
                name: "path",
                reason: "'\(ToolStandard.echo(path))' is not absolute. Give a full path, or one starting with ~")
        }
        let standardised = URL(fileURLWithPath: expanded).standardizedFileURL

        if lastLink == .keep, standardised.path != "/" {
            let parent = try canonicalise(
                standardised.deletingLastPathComponent().path, lastLink: .follow)
            let leaf = (parent.path as NSString).appendingPathComponent(standardised.lastPathComponent)
            switch presence(leaf) {
            case .present(let type):
                return CanonicalPath(
                    path: leaf, exists: true, parentExists: true,
                    isDirectory: type == .typeDirectory, isSymbolicLink: type == .typeSymbolicLink)
            case .refused:
                return CanonicalPath(path: leaf, exists: true, parentExists: true)
            case .absent:
                return CanonicalPath(path: leaf, exists: false, parentExists: parent.exists)
            }
        }

        if case .absent = presence(standardised.path) {
            var missing: [String] = []
            var ancestor = standardised
            while ancestor.path != "/" {
                missing.append(ancestor.lastPathComponent)
                ancestor = ancestor.deletingLastPathComponent()
                if case .absent = presence(ancestor.path) { continue }
                let resolved = missing.reversed().reduce(ancestor.resolvingSymlinksInPath()) {
                    $0.appendingPathComponent($1)
                }
                return CanonicalPath(
                    path: resolved.path, exists: false, parentExists: missing.count == 1)
            }
            return CanonicalPath(path: standardised.path, exists: false, parentExists: false)
        }
        let resolved = standardised.resolvingSymlinksInPath().path
        var isDirectory = false
        if case .present(let type) = presence(resolved) { isDirectory = type == .typeDirectory }
        return CanonicalPath(path: resolved, exists: true, parentExists: true, isDirectory: isDirectory)
    }

    /// What is at a path: the link itself when it is one, as `lstat` sees it.
    private enum Presence {
        case absent
        /// macOS would not say, which is not the same as nothing being there.
        case refused
        case present(FileAttributeType)
    }

    private func presence(_ path: String) -> Presence {
        do {
            let type = try fileManager.attributesOfItem(atPath: path)[.type] as? FileAttributeType
            return .present(type ?? .typeUnknown)
        } catch {
            return Self.isMissing(error) ? .absent : .refused
        }
    }

    /// The type of what is at `path`, the link itself when it is one. Nothing there, a
    /// refusal and any other failure are thrown as what they are.
    private func type(at path: String) throws -> FileAttributeType {
        do {
            return try fileManager.attributesOfItem(atPath: path)[.type] as? FileAttributeType
                ?? .typeUnknown
        } catch {
            throw mapError(error, path: path)
        }
    }

    /// Whether something is at `path`. A refusal is thrown, never taken for absence.
    private func itemExists(_ path: String) throws -> Bool {
        do {
            _ = try fileManager.attributesOfItem(atPath: path)
            return true
        } catch where Self.isMissing(error) {
            return false
        } catch {
            throw mapError(error, path: path)
        }
    }

    // MARK: - Status

    public func probe(_ path: String) -> RootState {
        switch presence(path) {
        case .absent: return .missing
        case .refused: return .notPermitted
        case .present(let type) where type != .typeDirectory:
            return fileManager.isReadableFile(atPath: path) ? .reachable : .notPermitted
        case .present: break
        }
        // The only honest test of a TCC-protected folder is to open it: the path exists
        // and is perfectly visible, and the refusal only arrives on the first read.
        do {
            _ = try fileManager.contentsOfDirectory(atPath: path)
            return .reachable
        } catch {
            return Self.isPermissionError(error) ? .notPermitted : .missing
        }
    }

    // MARK: - Reads

    public func list(
        _ path: ScopedPath, includeHidden: Bool, hashCeilingBytes: Int, limit: Int, offset: Int,
        expired: () -> Bool
    ) throws -> FileListing {
        FolderScan.listing(
            children: try folder(path), includeHidden: includeHidden, limit: limit,
            offset: offset, expired: expired
        ) { hashed($0, ceilingBytes: hashCeilingBytes) }
    }

    public func stat(_ path: ScopedPath, hashCeilingBytes: Int) throws -> FileStat {
        let url = URL(fileURLWithPath: path.path)
        let attributes: [FileAttributeKey: Any]
        do {
            attributes = try fileManager.attributesOfItem(atPath: path.path)
        } catch {
            throw mapError(error, path: path.path)
        }
        let entry = hashed(entry(at: url), ceilingBytes: hashCeilingBytes)

        // Optional fields: a value the system will not give is left out of the answer.
        let values = try? url.resourceValues(forKeys: [
            .creationDateKey, .contentTypeKey, .localizedTypeDescriptionKey, .tagNamesKey,
        ])

        var childCount: Int?
        if entry.kind == .directory {
            childCount = (try? fileManager.contentsOfDirectory(atPath: path.path))?.count
        }

        return FileStat(
            entry: entry,
            createdAt: values?.creationDate,
            contentTypeIdentifier: values?.contentType?.identifier,
            kindDescription: values?.localizedTypeDescription,
            ownerName: attributes[.ownerAccountName] as? String,
            posixPermissions: (attributes[.posixPermissions] as? NSNumber)?.intValue,
            isReadableByProcess: fileManager.isReadableFile(atPath: path.path),
            isWritableByProcess: fileManager.isWritableFile(atPath: path.path),
            symlinkDestination: try? fileManager.destinationOfSymbolicLink(atPath: path.path),
            childCount: childCount,
            tags: values?.tagNames ?? [])
    }

    public func tree(
        _ path: ScopedPath, maximumDepth: Int, includeHidden: Bool, limit: Int, offset: Int,
        countCeiling: Int, expired: () -> Bool
    ) throws -> FileTree {
        // No hashing in a tree: it would mean reading every byte under the root, which is
        // a different order of cost from listing names. filesystem_list is where a row
        // carries a hash.
        FolderScan.tree(
            root: path.path, rootChildren: try folder(path), maximumDepth: maximumDepth,
            includeHidden: includeHidden, limit: limit, offset: offset,
            countCeiling: countCeiling, expired: expired, children: children(of:))
    }

    public func read(_ path: ScopedPath, chunkBytes: Int, _ body: (Data) throws -> Bool) throws {
        let url = URL(fileURLWithPath: path.path)
        guard try type(at: path.path) != .typeDirectory else { throw ToolError.notAFile(path: path.path) }

        let handle: FileHandle
        do {
            handle = try FileHandle(forReadingFrom: url)
        } catch {
            throw mapError(error, path: path.path)
        }
        defer { try? handle.close() }

        while true {
            let chunk: Data?
            do {
                chunk = try handle.read(upToCount: chunkBytes)
            } catch {
                throw mapError(error, path: path.path)
            }
            guard let chunk, !chunk.isEmpty, try body(chunk) else { return }
        }
    }

    public func grep(
        _ scope: ScopedPath, expression: NSRegularExpression, nameExpression: NSRegularExpression?,
        limit: Int, offset: Int, maximumFiles: Int, maximumFileBytes: Int, lineWidth: Int,
        expired: () -> Bool
    ) throws -> GrepPage {
        FolderScan.grep(
            rootChildren: try folder(scope), expression: expression, nameExpression: nameExpression,
            limit: limit, offset: offset, maximumFiles: maximumFiles,
            maximumFileBytes: maximumFileBytes, lineWidth: lineWidth, expired: expired,
            children: children(of:),
            contents: { try? Data(contentsOf: URL(fileURLWithPath: $0.path)) })
    }

    public func tags(of path: ScopedPath) throws -> [String] {
        let url = URL(fileURLWithPath: path.path)
        do {
            return try url.resourceValues(forKeys: [.tagNamesKey]).tagNames ?? []
        } catch {
            throw mapError(error, path: path.path)
        }
    }

    // MARK: - Writes

    public func write(_ text: String, to path: ScopedPath, append: Bool) throws -> WriteOutcome {
        let url = URL(fileURLWithPath: path.path)
        var previous: Int?
        if try itemExists(path.path) {
            guard try type(at: path.path) != .typeDirectory else {
                throw ToolError.notAFile(path: path.path)
            }
            previous = (try fileManager.attributesOfItem(atPath: path.path)[.size] as? NSNumber)?.intValue
        }
        let existed = previous != nil
        let data = Data(text.utf8)

        do {
            if append, existed {
                let handle = try FileHandle(forWritingTo: url)
                defer { try? handle.close() }
                try handle.seekToEnd()
                try handle.write(contentsOf: data)
            } else {
                try data.write(to: url, options: .atomic)
            }
        } catch {
            throw mapError(error, path: path.path)
        }

        return WriteOutcome(
            path: path.path, bytesWritten: data.count, created: !existed,
            previousSizeBytes: previous)
    }

    public func edit(
        _ path: ScopedPath, find: String, replace: String, expectedCount: Int, maximumBytes: Int
    ) throws -> EditOutcome {
        let url = URL(fileURLWithPath: path.path)
        guard try type(at: path.path) != .typeDirectory else { throw ToolError.notAFile(path: path.path) }
        // One byte past the maximum is enough to know the file is too large, so a huge
        // file is refused without being read.
        let data: Data
        do {
            let handle = try FileHandle(forReadingFrom: url)
            defer { try? handle.close() }
            data = try handle.read(upToCount: maximumBytes + 1) ?? Data()
        } catch {
            throw mapError(error, path: path.path)
        }
        let edited = try TextEdit.apply(
            to: data, path: path.path, find: find, replace: replace, expectedCount: expectedCount,
            maximumBytes: maximumBytes)
        do {
            try edited.data.write(to: url, options: .atomic)
        } catch {
            throw mapError(error, path: path.path)
        }
        return EditOutcome(
            path: path.path, replacements: edited.replacements, bytesWritten: edited.data.count)
    }

    public func makeDirectory(_ path: ScopedPath, createIntermediates: Bool) throws -> FileStat {
        do {
            try fileManager.createDirectory(
                at: URL(fileURLWithPath: path.path),
                withIntermediateDirectories: createIntermediates)
        } catch let error as NSError where error.code == NSFileWriteFileExistsError {
            // An existing folder is the outcome that was asked for, so it is not an error;
            // a file in its place is.
            guard try type(at: path.path) == .typeDirectory else {
                throw ToolError.notADirectory(path: path.path)
            }
        } catch {
            throw mapError(error, path: path.path)
        }
        return try stat(path, hashCeilingBytes: 0)
    }

    public func move(from source: ScopedPath, to destination: ScopedPath, overwrite: Bool) throws
        -> TransferOutcome
    {
        let replaced = try clearDestination(destination, overwrite: overwrite)
        do {
            try fileManager.moveItem(
                at: URL(fileURLWithPath: source.path),
                to: URL(fileURLWithPath: destination.path))
        } catch {
            throw mapError(error, path: destination.path)
        }
        return TransferOutcome(
            from: source.path, to: destination.path, replacedExisting: replaced)
    }

    public func copy(from source: ScopedPath, to destination: ScopedPath, overwrite: Bool) throws
        -> TransferOutcome
    {
        let replaced = try clearDestination(destination, overwrite: overwrite)
        do {
            try fileManager.copyItem(
                at: URL(fileURLWithPath: source.path),
                to: URL(fileURLWithPath: destination.path))
        } catch {
            throw mapError(error, path: destination.path)
        }
        return TransferOutcome(
            from: source.path, to: destination.path, replacedExisting: replaced)
    }

    public func setTags(_ tags: [String], on path: ScopedPath) throws -> [String] {
        var url = URL(fileURLWithPath: path.path)
        var values = URLResourceValues()
        values.tagNames = tags
        do {
            try url.setResourceValues(values)
            // A fresh URL, because `url` may answer from the values it cached while
            // setting them, and the answer has to be what the file now carries.
            return try URL(fileURLWithPath: path.path).resourceValues(forKeys: [.tagNamesKey])
                .tagNames ?? []
        } catch {
            throw mapError(error, path: path.path)
        }
    }

    public func trash(_ path: ScopedPath) throws -> TrashOutcome {
        var landed: NSURL?
        do {
            // trashItem, never removeItem. There is no code path in this repository that
            // deletes a file, and adding one would break the promise the tool description
            // makes.
            try fileManager.trashItem(at: URL(fileURLWithPath: path.path), resultingItemURL: &landed)
        } catch {
            throw mapError(error, path: path.path)
        }
        return TrashOutcome(
            originalPath: path.path, trashPath: (landed as URL?)?.path)
    }

    // MARK: - Helpers

    private static let entryKeys: Set<URLResourceKey> = [
        .isDirectoryKey, .isRegularFileKey, .isSymbolicLinkKey, .isPackageKey, .fileSizeKey,
        .contentModificationDateKey, .isHiddenKey, .nameKey,
    ]


    /// Everything directly inside a folder, hidden items included, unhashed and in no
    /// order; `nil` when the folder cannot be listed, which a walk counts and says.
    private func children(of directory: String) -> [FileEntry]? {
        let urls = try? fileManager.contentsOfDirectory(
            at: URL(fileURLWithPath: directory), includingPropertiesForKeys: Array(Self.entryKeys))
        return urls?.map(entry(at:))
    }

    /// The folder a tool was pointed at. Unlike a folder met during a walk, failing to
    /// list this one is the tool's error to report, with the reason.
    private func folder(_ path: ScopedPath) throws -> [FileEntry] {
        let url = URL(fileURLWithPath: path.path)
        guard try type(at: path.path) == .typeDirectory else {
            throw ToolError.notADirectory(path: path.path)
        }
        do {
            return try fileManager.contentsOfDirectory(
                at: url, includingPropertiesForKeys: Array(Self.entryKeys)
            ).map(entry(at:))
        } catch {
            throw mapError(error, path: path.path)
        }
    }

    private func entry(at url: URL) -> FileEntry {
        let values = try? url.resourceValues(forKeys: Self.entryKeys)

        let kind: FileKind
        if values?.isSymbolicLink == true {
            // A symlink that resolves is reported as whatever it points at, because that
            // is what reading it would give you. Only a dangling one is worth flagging.
            var isDirectory: ObjCBool = false
            if fileManager.fileExists(atPath: url.path, isDirectory: &isDirectory) {
                kind = isDirectory.boolValue ? .directory : .file
            } else {
                kind = .brokenSymlink
            }
        } else if values?.isDirectory == true {
            kind = .directory
        } else if values?.isRegularFile == true {
            kind = .file
        } else {
            kind = .other
        }

        return FileEntry(
            path: url.path, name: values?.name ?? url.lastPathComponent, kind: kind,
            sizeBytes: values?.fileSize ?? 0, modifiedAt: values?.contentModificationDate,
            isHidden: values?.isHidden ?? false,
            isSymbolicLink: values?.isSymbolicLink ?? false, isPackage: values?.isPackage ?? false)
    }

    private func hashed(_ entry: FileEntry, ceilingBytes: Int) -> FileEntry {
        FolderScan.hashed(entry, ceilingBytes: ceilingBytes) {
            Self.contentHash(of: URL(fileURLWithPath: $0.path))
        }
    }

    /// The first `ToolCatalog.contentHashCharacters` hex characters of the file's SHA-256, read in chunks so a large file does
    /// not have to fit in memory to be identified. `nil` when the file cannot be read to
    /// its end, which the row shows as unreadable: the hash of part of a file would claim
    /// that two different files hold the same bytes.
    static func contentHash(of url: URL) -> String? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        var digest = SHA256()
        do {
            while let chunk = try handle.read(upToCount: ToolCatalog.readChunkBytes), !chunk.isEmpty {
                digest.update(data: chunk)
            }
        } catch {
            return nil
        }
        return digest.finalize().map { String(format: "%02x", $0) }.joined()
            .prefix(ToolCatalog.contentHashCharacters).description
    }

    /// Returns whether something was removed. An existing destination is moved to the
    /// Trash rather than deleted, so "overwrite" still leaves the old copy recoverable.
    private func clearDestination(_ destination: ScopedPath, overwrite: Bool) throws -> Bool {
        guard try itemExists(destination.path) else { return false }
        guard overwrite else { throw ToolError.alreadyExists(path: destination.path) }
        do {
            try fileManager.trashItem(
                at: URL(fileURLWithPath: destination.path), resultingItemURL: nil)
        } catch {
            throw mapError(error, path: destination.path)
        }
        return true
    }

    /// Nothing at the path, in any of the forms Foundation reports it.
    static func isMissing(_ error: Error) -> Bool {
        let nsError = error as NSError
        if nsError.domain == NSCocoaErrorDomain,
            nsError.code == NSFileNoSuchFileError || nsError.code == NSFileReadNoSuchFileError
        {
            return true
        }
        let posix = nsError.domain == NSPOSIXErrorDomain
            ? nsError : nsError.userInfo[NSUnderlyingErrorKey] as? NSError
        guard let posix, posix.domain == NSPOSIXErrorDomain else { return false }
        return posix.code == Int(ENOENT) || posix.code == Int(ENOTDIR)
    }

    static func isPermissionError(_ error: Error) -> Bool {
        let nsError = error as NSError
        if nsError.domain == NSCocoaErrorDomain,
            nsError.code == NSFileReadNoPermissionError || nsError.code == NSFileWriteNoPermissionError
        {
            return true
        }
        let posix = nsError.domain == NSPOSIXErrorDomain
            ? nsError : nsError.userInfo[NSUnderlyingErrorKey] as? NSError
        guard let posix, posix.domain == NSPOSIXErrorDomain else { return false }
        return posix.code == Int(EACCES) || posix.code == Int(EPERM)
    }

    /// Turns a Cocoa error into one that says how to fix it. A raw
    /// "Operation not permitted" is the single most confusing thing this server can emit,
    /// because it looks like a bug in the allow-list and is actually TCC.
    private func mapError(_ error: Error, path: String) -> ToolError {
        if let toolError = error as? ToolError { return toolError }
        if Self.isPermissionError(error) {
            return .permissionDenied(path: path, detail: error.localizedDescription)
        }
        if Self.isMissing(error) { return .notFound(path: path) }
        let nsError = error as NSError
        if nsError.domain == NSCocoaErrorDomain, nsError.code == NSFileWriteFileExistsError {
            return .alreadyExists(path: path)
        }
        return .storeFailure(error.localizedDescription)
    }
}
