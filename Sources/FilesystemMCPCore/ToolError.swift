import Foundation

public enum ToolError: Error, Equatable {
    case outsideFolders(requested: String)
    case macOSRefused(path: String, writing: Bool)
    case filePermissionRefused(path: String, writing: Bool)
    case nameMismatch(expected: String, present: String, path: String)
    case protectedFolder(path: String)
    case aliasLeavesFolders(path: String)
    case aliasNotChanged(path: String, original: String)
    case finderAlias(FinderAlias.Problem)
    case missingArgument(String)
    case badArgument(name: String, reason: String)
    case unknownTool(String)
    case unknownArguments(tool: String, unknown: [String], allowed: [String])
    case badRegex(argument: String, pattern: String)
    case notFound(path: String)
    case alreadyExists(path: String)
    case notADirectory(path: String)
    case notAFile(path: String)
    case tooLargeToEdit(path: String, maximum: Int)
    case notUTF8(path: String)
    case editTextNotFound(path: String, find: String)
    case editTextAmbiguous(path: String, find: String, found: Int)
    case destinationInsideSource(from: String, to: String)
    case confirmationRequired(action: String, consequence: String)
    case tooLargeToRead(path: String, bytes: Int, maximum: Int)
    case readTimeLimit(path: String, bytesRead: Int, seconds: Int)
    case hardLinked(path: String, names: Int, instead: String)
    case undecodableText(path: String)
    case unsupported(String)
    case storeFailure(String)
    case timedOut(readOnly: Bool, seconds: Int)

    static let candidatesShown = 5

    static let detailWidth = 500

    private static func clipped(_ detail: String) -> String {
        detail.count > detailWidth ? String(detail.prefix(detailWidth)) + "…" : detail
    }

    private static func quoted(_ path: String) -> String { "'\(ToolStandard.echo(path))'" }

    private static func reach(_ folders: [ReachableFolder]) -> String {
        "The App Sandbox, which macOS enforces, decides what this server can reach: it can \(Folders.summary(folders))."
    }

    static func macOSRefusal(path: String, writing: Bool, folders: [ReachableFolder]) -> String {
        guard let folder = Folders.containing(path, in: folders) else {
            return """
                macOS refused access to \(quoted(path)) with EPERM: it is outside the folders this server can reach. \
                \(reach(folders)) Copy the file into one of those folders and pass its new path.
                """
        }
        guard folder.isProtectedByPrivacy else {
            return """
                macOS refused access to \(quoted(path)) with EPERM although it is inside \(folder.shortName), which the sandbox \
                allows. The file or its folder may carry a system flag such as Locked in Finder's Get Info, or an access control \
                entry that denies this server.
                """
        }
        return """
            macOS refused access to \(quoted(path)) with EPERM although it is inside \(folder.shortName), which the sandbox \
            allows. That is macOS's privacy permission, not the file's own permissions: open System Settings → Privacy & \
            Security → Files & Folders → apple-filesystem-mcp and turn on \(folder.name). It takes effect at once.
            """
    }

    static func filePermissionRefusal(path: String, writing: Bool) -> String {
        let doing = writing ? "change it or its folder" : "read it"
        return """
            The file's own permissions do not let this account \(doing): \(quoted(path)). macOS reported EACCES, an ordinary \
            permission error, not a sandbox or privacy refusal, so System Settings is not the fix. Change the permissions of the \
            \(writing ? "item or its folder" : "file"), for example with filesystem_set_attributes or in Finder's Get Info → \
            Sharing & Permissions.
            """
    }

    public var message: String { message(folders: Folders.reachable()) }

    public func message(folders: [ReachableFolder]) -> String {
        switch self {
        case .outsideFolders(let requested):
            return """
                \(Self.quoted(requested)) is not inside the folders this server can reach: \(Folders.list(folders)), read and write. \
                A path is resolved through links and .. before it is checked, so a link that leads out of those folders is outside \
                too. Nothing was changed.
                """

        case .macOSRefused(let path, let writing):
            return Self.macOSRefusal(path: path, writing: writing, folders: folders)

        case .filePermissionRefused(let path, let writing):
            return Self.filePermissionRefusal(path: path, writing: writing)

        case .nameMismatch(let expected, let present, let path):
            return """
                expected_name \(Self.quoted(expected)) does not match the item at \(Self.quoted(path)), which is named \
                \(Self.quoted(present)). Nothing was changed. Pass expected_name=\(Self.quoted(present)) if that is the item you mean.
                """

        case .protectedFolder(let path):
            return """
                \(Self.quoted(path)) is one of the folders this server works in (\(Folders.list(folders))), and those are never \
                removed, moved, renamed, replaced or trashed. Nothing was changed.
                """

        case .aliasLeavesFolders(let path):
            return """
                The alias \(Self.quoted(path)) does not lead to an item inside the folders this server can reach \
                (\(Folders.list(folders))). Where it leads is not shown.
                """

        case .aliasNotChanged(let path, let original):
            return """
                '\(path)' is a Finder alias of '\(original)'. Nothing was changed. To change the original, call again with its path.
                """

        case .finderAlias(let problem):
            return problem.localizedDescription

        case .missingArgument(let name):
            return "Missing required argument '\(ToolStandard.echo(name))'."

        case .badArgument(let name, let reason):
            return "Argument '\(ToolStandard.echo(name))' is not valid: \(reason)"

        case .unknownTool(let name):
            return "'\(ToolStandard.echo(name))' is not a tool of this server."

        case .unknownArguments(let tool, let unknown, let allowed):
            let shown = unknown.prefix(Self.candidatesShown).map { "'\(ToolStandard.echo($0))'" }
            let others = unknown.count - shown.count
            let names = shown.joined(separator: ", ") + (others > 0 ? ", and \(others) more" : "")
            let list = allowed.isEmpty ? "none" : allowed.joined(separator: ", ")
            return "\(tool) has no argument \(names). It takes: \(list). Nothing was run."

        case .badRegex(let argument, let pattern):
            return """
                '\(argument)' is not a valid regular expression: /\(ToolStandard.echo(pattern))/

                \(ToolCatalog.grepName) uses ICU regular expressions, the dialect of NSRegularExpression, close to PCRE. \
                Escape a literal ( ) [ ] { } . * + ? | ^ $ \\ with a backslash.
                """

        case .notADirectory(let path):
            return "\(Self.quoted(path)) is a file, and this tool needs a folder."

        case .notAFile(let path):
            return "\(Self.quoted(path)) is a folder, and this tool needs a file."

        case .tooLargeToEdit(let path, let maximum):
            return """
                \(Self.quoted(path)) is larger than \(Render.bytes(maximum)), the largest file \(ToolCatalog.editName) changes. \
                It holds the whole file in memory to change it, so nothing was read past that size and nothing was changed.
                """

        case .notUTF8(let path):
            return """
                \(Self.quoted(path)) is not UTF-8 text, and \(ToolCatalog.editName) changes UTF-8 text only, so nothing was \
                changed. \(ToolCatalog.readTextName) reads it and says which encoding it is in.
                """

        case .editTextNotFound(let path, let find):
            return """
                The text to replace does not appear in \(Self.quoted(path)).

                Looking for:
                  \(Render.excerpt(find))

                The match is exact, including whitespace and line endings, and nothing was changed. Read the file with \
                \(ToolCatalog.readTextName) and copy the passage from what it returned.
                """

        case .editTextAmbiguous(let path, let find, let found):
            return """
                The text to replace appears \(found) times in \(Self.quoted(path)), and 'expected_count' said otherwise.

                Looking for:
                  \(Render.excerpt(find))

                Nothing was changed. Either extend the search text with a surrounding line until it is unique, or pass \
                expected_count=\(found) to replace every occurrence deliberately.
                """

        case .destinationInsideSource(let from, let to):
            return """
                \(Self.quoted(to)) is inside \(Self.quoted(from)), so this would put a folder inside itself. A folder cannot be \
                moved or copied into itself: pick a destination outside it. Nothing was changed.
                """

        case .notFound(let path):
            return "Nothing exists at \(Self.quoted(path)). Nothing was changed."

        case .alreadyExists(let path):
            return """
                Something already exists at \(Self.quoted(path)), and this server never replaces it unless the call says so. \
                Nothing was changed. \(ToolCatalog.replaceItemName) swaps it for another item, \(ToolCatalog.trashItemName) moves \
                it to the Trash first, and \(ToolCatalog.writeName) takes overwrite=true.
                """

        case .confirmationRequired(let action, let consequence):
            return """
                \(action) requires confirm=true. Nothing was changed.

                \(consequence) Call again with confirm=true only if that is what you mean.
                """

        case .tooLargeToRead(let path, let bytes, let maximum):
            return """
                \(Self.quoted(path)) is \(Render.bytes(bytes)) and is not UTF-8 text. \(ToolCatalog.readTextName) reads UTF-8 \
                text of any size a window at a time, but Foundation decodes any other encoding whole, so those are read only up \
                to \(Render.bytes(maximum)).
                """

        case .readTimeLimit(let path, let bytesRead, let seconds):
            return """
                Reading \(Self.quoted(path)) did not reach the requested characters within \(seconds) seconds \
                (\(Render.bytes(bytesRead)) read). A character's position is known only by decoding everything before it, so \
                every call starts at the first byte: ask for a window nearer the start. Nothing was changed.
                """

        case .hardLinked(let path, let names, let instead):
            return """
                \(Self.quoted(path)) has \(names) names (hard links), so changing it in place would also change the other \
                \(names - 1), which may lie outside the folders this server can reach. Nothing was changed. \(instead)
                """

        case .undecodableText(let path):
            return """
                \(Self.quoted(path)) is not text in the encoding asked for, or in any one Foundation recognises. Pass encoding to \
                read it in a named one; a binary file cannot be read here.
                """

        case .unsupported(let reason):
            return reason

        case .timedOut(let readOnly, let seconds):
            guard !readOnly else {
                return """
                    The call did not finish within \(seconds) seconds and was abandoned. It only reads, so nothing was changed. \
                    Ask for less: a narrower folder or a smaller limit.
                    """
            }
            return """
                The call did not finish within \(seconds) seconds, and this server stopped waiting for it. The operation itself \
                was NOT stopped: it may still finish, or it may have been left partly done. Do not repeat it blindly: look at \
                what is there now with \(ToolCatalog.getResourceValuesName) or \(ToolCatalog.contentsOfDirectoryName) first.
                """

        case .storeFailure(let detail):
            return "The filesystem returned an error: \(Self.clipped(detail))"
        }
    }
}
