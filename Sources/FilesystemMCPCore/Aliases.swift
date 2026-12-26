import Foundation
import Synchronization

enum AliasAtEnd: Sendable {
    case follow
    case actOn
    case refuse
    case leave
}

final class AliasesActedOn: Sendable {
    @TaskLocal static var current: AliasesActedOn?

    private let paths = Mutex<[String]>([])

    var notices: [String] { paths.withLock { $0 }.map(AliasNotice.actedOn) }

    func add(_ path: String) {
        paths.withLock { if !$0.contains(path) { $0.append(path) } }
    }
}

enum AliasNotice {
    static var current: [String] { (FinderAlias.trail?.notices ?? []) + (AliasesActedOn.current?.notices ?? []) }

    static func actedOn(_ path: String) -> String {
        "'\(path)' is a Finder alias; the call acted on the alias itself, not on its original."
    }

    static func notSearched(_ count: Int) -> String {
        let aliases = count == 1 ? "1 Finder alias was" : "\(count) Finder aliases were"
        return "\(aliases) not searched: this tool does not follow them. Listing the folder with \(ToolCatalog.enumerateName) shows their originals."
    }

    static func adding(_ notices: [String], to text: String) -> String {
        guard !notices.isEmpty else { return text }
        guard text.hasPrefix("{") || text.hasPrefix("[") else { return notices.joined(separator: "\n") + "\n" + text }
        return ToolStandard.withNotices(notices, text)
    }
}

extension FilesystemTools {

    func isInReach(_ path: String) -> Bool {
        let real = URL(fileURLWithPath: path).resolvingSymlinksInPath().path
        return Folders.containing(real, in: folders) != nil && FinderAlias.processCanRead(real)
    }

    func canonicalise(_ path: String, lastLink: LastLink, alias: AliasAtEnd) throws -> ResolvedPath {
        let followed = try FinderAlias.following(
            try PathResolver.absolute(path).path, includingLast: alias == .follow, isReadable: isInReach)
        return try PathResolver.canonicalise(followed, lastLink: lastLink)
    }

    func apply(_ alias: AliasAtEnd, to item: ResolvedPath) throws {
        guard alias == .actOn || alias == .refuse, FinderAlias.isAlias(item.path) else { return }
        guard alias == .refuse else {
            AliasesActedOn.current?.add(item.path)
            return
        }
        switch FinderAlias.original(ofAliasAt: item.path, isReadable: isInReach) {
        case .readable(let original): throw ToolError.aliasNotChanged(path: item.path, original: original)
        case .notFound: throw FinderAlias.Problem.originalNotFound(alias: item.path)
        case .notReadable: throw FinderAlias.Problem.originalNotReadable(alias: item.path)
        }
    }

    func aliasFields(_ path: String) -> [String: Value] {
        FinderAlias.fields(forItemAt: path, isReadable: isInReach).mapValues(Value.string)
    }
}
