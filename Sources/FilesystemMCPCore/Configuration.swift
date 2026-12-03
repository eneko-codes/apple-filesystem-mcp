import Foundation

/// The two folder lists the person installing the extension chooses.
///
/// These arrive as command-line arguments because that is how a Claude extension passes
/// `user_config`: the manifest substitutes `${user_config.key}` into `mcp_config.args`.
/// Parsing is hand-rolled rather than pulling in an argument-parsing package: the whole
/// surface is two lists.
public struct Configuration: Sendable, Equatable {

    /// Folders Claude may look inside. Not a default a caller can widen — a boundary.
    ///
    /// **Empty means nothing is reachable, not everything.** The worst case of an open
    /// default here is the whole disk, so this list fails closed. A server that does
    /// nothing until it is configured is a nuisance for one minute; one that starts with
    /// the home directory in scope is a different kind of program entirely.
    public var readRoots: [String] = []

    /// Folders Claude may change. A subset check, not a second universe: a path must be
    /// inside a read root *and* inside a write root before anything may be written to
    /// it. A write root outside every read root governs nothing, and `filesystem_status`
    /// says so rather than leaving it to be discovered.
    ///
    /// Two lists rather than one, because one scope for both would make home-wide read
    /// imply home-wide write.
    public var writeRoots: [String] = []

    public init() {}

    /// True when an argument is an unsubstituted manifest placeholder.
    ///
    /// Claude Desktop leaves `${user_config.key}` untouched when the person left that
    /// setting empty, so the literal text arrives as an argument. Taking it at face value
    /// is worse than ignoring it: a read-root list would come to contain one folder nobody
    /// has, and every real path would fall out of scope with an error blaming the caller.
    static func isPlaceholder(_ value: String) -> Bool {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.hasPrefix("${") && trimmed.hasSuffix("}")
    }

    /// Flag, then every bare argument until the next flag.
    ///
    /// A `multiple: true` user_config expands to one bare argument per value, so a
    /// repeated `--read-root` flag is not available: the values arrive loose, in place.
    /// With two such lists a single `--` separator cannot work — there is only one end of
    /// the argument vector — so each list is introduced by its own flag and ends at the
    /// next token starting with `--`.
    ///
    /// Unknown flags are ignored rather than fatal. A server that will not launch is
    /// much harder to diagnose than one that reports, in `filesystem_status`, the
    /// configuration it ended up with.
    public static func parse(_ arguments: [String]) -> Configuration {
        var configuration = Configuration()
        var index = 0

        /// Everything after `start` up to the next flag, cleaned of blanks and
        /// placeholders, and the index to continue from.
        func collectList(from start: Int) -> (values: [String], next: Int) {
            var values: [String] = []
            var cursor = start + 1
            while cursor < arguments.count, !arguments[cursor].hasPrefix("--") {
                let value = arguments[cursor].trimmingCharacters(in: .whitespacesAndNewlines)
                if !value.isEmpty && !isPlaceholder(value) { values.append(value) }
                cursor += 1
            }
            return (values, cursor)
        }

        while index < arguments.count {
            switch arguments[index] {
            case "--read-roots":
                let collected = collectList(from: index)
                configuration.readRoots = collected.values
                index = collected.next

            case "--write-roots":
                let collected = collectList(from: index)
                configuration.writeRoots = collected.values
                index = collected.next

            default:
                index += 1
            }
        }
        return configuration
    }
}
