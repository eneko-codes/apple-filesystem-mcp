import Foundation

/// A canonical path — `~` expanded, `..` removed, every symlink resolved — that has
/// already been checked against the allow-list for the access it was resolved for.
///
/// The initialiser is `fileprivate`, so the only code in the whole module that can mint
/// one is `PathScope` below. A store method therefore cannot be reached with a path
/// nobody vetted: forgetting the check is a compile error rather than an escape, and the
/// tests cannot skip past the guard either.
public struct ScopedPath: Sendable, Equatable, Hashable {
    public let path: String
    /// Whether the leaf existed at the moment it was resolved. A write target normally
    /// does not, which is why resolution has to tolerate it.
    public let exists: Bool
    /// Whether the folder that would hold the leaf existed at that moment.
    public let parentExists: Bool
    /// Whether the leaf was a folder at that moment.
    public let isDirectory: Bool

    fileprivate init(_ canonical: CanonicalPath, path: String) {
        self.path = path
        self.exists = canonical.exists
        self.parentExists = canonical.parentExists
        self.isDirectory = canonical.isDirectory
    }
}

/// The two allow-lists, enforced.
///
/// This is the whole point of the server, so it is one small file with one exported
/// operation: turn a string the model wrote into a `ScopedPath`, or refuse. Because
/// `ScopedPath`'s initialiser is fileprivate to *this* file, no other code in the module
/// can fabricate one — a store method that takes a path can only ever be handed a path
/// that came through here.
///
/// The order matters and is not negotiable: **canonicalise first, then compare.**
/// Comparing the raw string would let `~/Documents/../../../etc` and a symlink pointing
/// out of the tree both pass a prefix test while landing somewhere else entirely.
public struct PathScope: Sendable {
    private let store: any FilesystemStore
    /// Roots as configured, kept for error messages: the person recognises what they
    /// typed, not its canonical form.
    private let configuredReadRoots: [String]
    private let configuredWriteRoots: [String]
    /// The same roots canonicalised once, which is what every containment test uses.
    /// `/tmp` is a symlink to `/private/tmp` on macOS, so a root compared raw would
    /// reject every path resolved through it.
    private let readRoots: [String]
    private let writeRoots: [String]

    public init(configuration: Configuration, store: any FilesystemStore) {
        self.store = store
        self.configuredReadRoots = configuration.readRoots
        self.configuredWriteRoots = configuration.writeRoots
        self.readRoots = configuration.readRoots.compactMap { Self.canonicalRoot($0, store: store) }
        self.writeRoots = configuration.writeRoots.compactMap {
            Self.canonicalRoot($0, store: store)
        }
    }

    /// A root that cannot be canonicalised is dropped rather than kept raw. Keeping it
    /// would mean comparing against a string no real path can ever match, which reads as
    /// a scope that exists and silently governs nothing.
    private static func canonicalRoot(_ path: String, store: any FilesystemStore) -> String? {
        guard let canonical = try? store.canonicalise(path, lastLink: .follow) else { return nil }
        return normalise(canonical.path)
    }

    /// Drops a trailing slash so `/Users/x/Docs/` and `/Users/x/Docs` are one root. The
    /// filesystem root itself keeps its slash — there is nothing left to drop.
    private static func normalise(_ path: String) -> String {
        guard path.count > 1, path.hasSuffix("/") else { return path }
        return String(path.dropLast())
    }

    /// True when `candidate` is the root itself or lies underneath it.
    ///
    /// The separator in the prefix is what stops `/Users/user/Documents-old` from
    /// matching the root `/Users/user/Documents`. A bare `hasPrefix` is the classic way
    /// this check is got wrong.
    static func contains(root: String, candidate: String) -> Bool {
        if candidate == root { return true }
        let boundary = root.hasSuffix("/") ? root : root + "/"
        return candidate.hasPrefix(boundary)
    }

    public var hasReadRoots: Bool { !readRoots.isEmpty }
    public var hasWriteRoots: Bool { !writeRoots.isEmpty }

    /// Write roots that lie outside every read root. Each one governs nothing, because a
    /// write also has to satisfy the read check; `filesystem_status` reports them rather
    /// than letting the person find out from a refusal that names the folder they
    /// configured.
    public var strandedWriteRoots: [String] {
        writeRoots.filter { root in !readRoots.contains { Self.contains(root: $0, candidate: root) } }
    }

    /// Canonicalise, then check. The only door to a `ScopedPath`.
    ///
    /// With `LastLink.keep` the path is the link itself, and a link is checked twice: where
    /// it is, and where it points, both for `access`. A link inside the scope therefore
    /// never reaches anything outside it, whether the tool acts on the link or on what it
    /// points at.
    public func resolve(
        _ raw: String, for access: Access, lastLink: LastLink = .follow
    ) throws -> ScopedPath {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw ToolError.badArgument(name: "path", reason: "it is empty")
        }
        guard hasReadRoots else { throw ToolError.noReadRootsConfigured }
        if access == .write, !hasWriteRoots { throw ToolError.noWriteRootsConfigured }

        let canonical = try store.canonicalise(trimmed, lastLink: lastLink)
        let path = Self.normalise(canonical.path)
        try check(path, requested: trimmed, for: access)
        if canonical.isSymbolicLink {
            let target = try store.canonicalise(trimmed, lastLink: .follow)
            try check(Self.normalise(target.path), requested: trimmed, for: access)
        }
        return ScopedPath(canonical, path: path)
    }

    private func check(_ path: String, requested trimmed: String, for access: Access) throws {
        guard readRoots.contains(where: { Self.contains(root: $0, candidate: path) }) else {
            throw ToolError.pathOutOfScope(
                requested: trimmed, resolved: path, access: .read,
                readRoots: configuredReadRoots, writeRoots: configuredWriteRoots)
        }
        // A write must clear both lists. Checking read first is deliberate: it makes the
        // error name the outer boundary that was crossed rather than the inner one.
        if access == .write,
            !writeRoots.contains(where: { Self.contains(root: $0, candidate: path) })
        {
            throw ToolError.pathOutOfScope(
                requested: trimmed, resolved: path, access: .write,
                readRoots: configuredReadRoots, writeRoots: configuredWriteRoots)
        }
    }

    /// Probes every configured root, for `filesystem_status`. The canonical form is
    /// carried alongside when it differs, because a symlinked root governs a subtree
    /// nobody typed and that is worth seeing before it surprises someone.
    public func probeRoots() -> [RootProbe] {
        let stranded = Set(strandedWriteRoots)
        func probes(_ configured: [String], _ access: Access) -> [RootProbe] {
            configured.map { raw in
                let canonical = (try? store.canonicalise(raw, lastLink: .follow)).map { Self.normalise($0.path) }
                return RootProbe(
                    path: raw, access: access, state: store.probe(canonical ?? raw),
                    canonicalPath: canonical == raw ? nil : canonical,
                    isStranded: access == .write && canonical.map(stranded.contains) == true)
            }
        }
        return probes(configuredReadRoots, .read) + probes(configuredWriteRoots, .write)
    }
}
