import Foundation

/// The catalogue is the authorisation surface: a tool that is not listed here cannot be
/// called, and the name it is listed under is the label on the permission switch in
/// Claude Desktop.
///
/// Names follow one rule across the owner's servers: the app, then the verb, then the
/// object when it is not the app's own thing, so a write is never spelled like a read.
public enum ToolCatalog {

    /// Names are constants rather than being read back off a `Tool`, so the dispatcher,
    /// the error messages and the tests all name a tool the same way.
    public static let statusName = "filesystem_status"
    public static let listName = "filesystem_list"
    public static let statName = "filesystem_stat"
    public static let treeName = "filesystem_tree"
    public static let readTextName = "filesystem_read_text"
    public static let grepName = "filesystem_grep"
    public static let tagsGetName = "filesystem_get_tags"
    public static let writeName = "filesystem_write"
    public static let editName = "filesystem_edit"
    public static let makeDirectoryName = "filesystem_mkdir"
    public static let moveName = "filesystem_move"
    public static let copyName = "filesystem_copy"
    public static let tagsSetName = "filesystem_set_tags"
    public static let trashName = "filesystem_trash"

    // Pages. Each maximum is a number of rows of ordinary width that fits
    // `ToolStandard.longestResult` with room to spare, and each default makes a call with
    // no optional argument about `ToolStandard.usualPage` or less. `BoundsTests` renders a
    // full page of the widest ordinary rows of every listing to hold both to that.
    public static let offsetRange = 0...10_000_000
    public static let rootLimitRange = 1...100
    public static let defaultRootLimit = 25
    public static let listLimitRange = 1...200
    public static let defaultListLimit = 50
    public static let treeLimitRange = 1...300
    public static let defaultTreeLimit = 100
    public static let grepLimitRange = 1...100
    public static let defaultGrepLimit = 25
    public static let tagLimitRange = 1...500
    public static let defaultTagLimit = 100

    public static let depthRange = 1...12
    public static let defaultDepth = 3

    /// How far `filesystem_tree` walks past a page to count the tree. A larger tree gets
    /// no total: counting a home folder would mean walking all of it on every call.
    public static let treeCountCeiling = 10_000

    /// `filesystem_grep` walks files itself. These bound the walk rather than the answer.
    public static let grepFileCeiling = 5_000
    public static let grepFileBytes = 4_194_304
    /// The width a matching line is clipped to in its row.
    public static let grepLineWidth = 200

    /// The window on a file's text. The maximum leaves a quarter of the longest result for
    /// the header and the notices; `ToolStandard.fitting` shrinks a window whose characters
    /// take more UTF-16 units than that. A file can hold far more characters than a listing
    /// has rows, so the offset has its own range, the largest a JSON client keeps exact.
    public static let maxCharactersRange = 1...(ToolStandard.longestResult * 3 / 4)
    public static let defaultMaxCharacters = ToolStandard.usualPage
    public static let characterOffsetRange = 0...1_000_000_000_000

    /// How much of a file `filesystem_read_text` holds at once while it reads.
    public static let readChunkBytes = 1_048_576
    /// The largest file held whole in memory: one `filesystem_read_text` decodes in an
    /// encoding other than UTF-8, and one `filesystem_edit` changes.
    public static let wholeFileBytes = 16_777_216

    /// Files above this are listed without a hash. Hashing a listing means reading every
    /// byte of every file on the page, so the ceiling is what keeps `filesystem_list` on a
    /// folder of disk images from turning into gigabytes of reading.
    public static let hashCeilingBytes = 16_777_216

    /// How many hex characters of a file's SHA-256 a row shows as its content hash.
    public static let contentHashCharacters = 16

    /// The widest `filesystem_list` pads its name column to; a longer name runs past it.
    public static let listNameWidth = 60

    /// The width a list of tags is clipped to where it is one field of a larger result.
    public static let tagsFieldWidth = 500

    /// An exact number, refused outside its range instead of moved.
    public static let expectedCountRange = 1...1000

    /// The longest path the system accepts, in bytes. A longer argument is refused before
    /// anything is resolved.
    public static let longestPathBytes = Int(PATH_MAX)

    public static func all() -> [Tool] {
        [
            status, list, stat, tree, readText, grep, tagsGet,
            write, edit, makeDirectory, move, copy, tagsSet, trash,
        ]
    }

    // MARK: Schema helpers

    private static func object(properties: [String: Value], required: [String] = []) -> Value {
        var schema: [String: Value] = [
            "type": .string("object"),
            "properties": .object(properties),
        ]
        if !required.isEmpty {
            schema["required"] = .array(required.map { .string($0) })
        }
        schema["additionalProperties"] = .bool(false)
        return .object(schema)
    }

    /// `type` is the single string `"string"`, never `["string", "null"]`. Claude
    /// Desktop's schema sanitiser drops a property whose `type` is a union and hands the
    /// model a bare `{}` in its place. Text fields survive that by luck — an unschema'd
    /// string is still sent as a string — but an array alongside them is serialised to a
    /// string and rejected on arrival. Nothing here ever advertises a nullable type; a
    /// list is cleared with `[]`, a string with `""`.
    private static func string(_ description: String) -> Value {
        .object(["type": .string("string"), "description": .string(description)])
    }

    private static func boolean(_ description: String, default def: Bool) -> Value {
        .object([
            "type": .string("boolean"), "description": .string(description), "default": .bool(def),
        ])
    }

    private static func integer(
        _ description: String, range: ClosedRange<Int>, default def: Int
    ) -> Value {
        .object([
            "type": .string("integer"), "description": .string(description),
            "minimum": .int(range.lowerBound), "maximum": .int(range.upperBound),
            "default": .int(def),
        ])
    }

    private static func limit(_ things: String, range: ClosedRange<Int>, default def: Int) -> Value {
        integer("Maximum number of \(things) in one page.", range: range, default: def)
    }

    private static let offset = integer(
        """
        Number of rows to skip. A result that does not hold every row says, in its first \
        lines, the offset to pass for the next page.
        """, range: offsetRange, default: 0)

    private static var scanSeconds: Int64 { FilesystemTools.defaultScanBudget.components.seconds }
    private static var timeoutSeconds: Int64 { FilesystemTools.defaultTimeout.components.seconds }

    private static func stringArray(_ description: String) -> Value {
        .object([
            "type": .string("array"),
            "items": .object(["type": .string("string")]),
            "description": .string(description),
        ])
    }

    private static let pathHelp = """
        Absolute path, or one starting with ~. It is canonicalised — ~ expanded, .. \
        removed, symlinks followed — and then checked against the configured folders \
        before anything happens. A tool that acts on the item itself (stat, move, \
        set_tags, trash, a copy's destination) keeps a link at the end of the path, and \
        checks both the link and what it points at.
        """

    private static let confirmProperty: Value = .object([
        "type": .string("boolean"),
        "description": .string("Must be true. Without it the call is refused."),
    ])

    private static let hiddenProperty: Value = boolean(
        "Include dotfiles and items macOS marks hidden.", default: false)

    private static let readOnly = Tool.Annotations(
        readOnlyHint: true, destructiveHint: false, idempotentHint: true, openWorldHint: false)

    // MARK: Reads

    static let status = Tool(
        name: statusName,
        title: "Filesystem scope and permissions",
        description: """
            Checks which folders this server may read and which it may change, and whether \
            macOS actually lets it reach each one. It reads no file contents.

            Returns \(defaultRootLimit) configured folders to a page, each with what the \
            configuration allows and what macOS allows, which tells a path outside the \
            configured scope from one that macOS refused.
            """,
        inputSchema: object(properties: [
            "limit": limit("configured folders", range: rootLimitRange, default: defaultRootLimit),
            "offset": offset,
        ]),
        annotations: readOnly)

    static let list = Tool(
        name: listName,
        title: "List a folder",
        description: """
            Lists the items directly inside one folder, without going into its subfolders. \
            Hidden items are listed only with 'include_hidden'. Each file on the page is \
            hashed unless 'hashes' is false; a page whose hashing takes more than \
            \(scanSeconds) seconds ends early.

            Returns \(defaultListLimit) items to a page, folders first and then by name, \
            each with kind, name, size, modification date and a content hash: the first \
            \(contentHashCharacters) hex characters of the file's SHA-256, so two files with the same size and the \
            same hash hold the same bytes. A file above the configured hash ceiling carries \
            a note in place of the hash. Hidden items that are not listed are counted.
            """,
        inputSchema: object(
            properties: [
                "path": string("Folder to list. \(pathHelp)"),
                "include_hidden": hiddenProperty,
                "hashes": boolean(
                    "Compute a content hash per file. Reads every byte of every file on "
                        + "the page, so turn it off when you only want names and sizes.",
                    default: true),
                "limit": limit("items", range: listLimitRange, default: defaultListLimit),
                "offset": offset,
            ],
            required: ["path"]),
        annotations: readOnly)

    static let stat = Tool(
        name: statName,
        title: "Everything about one path",
        description: """
            Reads the metadata of one file or folder.

            Returns kind, UTI, Finder's type description, size in bytes, content hash, \
            created and modified dates, owner, POSIX mode, symlink destination, up to \
            \(tagsFieldWidth) characters of Finder tags, and whether this process can \
            actually read and write it, which is a separate question from whether the \
            configuration permits it.
            """,
        inputSchema: object(
            properties: ["path": string("File or folder to inspect. \(pathHelp)")],
            required: ["path"]),
        annotations: readOnly)

    static let tree = Tool(
        name: treeName,
        title: "Depth-limited folder tree",
        description: """
            Walks one folder \(defaultDepth) levels deep. Hidden items are walked only with \
            'include_hidden'. A page far into a large tree walks everything before it \
            again, and a walk of more than \(scanSeconds) seconds returns what it reached \
            and says it is partial.

            Returns \(defaultTreeLimit) entries to a page as an indented tree, each \
            folder's items in name order and a folder followed by what it holds, with sizes \
            and no hashes. It states how many entries the tree has when that is at most \
            \(treeCountCeiling), and counts the hidden items it did not walk.
            """,
        inputSchema: object(
            properties: [
                "path": string("Folder to walk. \(pathHelp)"),
                "depth": integer(
                    "How many levels below 'path' to descend. 1 is the folder's own contents.",
                    range: depthRange, default: defaultDepth),
                "include_hidden": hiddenProperty,
                "limit": limit("entries", range: treeLimitRange, default: defaultTreeLimit),
                "offset": offset,
            ],
            required: ["path"]),
        annotations: readOnly)

    static let readText = Tool(
        name: readTextName,
        title: "Read a text file",
        description: """
            Reads a window of one text file. A UTF-8 file of any size is read; a file in \
            another encoding (UTF-16 by its byte-order mark, otherwise a guess such as ISO \
            Latin 1 or Mac OS Roman) is read only up to \(Format.bytes(wholeFileBytes)). A \
            window is counted in characters, so every call reads the file from its start.

            Returns the first \(defaultMaxCharacters) characters, with the encoding that \
            decoded the file, its size and its length in characters.

            Refuses a PDF, a scan and a photo, and a window that the read did not reach \
            within \(scanSeconds) seconds.
            """,
        inputSchema: object(
            properties: [
                "path": string("File to read. \(pathHelp)"),
                "character_offset": integer(
                    """
                    Number of characters to skip. A result that does not hold the whole \
                    file says, in its first lines, the value to pass for the rest.
                    """, range: characterOffsetRange, default: 0),
                "max_characters": integer(
                    "The most characters to return.", range: maxCharactersRange,
                    default: defaultMaxCharacters),
            ],
            required: ["path"]),
        annotations: readOnly)

    static let grep = Tool(
        name: grepName,
        title: "Regex search inside a folder's files",
        description: """
            Walks one folder and matches each line of its text files against a regular \
            expression (ICU, the dialect of NSRegularExpression), reading the files itself; \
            'name_pattern' narrows which files are read. It does not search hidden items, \
            the insides of packages such as applications, anything behind a symbolic link, \
            binary files or files larger than \(Format.bytes(grepFileBytes)). The scan \
            stops after \(grepFileCeiling) files or \(scanSeconds) seconds.

            Returns \(defaultGrepLimit) matching lines to a page, in the order \
            filesystem_tree walks, each with its path, its line number and up to \
            \(grepLineWidth) characters of the line, and a count of the files it passed \
            over.
            """,
        inputSchema: object(
            properties: [
                "path": string("Folder to walk. \(pathHelp)"),
                "pattern": string("Regular expression to match against each line."),
                "ignore_case": boolean("Match case-insensitively.", default: true),
                "name_pattern": string(
                    """
                    Only read files whose name matches this regular expression, ignoring \
                    case, for example "\\\\.swift$". Skipping files you cannot need is the \
                    difference between seconds and minutes.
                    """),
                "limit": limit("matching lines", range: grepLimitRange, default: defaultGrepLimit),
                "offset": offset,
            ],
            required: ["path", "pattern"]),
        annotations: readOnly)

    static let tagsGet = Tool(
        name: tagsGetName,
        title: "Read Finder tags",
        description: """
            Lists the Finder tags of one file or folder, read from an extended attribute \
            without opening the file.

            Returns \(defaultTagLimit) tags to a page, in the order Finder keeps them.
            """,
        inputSchema: object(
            properties: [
                "path": string("File or folder. \(pathHelp)"),
                "limit": limit("tags", range: tagLimitRange, default: defaultTagLimit),
                "offset": offset,
            ],
            required: ["path"]),
        annotations: readOnly)

    // MARK: Writes

    static let write = Tool(
        name: writeName,
        title: "Write a text file",
        description: """
            Creates a UTF-8 text file, replaces one with overwrite=true, or adds to the end \
            of one with append=true. Replacing discards the old contents: this server keeps \
            no copy.

            Refuses a destination outside the configured writable folders, an existing \
            file without overwrite=true, and a parent folder that does not exist.
            """,
        inputSchema: object(
            properties: [
                "path": string("File to write. \(pathHelp)"),
                "content": string("The text to write. Written as UTF-8."),
                "append": boolean(
                    "Add to the end of the file instead of replacing it.", default: false),
                "overwrite": boolean(
                    "Required to replace a file that already exists. Ignored when appending.",
                    default: false),
            ],
            required: ["path", "content"]),
        annotations: .init(
            readOnlyHint: false, destructiveHint: true, idempotentHint: false, openWorldHint: false)
    )

    static let edit = Tool(
        name: editName,
        title: "Replace exact text in a file",
        description: """
            Replaces an exact string in one text file with another. The match is literal, \
            whitespace, indentation and line endings included; no regular expression is \
            involved.

            Refuses, and writes nothing, when the number of occurrences found differs from \
            'expected_count', which is 1 unless given.
            """,
        inputSchema: object(
            properties: [
                "path": string("File to edit. \(pathHelp)"),
                "find": string("Exact text to replace, whitespace included."),
                "replace": string("Text to put in its place. \"\" deletes the passage."),
                "expected_count": integer(
                    """
                    How many occurrences you expect. The file is not touched if it \
                    disagrees. A number outside the range is refused, not adjusted.
                    """, range: expectedCountRange, default: 1),
            ],
            required: ["path", "find", "replace"]),
        annotations: .init(
            readOnlyHint: false, destructiveHint: true, idempotentHint: false, openWorldHint: false)
    )

    static let makeDirectory = Tool(
        name: makeDirectoryName,
        title: "Create a folder",
        description: """
            Creates one folder inside a configured writable folder, together with the \
            folders above it that are missing unless that is turned off. A folder that \
            already exists is left as it is.

            Returns a description of the folder that is there.
            """,
        inputSchema: object(
            properties: [
                "path": string("Folder to create. \(pathHelp)"),
                "create_intermediates": boolean(
                    "Create any missing parent folders too.", default: true),
            ],
            required: ["path"]),
        annotations: .init(
            readOnlyHint: false, destructiveHint: false, idempotentHint: true, openWorldHint: false)
    )

    static let move = Tool(
        name: moveName,
        title: "Move or rename",
        description: """
            Moves one file or folder to a new path, which is also how it is renamed. A move \
            to another volume is a copy, and one that takes more than \(timeoutSeconds) \
            seconds is answered with an error while it carries on.

            Refuses a source or a destination outside the configured writable folders, \
            anything already at the destination unless overwrite=true, and a folder moved \
            into itself.
            """,
        inputSchema: object(
            properties: [
                "from": string("What to move. \(pathHelp)"),
                "to": string("Where it goes, including the new name. \(pathHelp)"),
                "overwrite": boolean(
                    "Required to replace something already at the destination.", default: false),
            ],
            required: ["from", "to"]),
        annotations: .init(
            readOnlyHint: false, destructiveHint: true, idempotentHint: false, openWorldHint: false)
    )

    static let copy = Tool(
        name: copyName,
        title: "Copy a file or folder",
        description: """
            Copies one file or folder and changes nothing at the source. A copy that takes \
            more than \(timeoutSeconds) seconds is answered with an error while it carries \
            on.

            Refuses a source this server may not read, a destination outside the \
            configured writable folders, and anything already at the destination unless \
            overwrite=true.
            """,
        inputSchema: object(
            properties: [
                "from": string("What to copy. Must be readable. \(pathHelp)"),
                "to": string("Where the copy goes. Must be writable. \(pathHelp)"),
                "overwrite": boolean(
                    "Required to replace something already at the destination.", default: false),
            ],
            required: ["from", "to"]),
        annotations: .init(
            readOnlyHint: false, destructiveHint: false, idempotentHint: false, openWorldHint: false)
    )

    static let tagsSet = Tool(
        name: tagsSetName,
        title: "Set Finder tags",
        description: """
            Replaces all the Finder tags of one file or folder with the list given: a tag \
            that is not in the list is removed, and [] removes every tag.

            Returns the tags as they now are, up to \(tagsFieldWidth) characters of them.

            Refuses a path outside the configured writable folders.
            """,
        inputSchema: object(
            properties: [
                "path": string("File or folder to tag. \(pathHelp)"),
                "tags": stringArray("The complete new set of tag names. [] removes all tags."),
            ],
            required: ["path", "tags"]),
        annotations: .init(
            readOnlyHint: false, destructiveHint: false, idempotentHint: true, openWorldHint: false)
    )

    static let trash = Tool(
        name: trashName,
        title: "Move to the Trash",
        description: """
            Moves one file or folder to the Trash, where it stays until the person empties \
            it; Finder's File → Put Back returns it to where it was. This server deletes \
            nothing for good and cannot empty the Trash.

            Returns where the item landed.

            Refuses a path outside the configured writable folders, and a call without \
            confirm=true.
            """,
        inputSchema: object(
            properties: [
                "path": string("File or folder to move to the Trash. \(pathHelp)"),
                "confirm": confirmProperty,
            ],
            required: ["path", "confirm"]),
        annotations: .init(
            readOnlyHint: false, destructiveHint: true, idempotentHint: false, openWorldHint: false)
    )
}
