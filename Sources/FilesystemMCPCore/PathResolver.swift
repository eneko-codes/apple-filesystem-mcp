import Foundation

public enum LastLink: Sendable, Equatable {
    case follow
    case keep
}

public struct ResolvedPath: Sendable, Equatable, Hashable {
    public let path: String
    public let exists: Bool
    public let parentExists: Bool
    public let isDirectory: Bool
    public let isSymbolicLink: Bool

    public init(
        path: String, exists: Bool, parentExists: Bool, isDirectory: Bool = false,
        isSymbolicLink: Bool = false
    ) {
        self.path = path
        self.exists = exists
        self.parentExists = parentExists
        self.isDirectory = isDirectory
        self.isSymbolicLink = isSymbolicLink
    }

    public var url: URL { URL(fileURLWithPath: path) }

    public var name: String { url.lastPathComponent }

    var object: TouchedObject { TouchedObject(name: name, identifier: path) }

    var fields: [String: Value] { ["name": .string(name), "path": .string(path)] }
}

enum PathResolver {

    static func absolute(_ path: String) throws -> URL {
        let expanded = UserHome.expandingTilde(in: path)
        guard expanded.hasPrefix("/") else {
            throw ToolError.badArgument(
                name: "path",
                reason: "'\(ToolStandard.echo(path))' is not absolute. Give a full path, or one starting with ~")
        }
        return URL(fileURLWithPath: expanded).standardizedFileURL
    }

    static func object(forRaw path: String) -> TouchedObject? {
        let trimmed = path.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let url = try? absolute(trimmed) else { return nil }
        return TouchedObject(name: url.lastPathComponent, identifier: url.path)
    }

    static func canonicalise(_ path: String, lastLink: LastLink) throws -> ResolvedPath {
        let standardised = try absolute(path)

        if lastLink == .keep, standardised.path != "/" {
            let parent = try canonicalise(standardised.deletingLastPathComponent().path, lastLink: .follow)
            let leaf = (parent.path as NSString).appendingPathComponent(standardised.lastPathComponent)
            switch presence(leaf) {
            case .present(let type):
                return ResolvedPath(
                    path: leaf, exists: true, parentExists: true,
                    isDirectory: type == .typeDirectory, isSymbolicLink: type == .typeSymbolicLink)
            case .refused:
                return ResolvedPath(path: leaf, exists: true, parentExists: true)
            case .absent:
                return ResolvedPath(path: leaf, exists: false, parentExists: parent.exists)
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
                return ResolvedPath(path: resolved.path, exists: false, parentExists: missing.count == 1)
            }
            return ResolvedPath(path: standardised.path, exists: false, parentExists: false)
        }
        let resolved = standardised.resolvingSymlinksInPath().path
        var isDirectory = false
        if case .present(let type) = presence(resolved) { isDirectory = type == .typeDirectory }
        return ResolvedPath(path: resolved, exists: true, parentExists: true, isDirectory: isDirectory)
    }

    private enum Presence {
        case absent
        case refused
        case present(FileAttributeType)
    }

    private static func presence(_ path: String) -> Presence {
        do {
            let type = try FileManager.default.attributesOfItem(atPath: path)[.type] as? FileAttributeType
            return .present(type ?? .typeUnknown)
        } catch {
            return FileErrors.isMissing(error) ? .absent : .refused
        }
    }
}
