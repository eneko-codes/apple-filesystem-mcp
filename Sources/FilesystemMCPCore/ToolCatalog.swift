import Foundation

public enum ToolCatalog {

    public static let statusName = "filesystem_status"
    public static let contentsOfDirectoryName = "filesystem_list_directory"
    public static let enumerateName = "filesystem_list_directory_tree"
    public static let getResourceValuesName = "filesystem_get_resource_values"
    public static let setResourceValuesName = "filesystem_set_resource_values"
    public static let getAttributesName = "filesystem_get_attributes"
    public static let setAttributesName = "filesystem_set_attributes"
    public static let readTextName = "filesystem_read_text"
    public static let grepName = "filesystem_grep"
    public static let writeName = "filesystem_write"
    public static let editName = "filesystem_edit"
    public static let createDirectoryName = "filesystem_create_directory"
    public static let copyItemName = "filesystem_copy_item"
    public static let moveItemName = "filesystem_move_item"
    public static let replaceItemName = "filesystem_replace_item"
    public static let trashItemName = "filesystem_trash_item"
    public static let removeItemName = "filesystem_remove_item"
    public static let createSymbolicLinkName = "filesystem_create_symbolic_link"
    public static let linkItemName = "filesystem_create_hard_link"
    public static let createAliasName = "filesystem_create_alias"
    public static let resolveAliasName = "filesystem_resolve_alias"
    public static let contentsEqualName = "filesystem_compare_files"
    public static let getRelationshipName = "filesystem_get_relationship"
    public static let listVolumesName = "filesystem_list_volumes"
    public static let unmountVolumeName = "filesystem_unmount_volume"
    public static let startDownloadingName = "filesystem_start_downloading"
    public static let evictName = "filesystem_evict"
    public static let pauseSyncName = "filesystem_pause_sync"
    public static let resumeSyncName = "filesystem_resume_sync"
    public static let uploadLocalVersionName = "filesystem_upload_local_version"
    public static let replaceWithLatestRemoteVersionName = "filesystem_replace_with_latest_remote_version"
    public static let listVersionsName = "filesystem_list_versions"
    public static let addVersionName = "filesystem_add_version"
    public static let replaceVersionName = "filesystem_replace_version"
    public static let resolveVersionName = "filesystem_resolve_version"
    public static let removeVersionName = "filesystem_remove_version"

    public static let pathArguments = [
        "path", "at", "to", "withItemAt", "path1", "path2", "directory", "item", "contentsOf",
        "withDestinationURL",
    ]

    public static let offsetRange = 0...10_000_000
    public static let contentsLimitRange = 1...100
    public static let defaultContentsLimit = 40
    public static let enumerateLimitRange = 1...100
    public static let defaultEnumerateLimit = 40
    public static let maximumLevelRange = 1...64
    public static let enumerateVisitCeiling = 100_000
    public static let grepLimitRange = 1...100
    public static let defaultGrepLimit = 25
    public static let volumeLimitRange = 1...100
    public static let defaultVolumeLimit = 25
    public static let versionLimitRange = 1...100
    public static let defaultVersionLimit = 25

    public static let defaultContentsKeys = ["isDirectory", "fileSize", "contentModificationDate"]
    public static let defaultVolumeKeys = [
        "volumeName", "volumeTotalCapacity", "volumeAvailableCapacity", "volumeIsLocal",
        "volumeIsRemovable", "volumeIsReadOnly",
    ]
    public static let keysShown = 12

    public static let grepFileCeiling = 5_000
    public static let grepFileBytes = 4_194_304
    public static let grepLineWidth = 200

    public static let maxCharactersRange = 1...(ToolStandard.longestResult * 3 / 4)
    public static let defaultMaxCharacters = ToolStandard.usualPage
    public static let characterOffsetRange = 0...1_000_000_000_000
    public static let wholeFileBytes = 16_777_216
    public static let readChunkBytes = 1_048_576
    public static let expectedCountRange = 1...1000
    public static let writeOffsetRange = 0...1_000_000_000_000
    public static let posixPermissionsRange = 0...0o7777
    public static let longestPathBytes = Int(PATH_MAX)
    public static let longestNameBytes = Int(NAME_MAX)

    public static let textEncodings: [String: String.Encoding] = [
        "utf8": .utf8, "utf16": .utf16, "utf16BigEndian": .utf16BigEndian,
        "utf16LittleEndian": .utf16LittleEndian, "utf32": .utf32, "ascii": .ascii,
        "isoLatin1": .isoLatin1, "isoLatin2": .isoLatin2, "macOSRoman": .macOSRoman,
        "windowsCP1250": .windowsCP1250, "windowsCP1251": .windowsCP1251,
        "windowsCP1252": .windowsCP1252, "japaneseEUC": .japaneseEUC, "shiftJIS": .shiftJIS,
        "nextstep": .nextstep,
    ]
    public static var encodingNames: [String] { textEncodings.keys.sorted() }

    public static let replacementOptions = ["usingNewMetadataOnly", "withoutDeletingBackupItem"]
    public static let unmountOptions = ["allPartitionsAndEjectDisk", "withoutUI"]
    public static let resumeBehaviors = [
        "preserveLocalChanges", "afterUploadWithFailOnConflict", "dropLocalChanges",
    ]
    public static let conflictPolicies = ["default", "failOnConflict"]
    public static let versionKinds = ["current", "other", "unresolvedConflict", "nonlocal"]
    public static let defaultVersionKinds = ["current", "other", "unresolvedConflict"]

    public static func all() -> [Tool] {
        [
            status, contentsOfDirectory, enumerate, getResourceValues, setResourceValues,
            getAttributes, setAttributes, readText, grep, write, edit, createDirectory, copyItem,
            moveItem, replaceItem, trashItem, removeItem, createSymbolicLink, linkItem,
            createAlias, resolveAlias, contentsEqual, getRelationship, listVolumes, unmountVolume,
            startDownloading, evict, pauseSync, resumeSync, uploadLocalVersion,
            replaceWithLatestRemoteVersion, listVersions, addVersion, replaceVersion, resolveVersion,
            removeVersion,
        ]
    }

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

    private static func string(_ description: String) -> Value {
        .object(["type": .string("string"), "description": .string(description)])
    }

    private static func boolean(_ description: String, default def: Bool) -> Value {
        .object([
            "type": .string("boolean"), "description": .string(description), "default": .bool(def),
        ])
    }

    private static func integer(
        _ description: String, range: ClosedRange<Int>, default def: Int? = nil
    ) -> Value {
        var schema: [String: Value] = [
            "type": .string("integer"), "description": .string(description),
            "minimum": .int(range.lowerBound), "maximum": .int(range.upperBound),
        ]
        if let def { schema["default"] = .int(def) }
        return .object(schema)
    }

    private static func limit(_ things: String, range: ClosedRange<Int>, default def: Int) -> Value {
        integer(
            "Maximum number of \(things) in one page, \(range.lowerBound) to \(range.upperBound). A value outside that range is moved to the nearest one and the result says so.",
            range: range, default: def)
    }

    private static let offset = integer(
        "Number of rows to skip, 0 to \(offsetRange.upperBound). A result that does not hold every row says, in its first lines, the offset to pass for the next page.",
        range: offsetRange, default: 0)

    private static var scanSeconds: Int64 { FilesystemTools.defaultScanBudget.components.seconds }
    private static var timeoutSeconds: Int64 { FilesystemTools.defaultTimeout.components.seconds }

    private static func stringArray(_ description: String, allowed: [String]? = nil) -> Value {
        var items: [String: Value] = ["type": .string("string")]
        if let allowed { items["enum"] = .array(allowed.map { .string($0) }) }
        return .object([
            "type": .string("array"), "items": .object(items), "description": .string(description),
        ])
    }

    private static func objectProperty(_ description: String) -> Value {
        .object(["type": .string("object"), "description": .string(description)])
    }

    private static func choice(_ description: String, allowed: [String], default def: String)
        -> Value
    {
        .object([
            "type": .string("string"), "description": .string(description),
            "enum": .array(allowed.map { .string($0) }), "default": .string(def),
        ])
    }

    private static let folderList = "~/Desktop, ~/Documents, ~/Code or ~/Downloads"

    private static let pathHelp = """
        Absolute path, or one starting with ~, inside \(folderList). ~, .. and symbolic links are resolved before the path is used, and results show the resolved path.
        """

    private static let linkHelp = """
        A symbolic link at the end of the path is the item itself, not what it points at.
        """

    private static let confirmProperty: Value = .object([
        "type": .string("boolean"),
        "description": .string("Must be true. Without it the call is refused and nothing changes."),
    ])

    private static func expectedName(_ what: String = "item") -> Value {
        string(
            "The file name the \(what) has now, for example report.txt, as the results of this server show it in their name fields. Letter case and surrounding spaces are ignored. When it differs from the present name the call changes nothing and fails, giving both names.")
    }

    private static let keysHelp = """
        URLResourceValues property names, for example name, isDirectory, fileSize, contentModificationDate, tagNames, volumeName, ubiquitousItemDownloadingStatus. A property the system does not give for the item is null.
        """

    private static let readOnly = Tool.Annotations(
        readOnlyHint: true, destructiveHint: false, idempotentHint: true, openWorldHint: false)
    private static let additive = Tool.Annotations(
        readOnlyHint: false, destructiveHint: false, idempotentHint: false, openWorldHint: false)
    private static let idempotentWrite = Tool.Annotations(
        readOnlyHint: false, destructiveHint: false, idempotentHint: true, openWorldHint: false)
    private static let destructive = Tool.Annotations(
        readOnlyHint: false, destructiveHint: true, idempotentHint: false, openWorldHint: false)
    private static let destructiveRepeatable = Tool.Annotations(
        readOnlyHint: false, destructiveHint: true, idempotentHint: true, openWorldHint: false)

    private static func openWorld(_ annotations: Tool.Annotations) -> Tool.Annotations {
        Tool.Annotations(
            readOnlyHint: annotations.readOnlyHint, destructiveHint: annotations.destructiveHint,
            idempotentHint: annotations.idempotentHint, openWorldHint: true)
    }

    private static func tool(
        _ name: String, _ title: String, on kind: String, effect: ToolEffect, does: String,
        returns: String, refuses: String? = nil, _ properties: [String: Value],
        required: [String] = [], _ annotations: Tool.Annotations, unconfirmedBecause: String? = nil
    ) -> Tool {
        Tool(
            name: name, title: title,
            description: [does, returns, refuses].compactMap { $0 }.joined(separator: "\n\n"),
            inputSchema: object(properties: properties, required: required),
            annotations: annotations, effect: effect, on: kind, unconfirmedBecause: unconfirmedBecause)
    }

    static let status = tool(
        statusName, "Folders this server reaches", on: "status", effect: .read,
        does: """
            Reads the folders this server can reach and the path of its program file. It opens none of the folders and reads no file, so it shows no macOS permission dialog.
            """,
        returns: """
            Returns JSON {binaryPath (the absolute path of this server's program, which is its entry under System Settings → Privacy & Security → Files & Folders), folders (in the order Desktop, Documents, Code, Downloads, each {name, path (absolute), access ("read and write"), privacyPermission (whether macOS asks for a permission on first use)})}.
            """,
        [:], readOnly)

    static let contentsOfDirectory = tool(
        contentsOfDirectoryName, "Contents of a folder", on: "folder", effect: .read,
        does: """
            Lists the items directly inside one folder with FileManager.contentsOfDirectory(at:includingPropertiesForKeys:options:), and reads the chosen resource values of each.
            """,
        returns: """
            Returns \(defaultContentsLimit) items to a page as JSON rows of name (the file name), path (absolute) and the chosen keys, sorted by path with Finder's numeric ordering. A row whose values could not be read has null keys and an error field with the kind of failure.
            """,
        [
            "path": string("Folder to list. \(pathHelp)"),
            "keys": stringArray(
                "Resource values to read for each item. \(keysHelp) Default: \(defaultContentsKeys.joined(separator: ", "))."),
            "skipsHiddenFiles": boolean("The skipsHiddenFiles enumeration option.", default: false),
            "limit": limit("items", range: contentsLimitRange, default: defaultContentsLimit),
            "offset": offset,
        ], required: ["path"], readOnly)

    static let enumerate = tool(
        enumerateName, "Enumerate a folder's descendants", on: "folder", effect: .read,
        does: """
            Walks one folder and everything below it with FileManager.enumerator(at:includingPropertiesForKeys:options:errorHandler:), reading the chosen resource values of each item. Links are reported, never followed. The walk stops after \(enumerateVisitCeiling) items or \(scanSeconds) seconds.
            """,
        returns: """
            Returns \(defaultEnumerateLimit) items to a page as JSON rows of name (the file name), path (absolute), level (the enumerator's level, 1 for a direct child) and the chosen keys, in the order the enumerator gives them. A row whose values could not be read has null keys and an error field with the kind of failure.
            """,
        [
            "path": string("Folder to walk. \(pathHelp)"),
            "keys": stringArray(
                "Resource values to read for each item. \(keysHelp) Default: \(defaultContentsKeys.joined(separator: ", "))."),
            "skipsSubdirectoryDescendants": boolean(
                "The skipsSubdirectoryDescendants option: a shallow walk.", default: false),
            "skipsPackageDescendants": boolean(
                "The skipsPackageDescendants option: packages such as applications are items, not folders.",
                default: false),
            "skipsHiddenFiles": boolean("The skipsHiddenFiles option.", default: false),
            "maximumLevel": integer(
                "Deepest level to report, \(maximumLevelRange.lowerBound) to \(maximumLevelRange.upperBound); the enumerator's skipDescendants() is called on a folder at this level. Default: \(maximumLevelRange.upperBound).",
                range: maximumLevelRange, default: maximumLevelRange.upperBound),
            "limit": limit("items", range: enumerateLimitRange, default: defaultEnumerateLimit),
            "offset": offset,
        ], required: ["path"], readOnly)

    static let getResourceValues = tool(
        getResourceValuesName, "Read resource values", on: "item", effect: .read,
        does: """
            Reads URL.resourceValues(forKeys:) of one item, which covers type, size, dates, tags, permissions, volume, iCloud and sharing properties. \(linkHelp)
            """,
        returns: """
            Returns JSON {name (the file name), path (absolute), values: one entry per key, with the property's own value (dates in ISO 8601, enumerations by their raw string) or null when the system gives none}.
            """,
        [
            "path": string("Item to read. \(pathHelp) \(linkHelp)"),
            "keys": stringArray(
                "Resource values to read. \(keysHelp) Properties: \(ResourceKeys.names.prefix(keysShown).joined(separator: ", ")), and \(ResourceKeys.names.count - keysShown) more, all of URLResourceValues except fileSecurity."),
        ], required: ["path", "keys"], readOnly)

    static let setResourceValues = tool(
        setResourceValuesName, "Set resource values", on: "item", effect: .update,
        does: """
            Sets writable resource values of one item with URL.setResourceValues(_:), then reads them back, because the system ignores a value it cannot apply without an error. Tags, flags and dates it replaces are not kept. The name is not set here and volumeName is never set.
            """,
        returns: """
            Returns JSON {summary, name (the file name), path (absolute), values (each value as it now reads), notApplied (the names whose value did not take effect)}.
            """,
        refuses: """
            Refuses a regular file that has other names (hard links), because its metadata is shared with them, and removing the quarantine without confirm=true.
            """,
        [
            "path": string("Item to change. \(pathHelp) A symbolic link at the end is followed."),
            "confirm": .object([
                "type": .string("boolean"),
                "description": .string("Required to remove the quarantine (quarantineProperties null). Otherwise it is not needed."),
            ]),
            "values": objectProperty(
                "Property to value. Settable: isPackage, isUserImmutable, isHidden, hasHiddenExtension, isExcludedFromBackup, ubiquitousItemIsExcludedFromSync (booleans), creationDate, contentAccessDate, contentModificationDate (ISO 8601 dates), labelNumber (0 to 7), tagNames (a list of texts), quarantineProperties (an object, or null to remove it)."),
        ], required: ["path", "values"], destructiveRepeatable,
        unconfirmedBecause: "An ordinary edit of an item's own metadata, read back and repeatable; only removing the quarantine, which cannot be undone, needs confirm=true.")

    static let getAttributes = tool(
        getAttributesName, "Read file attributes", on: "item", effect: .read,
        does: """
            Reads FileManager.attributesOfItem(atPath:) of one item (a link is described itself, with destinationOfSymbolicLink(atPath:) when it is one) and attributesOfFileSystem(forPath:) of the volume that holds it.
            """,
        returns: """
            Returns JSON {name (the file name), path (absolute), attributesOfItem and attributesOfFileSystem, each keyed by the FileAttributeKey names (type, size, posixPermissions, ownerAccountName, modificationDate, systemFreeSize, and the rest), destinationOfSymbolicLink for a link}.
            """,
        ["path": string("Item to read. \(pathHelp) \(linkHelp)")], required: ["path"], readOnly)

    static let setAttributes = tool(
        setAttributesName, "Set file attributes", on: "item", effect: .update,
        does: """
            Sets attributes of one item with FileManager.setAttributes(_:ofItemAtPath:), following a link at the end of the path, then reads them back because the system ignores a rejected attribute without an error. Changing an owner normally needs superuser rights, and a change that fails may leave others applied. Permissions, dates and flags it replaces are not kept.
            """,
        returns: """
            Returns JSON {summary, name (the file name), path (absolute), attributes (each attribute as it now reads), notApplied (the names whose value did not take effect)}.
            """,
        refuses: """
            Refuses a regular file that has other names (hard links), because its attributes are shared with them.
            """,
        [
            "path": string("Item to change. \(pathHelp) A symbolic link at the end is followed."),
            "attributes": objectProperty(
                "FileAttributeKey name to value. Settable: posixPermissions (\(posixPermissionsRange.lowerBound) to \(posixPermissionsRange.upperBound), for example 420 for rw-r--r--), ownerAccountName, groupOwnerAccountName, ownerAccountID, groupOwnerAccountID, immutable, appendOnly, extensionHidden, busy (booleans), creationDate and modificationDate (ISO 8601 dates)."),
        ], required: ["path", "attributes"], destructiveRepeatable,
        unconfirmedBecause: "An ordinary edit of an item's own attributes, read back and repeatable with the values read first.")

    static let readText = tool(
        readTextName, "Read a text file", on: "file", effect: .read,
        does: """
            Reads a window of one text file, counted in characters. UTF-8 text of any size is read with FileHandle a chunk at a time, keeping only the window; a character's position is known only by decoding everything before it, so each call reads from the first byte and stops at \(scanSeconds) seconds. Any other encoding is decoded whole with String(contentsOf:usedEncoding:), or with the encoding named, and only up to \(Render.bytes(wholeFileBytes)).
            """,
        returns: """
            Returns JSON {name (the file name), path (absolute), encoding (the one that decoded the file), sizeBytes, characters (the file's total, null when the time ran out before the end), text (the window from character_offset, \(defaultMaxCharacters) characters by default)}.
            """,
        [
            "path": string("File to read. \(pathHelp)"),
            "encoding": .object([
                "type": .string("string"),
                "description": .string(
                    "String.Encoding to decode with. Omitted, the encoding is detected."),
                "enum": .array(encodingNames.map { .string($0) }),
            ]),
            "character_offset": integer(
                "Number of characters to skip, 0 to \(characterOffsetRange.upperBound). A result that does not hold the whole file says, in its first lines, the value to pass for the rest.",
                range: characterOffsetRange, default: 0),
            "max_characters": integer(
                "The most characters to return, \(maxCharactersRange.lowerBound) to \(maxCharactersRange.upperBound).", range: maxCharactersRange,
                default: defaultMaxCharacters),
        ], required: ["path"], readOnly)

    static let grep = tool(
        grepName, "Regex search inside a folder's files", on: "folder", effect: .read,
        does: """
            Searches the lines of the UTF-8 text files in one folder for a regular expression (ICU, the dialect of NSRegularExpression), reading the files itself because Foundation has no content search. It skips hidden items, the insides of packages, every symbolic link, files that are not UTF-8 text and files over \(Render.bytes(grepFileBytes)), and stops after \(grepFileCeiling) files or \(scanSeconds) seconds.
            """,
        returns: """
            Returns \(defaultGrepLimit) matching lines to a page as JSON rows of name (the file name), path (absolute), lineNumber (from 1) and line (clipped to \(grepLineWidth) characters), in the order the folder is walked.
            """,
        [
            "path": string("Folder to walk. \(pathHelp)"),
            "pattern": string("Regular expression to match against each line."),
            "ignore_case": boolean("Match case-insensitively.", default: true),
            "name_pattern": string(
                "Only read files whose name matches this regular expression, ignoring case, for example \"\\\\.swift$\"."),
            "limit": limit("matching lines", range: grepLimitRange, default: defaultGrepLimit),
            "offset": offset,
        ], required: ["path", "pattern"], readOnly)

    static let write = tool(
        writeName, "Write a text file", on: "file", effect: .update,
        does: """
            Writes UTF-8 text to one file. By default it creates the file with Data.write(to:options:) and the withoutOverwriting option, so an existing file is never replaced. overwrite=true writes the new contents to a copy of the file made in a hidden folder beside it with FileManager.copyItem, which carries its Finder tags, extended attributes, flags, permissions and creation date, then swaps the copy in with FileManager.replaceItemAt: a failure leaves the original whole, and the old contents are discarded on success (this server keeps no copy). A hard link to the file keeps the old contents. append=true adds to the end with FileHandle (creating the file when absent). offset writes in place at that byte position of an existing file with FileHandle, and truncate then cuts the file at the end of what was written.
            """,
        returns: """
            Returns JSON {summary, name (the file name), path (absolute), bytesWritten, created (whether the file is new), sizeBytes (the size read back after the write)}.
            """,
        refuses: """
            Refuses to replace an existing file without overwrite=true, overwrite=true or offset on an existing file without expected_name, an expected_name that differs from the file's name, overwrite together with append, and append or offset on a file that has other names (hard links), which they would change too.
            """,
        [
            "path": string("File to write. \(pathHelp)"),
            "contents": string("The text to write. Written as UTF-8 exactly as given: no newline is added."),
            "overwrite": boolean("Replace a file that already exists.", default: false),
            "expected_name": string(
                "Required with overwrite=true, and with offset on an existing file: the file name of the file being changed, for example report.txt. Letter case and surrounding spaces are ignored. When it differs from the file's present name nothing is changed and the call fails, giving both names."),
            "append": boolean("Add to the end of the file instead of replacing it.", default: false),
            "offset": integer(
                "Byte position at which to write inside an existing file, 0 to \(writeOffsetRange.upperBound). Not with append or overwrite.",
                range: writeOffsetRange),
            "truncate": boolean(
                "With offset: cut the file at the end of the written bytes.", default: false),
        ], required: ["path", "contents"], destructive,
        unconfirmedBecause: "A new file is created by default, replacing one needs overwrite=true with expected_name, and so does writing at an offset of an existing file, which names the file being changed; append only adds.")

    static let edit = tool(
        editName, "Replace exact text in a file", on: "file", effect: .update,
        does: """
            Replaces an exact string in one UTF-8 text file of at most \(Render.bytes(wholeFileBytes)) with another, literally, whitespace and line endings included, and writes the new contents the way \(writeName) overwrite=true does, through a copy swapped in with FileManager.replaceItemAt that keeps the file's Finder tags, extended attributes, flags, permissions and creation date, and leaves the original whole on a failure. The old text is not kept. Foundation has no text edit.
            """,
        returns: """
            Returns JSON {summary, name (the file name), path (absolute), replacements (how many were made), bytesWritten (the new size)}.
            """,
        refuses: """
            Refuses, and writes nothing, when the number of occurrences found differs from expected_count.
            """,
        [
            "path": string("File to edit. \(pathHelp)"),
            "find": string("Exact text to replace, whitespace included."),
            "replace": string("Text to put in its place. \"\" deletes the passage."),
            "expected_count": integer(
                "How many occurrences you expect, \(expectedCountRange.lowerBound) to \(expectedCountRange.upperBound). The file is not touched if it disagrees.",
                range: expectedCountRange, default: 1),
        ], required: ["path", "find", "replace"], destructive,
        unconfirmedBecause: "The call changes nothing unless the text occurs exactly expected_count times, and the caller supplies both the old and the new text.")

    static let createDirectory = tool(
        createDirectoryName, "Create a folder", on: "folder", effect: .create,
        does: """
            Creates one folder with FileManager.createDirectory(at:withIntermediateDirectories:attributes:), and with withIntermediateDirectories=true, the default, every missing folder above it too. A folder that already exists is left as it is.
            """,
        returns: """
            Returns JSON {summary, name (the folder's name), path (absolute), created (whether it is new), alsoCreated (the paths of the missing folders above it that were created too, outermost first)}.
            """,
        [
            "path": string("Folder to create. \(pathHelp)"),
            "withIntermediateDirectories": boolean(
                "Create the missing folders above it too.", default: true),
            "posixPermissions": integer(
                "The posixPermissions attribute of a created folder, \(posixPermissionsRange.lowerBound) to \(posixPermissionsRange.upperBound).", range: posixPermissionsRange),
        ], required: ["path"], idempotentWrite)

    static let copyItem = tool(
        copyItemName, "Copy an item", on: "item", effect: .create,
        does: """
            Copies a file or folder with FileManager.copyItem(at:to:), changing nothing at the source. A link is copied as a link. It stops after \(timeoutSeconds) seconds with an error while the copy carries on.
            """,
        returns: """
            Returns JSON {summary, at (the source path), atName (its file name), to (the copy's path), toName (its file name)}.
            """,
        refuses: """
            Refuses a destination that exists, and one inside the source.
            """,
        [
            "at": string("What to copy. \(pathHelp) \(linkHelp)"),
            "to": string("Where the copy goes, including its name. \(pathHelp)"),
        ], required: ["at", "to"], additive)

    static let moveItem = tool(
        moveItemName, "Move or rename an item", on: "item", effect: .update,
        does: """
            Moves a file or folder with FileManager.moveItem(at:to:), which is also how it is renamed. A link is moved as a link. Across volumes it copies and then removes the source, and it stops after \(timeoutSeconds) seconds with an error while the move carries on.
            """,
        returns: """
            Returns JSON {summary, at (the old path), atName (the old file name), to (the new path), toName (the new file name)}.
            """,
        refuses: """
            Refuses a destination that exists, one inside the source, an expected_name that differs from the item's name, and any of the folders this server works in (Desktop, Documents, Code, Downloads) as the source.
            """,
        [
            "at": string("What to move. \(pathHelp) \(linkHelp)"),
            "to": string("Where it goes, including its name. \(pathHelp)"),
            "expected_name": expectedName("item at `at`"),
        ], required: ["at", "to", "expected_name"], additive)

    static let replaceItem = tool(
        replaceItemName, "Replace an item with another", on: "item", effect: .update,
        does: """
            Replaces the contents of one item with another item using FileManager.replaceItemAt(_:withItemAt:backupItemName:options:), which loses no data on failure. The new item is consumed: it no longer exists afterwards. The original's old contents are lost unless a backup is named and kept, and cannot be recovered otherwise. Both must be on one volume. The backup, if named, goes in the original's folder.
            """,
        returns: """
            Returns JSON {summary, name (the replaced item's file name), path (absolute), resultingPath, backupPath (null unless a backup is kept), consumedName and consumedPath (the item that was used up)}.
            """,
        refuses: """
            Refuses without confirm=true, an expected_name that differs from the name of the item at `at`, a backup name that is already taken, and any of the folders this server works in as either item.
            """,
        [
            "at": string("The item whose contents are replaced. \(pathHelp) \(linkHelp)"),
            "withItemAt": string("The item that holds the new contents. \(pathHelp) \(linkHelp)"),
            "expected_name": expectedName("item at `at`"),
            "backupItemName": string(
                "A file name, without a slash, under which the original is kept in its folder."),
            "options": stringArray(
                "FileManager.ItemReplacementOptions: usingNewMetadataOnly keeps only the new item's metadata; withoutDeletingBackupItem keeps the backup after success, which has no effect without backupItemName.",
                allowed: replacementOptions),
            "confirm": confirmProperty,
        ], required: ["at", "withItemAt", "expected_name", "confirm"], destructive)

    static let trashItem = tool(
        trashItemName, "Move an item to the Trash", on: "item", effect: .delete,
        does: """
            Moves a file or folder to the Trash with FileManager.trashItem(at:resultingItemURL:), where it stays until the Trash is emptied and Finder's Put Back returns it. A link is trashed itself.
            """,
        returns: """
            Returns JSON {summary, name (the file name), path (the old path), resultingItemURL (where the item landed in the Trash)}.
            """,
        refuses: """
            Refuses without confirm=true, an expected_name that differs from the item's name, and any of the folders this server works in (Desktop, Documents, Code, Downloads).
            """,
        [
            "path": string("What to move to the Trash. \(pathHelp) \(linkHelp)"),
            "expected_name": expectedName(),
            "confirm": confirmProperty,
        ], required: ["path", "expected_name", "confirm"], destructive)

    static let removeItem = tool(
        removeItemName, "Delete an item permanently", on: "item", effect: .delete,
        does: """
            Deletes a file or folder for good with FileManager.removeItem(at:): a folder goes with everything inside it, nothing goes to the Trash, and every old version of the item is removed too. It cannot be undone. A link is removed itself, never what it points at.
            """,
        returns: """
            Returns JSON {summary, name (the file name), path (absolute), removed (true, read back)}.
            """,
        refuses: """
            Refuses without confirm=true, an expected_name that differs from the item's name, and any of the folders this server works in (Desktop, Documents, Code, Downloads).
            """,
        [
            "path": string("What to delete. \(pathHelp) \(linkHelp)"),
            "expected_name": expectedName(),
            "confirm": confirmProperty,
        ], required: ["path", "expected_name", "confirm"], destructive)

    static let createSymbolicLink = tool(
        createSymbolicLinkName, "Create a symbolic link", on: "link", effect: .create,
        does: """
            Creates a symbolic link with FileManager.createSymbolicLink(at:withDestinationURL:). The link stores the destination's canonical absolute path.
            """,
        returns: """
            Returns JSON {summary, name (the link's file name), path (the link's path), destination (the path it stores), destinationName (its file name)}.
            """,
        refuses: """
            Refuses a link path that exists.
            """,
        [
            "at": string("Where the link is created, including its name. \(pathHelp)"),
            "withDestinationURL": string(
                "What the link points at; it need not exist, but it must lie inside \(folderList). \(pathHelp)"),
        ], required: ["at", "withDestinationURL"], additive)

    static let linkItem = tool(
        linkItemName, "Create a hard link", on: "link", effect: .create,
        does: """
            Creates a hard link with FileManager.linkItem(at:to:): a second name for the same file contents, so metadata changes show through either name. \(writeName) refuses append and offset on a file that has other names, and overwrite and edit replace one name only. A folder gets new folders holding hard links of its items.
            """,
        returns: """
            Returns JSON {summary, at (the existing item's path), atName (its file name), to (the new link's path), toName (its file name)}.
            """,
        refuses: """
            Refuses a new link path that exists.
            """,
        [
            "at": string("The existing item. \(pathHelp) \(linkHelp)"),
            "to": string("Where the hard link is created, including its name. \(pathHelp)"),
        ], required: ["at", "to"], additive)

    static let createAlias = tool(
        createAliasName, "Create a Finder alias", on: "alias", effect: .create,
        does: """
            Creates an alias file: URL.bookmarkData(options: .suitableForBookmarkFile) of the target, written with URL.writeBookmarkData(_:to:). The alias is read back to check that it resolves to the target.
            """,
        returns: """
            Returns JSON {summary, name (the alias file's name), path (its path), resolvesTo (the target's path), resolvesToName (its file name)}.
            """,
        refuses: """
            Refuses an alias path that exists and a target that does not exist.
            """,
        [
            "at": string("Where the alias file is created. \(pathHelp)"),
            "to": string("What the alias points at; it must exist. \(pathHelp)"),
        ], required: ["at", "to"], additive)

    static let resolveAlias = tool(
        resolveAliasName, "Resolve a Finder alias", on: "alias", effect: .read,
        does: """
            Resolves an alias file with URL(resolvingAliasFileAt:options:) without UI and without mounting a volume.
            """,
        returns: """
            Returns JSON {summary, name (the alias file's name), path (its path), resolvesTo (the target's path), resolvesToName (its file name)}.
            """,
        refuses: """
            Refuses an alias that leads outside \(folderList), without saying where it leads.
            """,
        ["path": string("The alias file. \(pathHelp)")], required: ["path"], readOnly)

    static let contentsEqual = tool(
        contentsEqualName, "Compare two items", on: "item", effect: .read,
        does: """
            Compares two files or two folders with FileManager.contentsEqual(atPath:andPath:): for files their size and then their bytes, for folders their lists of items and the contents of each. A link is compared as a link, never followed.
            """,
        returns: """
            Returns JSON {path1, name1 (the first item's path and file name), path2, name2 (the second's), equal (true or false)}.
            """,
        [
            "path1": string("First item. \(pathHelp) \(linkHelp)"),
            "path2": string("Second item. \(pathHelp) \(linkHelp)"),
        ], required: ["path1", "path2"], readOnly)

    static let getRelationship = tool(
        getRelationshipName, "Relationship of an item to a folder", on: "item", effect: .read,
        does: """
            Asks FileManager.getRelationship(_:ofDirectoryAt:toItemAt:) how an item relates to a folder.
            """,
        returns: """
            Returns JSON {directory, directoryName (the folder's path and file name), item, itemName (the item's path and file name), relationship (contains: the folder holds the item; same: they are one folder; other)}.
            """,
        [
            "directory": string("The folder. \(pathHelp)"),
            "item": string("The item. \(pathHelp)"),
        ], required: ["directory", "item"], readOnly)

    static let listVolumes = tool(
        listVolumesName, "List mounted volumes", on: "volume", effect: .read,
        does: """
            Lists FileManager.mountedVolumeURLs(includingResourceValuesForKeys:options:): every volume macOS reports as mounted, whether or not it holds a folder this server reaches. Reading a volume's files is a separate matter: only \(folderList) are reachable.
            """,
        returns: """
            Returns \(defaultVolumeLimit) volumes to a page as JSON rows of name (the mount point's file name), path (the mount point) and the chosen keys, in the order the system gives them. A row whose values could not be read has null keys and an error field with the kind of failure.
            """,
        [
            "keys": stringArray(
                "Resource values to read for each volume. \(keysHelp) Default: \(defaultVolumeKeys.joined(separator: ", "))."),
            "skipHiddenVolumes": boolean("The skipHiddenVolumes option.", default: false),
            "limit": limit("volumes", range: volumeLimitRange, default: defaultVolumeLimit),
            "offset": offset,
        ], readOnly)

    static let unmountVolume = tool(
        unmountVolumeName, "Unmount a volume", on: "volume", effect: .update,
        does: """
            Unmounts the volume mounted at a path with FileManager.unmountVolume(at:options:). An encrypted volume is locked again. Without withoutUI the system may show a dialog that delays the answer. Only an ejectable or removable volume is unmounted.
            """,
        returns: """
            Returns JSON {summary, name (the mount point's file name), path (the mount point), unmounted (true, read back)}.
            """,
        refuses: """
            Refuses without confirm=true, an expected_name that differs from the mount point's file name, a path that is not a volume's mount point, the startup volume and the volumes under /System/Volumes, and any volume that is neither ejectable nor removable.
            """,
        [
            "path": string("The volume's mount point, for example /Volumes/Backup, as the path of a row of \(listVolumesName). ~ and symbolic links are resolved."),
            "expected_name": expectedName("mount point"),
            "options": stringArray(
                "FileManager.UnmountOptions: allPartitionsAndEjectDisk unmounts every volume of the disk and ejects it; withoutUI shows no dialog. Default: [withoutUI].",
                allowed: unmountOptions),
            "confirm": confirmProperty,
        ], required: ["path", "expected_name", "confirm"], destructive)

    static let startDownloading = tool(
        startDownloadingName, "Start downloading an iCloud item", on: "item", effect: .update,
        does: """
            Starts downloading an iCloud Drive item that is stored only in the cloud, with FileManager.startDownloadingUbiquitousItem(at:). The call returns when the download is requested, not when it ends.
            """,
        returns: """
            Returns JSON {summary, name (the file name), path (absolute), state (isUbiquitousItem, ubiquitousItemDownloadingStatus, ubiquitousItemIsDownloading and ubiquitousItemIsUploading afterwards)}.
            """,
        ["path": string("The iCloud item. \(pathHelp)")], required: ["path"], openWorld(idempotentWrite),
        unconfirmedBecause: "It only asks the file provider to download an item the person already keeps in iCloud: nothing is lost and nothing leaves the Mac.")

    static let evict = tool(
        evictName, "Evict an iCloud item's local copy", on: "item", effect: .update,
        does: """
            Removes the local copy of an iCloud Drive item and keeps it in the cloud, with FileManager.evictUbiquitousItem(at:). The item stays listed and can be downloaded again.
            """,
        returns: """
            Returns JSON {summary, name (the file name), path (absolute), state (isUbiquitousItem and ubiquitousItemDownloadingStatus afterwards)}.
            """,
        ["path": string("The iCloud item. \(pathHelp)")], required: ["path"], openWorld(idempotentWrite),
        unconfirmedBecause: "The item stays in iCloud and downloads again on demand, and the file provider refuses an item that has not been uploaded yet.")

    static let pauseSync = tool(
        pauseSyncName, "Pause syncing an item", on: "item", effect: .update,
        does: """
            Pauses syncing of one item with FileManager.pauseSyncForUbiquitousItem(at:): the file provider neither uploads local changes nor downloads remote ones. The pause outlives this server.
            """,
        returns: """
            Returns JSON {summary, name (the file name), path (absolute), paused (true)}.
            """,
        ["path": string("The item. \(pathHelp)")], required: ["path"], openWorld(idempotentWrite),
        unconfirmedBecause: "Pausing loses nothing, and \(resumeSyncName) ends it.")

    static let resumeSync = tool(
        resumeSyncName, "Resume syncing an item", on: "item", effect: .update,
        does: """
            Resumes syncing of a paused item with FileManager.resumeSyncForUbiquitousItem(at:with:). dropLocalChanges discards the local edits.
            """,
        returns: """
            Returns JSON {summary, name (the file name), path (absolute), behavior (the one used)}.
            """,
        refuses: """
            Refuses behavior=dropLocalChanges without confirm=true.
            """,
        [
            "path": string("The paused item. \(pathHelp)"),
            "behavior": choice(
                "NSFileManagerResumeSyncBehavior: preserveLocalChanges keeps the local edits; afterUploadWithFailOnConflict uploads them and fails on a conflict; dropLocalChanges discards them for the server's version.",
                allowed: resumeBehaviors, default: "preserveLocalChanges"),
            "confirm": .object([
                "type": .string("boolean"),
                "description": .string("Required for behavior=dropLocalChanges. Otherwise it is not needed."),
            ]),
        ], required: ["path"], openWorld(destructive),
        unconfirmedBecause: "Only behavior=dropLocalChanges, the one behavior that discards edits, needs confirm=true; the other two keep them.")

    static let uploadLocalVersion = tool(
        uploadLocalVersionName, "Upload an item's local version", on: "item", effect: .send,
        does: """
            Uploads the local version of a paused item with FileManager.uploadLocalVersionOfUbiquitousItem(at:withConflictResolutionPolicy:). The file's contents leave this Mac for the file provider's server.
            """,
        returns: """
            Returns JSON {summary, name (the file name), path (absolute), version: {versionIdentifier, localizedName, localizedNameOfSavingComputer, originatorNameComponents, modificationDate, isConflict, isResolved, isDiscardable, hasLocalContents, hasThumbnail}}.
            """,
        refuses: """
            Refuses without confirm=true and an expected_name that differs from the item's name.
            """,
        [
            "path": string("The item. \(pathHelp)"),
            "expected_name": expectedName(),
            "conflictResolutionPolicy": choice(
                "NSFileManagerUploadLocalVersionConflictPolicy: default follows the file provider; failOnConflict fails the upload when the server's version differs, on providers that support it.",
                allowed: conflictPolicies, default: "default"),
            "confirm": confirmProperty,
        ], required: ["path", "expected_name", "confirm"], openWorld(additive))

    static let replaceWithLatestRemoteVersion = tool(
        replaceWithLatestRemoteVersionName, "Replace an item with its latest remote version", on: "item", effect: .update,
        does: """
            Fetches the newest server version of an item with FileManager.fetchLatestRemoteVersionOfItem(at:) and, when the server has a newer one and syncing is not paused, REPLACES the local item with it. Local edits not yet uploaded are then lost. When syncing is paused the version stays in a side location; with no newer version, the current one is returned.
            """,
        returns: """
            Returns JSON {summary, name (the file name), path (absolute), version: {versionIdentifier, localizedName, localizedNameOfSavingComputer, originatorNameComponents, modificationDate, isConflict, isResolved, isDiscardable, hasLocalContents, hasThumbnail}}.
            """,
        refuses: """
            Refuses without confirm=true and an expected_name that differs from the item's name.
            """,
        [
            "path": string("The item. \(pathHelp)"),
            "expected_name": expectedName(),
            "confirm": confirmProperty,
        ], required: ["path", "expected_name", "confirm"], openWorld(destructive))

    static let listVersions = tool(
        listVersionsName, "List an item's versions", on: "version", effect: .read,
        does: """
            Lists the NSFileVersion records of one item: the current version, the other versions, the unresolved conflicts and the versions held only in the cloud.
            """,
        returns: """
            Returns JSON {name (the item's file name), path (absolute), versions: \(defaultVersionLimit) rows to a page, current first, then in the order the system gives each kind, each {kind, versionIdentifier (pass it to the version tools), localizedName, localizedNameOfSavingComputer, originatorNameComponents, modificationDate, isConflict, isResolved, isDiscardable, hasLocalContents, hasThumbnail}}.
            """,
        [
            "path": string("The item. \(pathHelp)"),
            "kinds": stringArray(
                "Which kinds to list. nonlocal asks the file provider for versions held only in the cloud, and fails for an item that has none. Default: current, other, unresolvedConflict.", allowed: versionKinds),
            "limit": limit("versions", range: versionLimitRange, default: defaultVersionLimit),
            "offset": offset,
        ], required: ["path"], readOnly)

    static let addVersion = tool(
        addVersionName, "Add a version", on: "version", effect: .create,
        does: """
            Stores a copy of a file as a new version of an item with NSFileVersion.addOfItem(at:withContentsOf:options:), inside a coordinated write.
            """,
        returns: """
            Returns JSON {summary, name (the item's file name), path (absolute), version: {versionIdentifier, localizedName, localizedNameOfSavingComputer, originatorNameComponents, modificationDate, isConflict, isResolved, isDiscardable, hasLocalContents, hasThumbnail}}.
            """,
        [
            "path": string("The item the version belongs to. \(pathHelp)"),
            "contentsOf": string("The file whose contents become the version; it is copied. \(pathHelp)"),
        ], required: ["path", "contentsOf"], additive)

    static let replaceVersion = tool(
        replaceVersionName, "Restore a version", on: "item", effect: .update,
        does: """
            Replaces the item's contents with a version's, with NSFileVersion.replaceItem(at:options:), inside a coordinated write. The current contents are lost unless they are themselves a version.
            """,
        returns: """
            Returns JSON {summary, name (the file name), path (absolute), replaced (true)}.
            """,
        refuses: """
            Refuses without confirm=true, an expected_name that differs from the item's name, and a regular file that has other names (hard links).
            """,
        [
            "path": string("The item. \(pathHelp)"),
            "expected_name": expectedName(),
            "versionIdentifier": string("A versionIdentifier from \(listVersionsName)."),
            "confirm": confirmProperty,
        ], required: ["path", "expected_name", "versionIdentifier", "confirm"], destructive)

    static let resolveVersion = tool(
        resolveVersionName, "Mark a conflict resolved", on: "version", effect: .update,
        does: """
            Sets isResolved to true on a conflict version, which removes it from the unresolved conflicts. The version and its contents stay until removed.
            """,
        returns: """
            Returns JSON {summary, name (the item's file name), path (absolute), version: {versionIdentifier, localizedName, localizedNameOfSavingComputer, originatorNameComponents, modificationDate, isConflict, isResolved, isDiscardable, hasLocalContents, hasThumbnail}}.
            """,
        refuses: """
            Refuses a version that is not a conflict.
            """,
        [
            "path": string("The item. \(pathHelp)"),
            "versionIdentifier": string("A versionIdentifier from \(listVersionsName)."),
        ], required: ["path", "versionIdentifier"], idempotentWrite)

    static let removeVersion = tool(
        removeVersionName, "Remove versions", on: "version", effect: .delete,
        does: """
            Deletes one version with NSFileVersion.remove(), or with others=true every version except the current one with NSFileVersion.removeOtherVersionsOfItem(at:), inside a coordinated write. It cannot be undone.
            """,
        returns: """
            Returns JSON {summary, name (the item's file name), path (absolute), removed (version, or everyOtherVersion)}.
            """,
        refuses: """
            Refuses without confirm=true, an expected_name that differs from the item's name, and the current version.
            """,
        [
            "path": string("The item. \(pathHelp)"),
            "expected_name": expectedName(),
            "versionIdentifier": string(
                "A versionIdentifier from \(listVersionsName). Omit it with others=true."),
            "others": boolean("Remove every version except the current one.", default: false),
            "confirm": confirmProperty,
        ], required: ["path", "expected_name", "confirm"], destructive)
}
