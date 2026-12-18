import Foundation

public struct ReachableFolder: Sendable, Equatable {
    public let name: String
    public let path: String
    public let canonicalPath: String
    public let isProtectedByPrivacy: Bool

    public init(name: String, path: String, isProtectedByPrivacy: Bool) {
        self.name = name
        self.path = path
        self.canonicalPath = URL(fileURLWithPath: path).resolvingSymlinksInPath().path
        self.isProtectedByPrivacy = isProtectedByPrivacy
    }

    public var shortName: String { "~/" + name }

    func holds(_ candidate: String) -> Bool {
        [path, canonicalPath].contains { candidate == $0 || candidate.hasPrefix($0 + "/") }
    }

    func isThisFolder(_ candidate: String) -> Bool {
        candidate == path || candidate == canonicalPath
    }
}

public enum Folders {
    public static func reachable(home: String = UserHome.path) -> [ReachableFolder] {
        [
            ReachableFolder(name: "Desktop", path: home + "/Desktop", isProtectedByPrivacy: true),
            ReachableFolder(name: "Documents", path: home + "/Documents", isProtectedByPrivacy: true),
            ReachableFolder(name: "Code", path: home + "/Code", isProtectedByPrivacy: false),
            ReachableFolder(name: "Downloads", path: home + "/Downloads", isProtectedByPrivacy: true),
        ]
    }

    static func containing(_ path: String, in folders: [ReachableFolder]) -> ReachableFolder? {
        folders.first { $0.holds(path) }
    }

    static func isOneOfThem(_ path: String, in folders: [ReachableFolder]) -> Bool {
        folders.contains { $0.isThisFolder(path) }
    }

    static func list(_ folders: [ReachableFolder]) -> String {
        let names = folders.map(\.shortName)
        guard let last = names.last, names.count > 1 else { return names.joined() }
        return names.dropLast().joined(separator: ", ") + " and " + last
    }

    static func summary(_ folders: [ReachableFolder]) -> String {
        "read and write in \(list(folders))"
    }

    static func require(_ resolved: String, requested: String, in folders: [ReachableFolder]) throws {
        guard containing(resolved, in: folders) != nil else {
            throw ToolError.outsideFolders(requested: requested)
        }
    }
}
