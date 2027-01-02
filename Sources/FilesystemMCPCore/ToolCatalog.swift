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
    public static let renameItemName = "filesystem_rename_item"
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
            ChosenFolders.tool(prefix: "filesystem"),
            status, contentsOfDirectory, enumerate, getResourceValues, setResourceValues,
            getAttributes, setAttributes, readText, grep, write, edit, createDirectory, copyItem,
            moveItem, renameItem, replaceItem, trashItem, removeItem, createSymbolicLink, linkItem,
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
        integer("\(things) to return.", range: range, default: def)
    }

    private static let offset = integer("Rows to skip.", range: offsetRange, default: 0)

    private static func stringArray(
        _ description: String, allowed: [String]? = nil, default def: [String]? = nil
    ) -> Value {
        var items: [String: Value] = ["type": .string("string")]
        if let allowed { items["enum"] = .array(allowed.map { .string($0) }) }
        var schema: [String: Value] = [
            "type": .string("array"), "items": .object(items), "description": .string(description),
        ]
        if let def { schema["default"] = .array(def.map { .string($0) }) }
        return .object(schema)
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

    private static let confirmProperty: Value = .object([
        "type": .string("boolean"),
        "description": .string("Acknowledges the effect of the call."),
    ])

    private static func expectedName(_ what: String = "item") -> Value {
        string("The file name the \(what) has now.")
    }

    private static let keysHelp = "Resource value names to read."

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
        _ properties: [String: Value], required: [String] = [], _ annotations: Tool.Annotations,
        unconfirmedBecause: String? = nil
    ) -> Tool {
        Tool(
            name: name, title: title, description: does,
            inputSchema: object(properties: properties, required: required),
            annotations: annotations, effect: effect, on: kind, unconfirmedBecause: unconfirmedBecause)
    }

    private static func path(_ what: String) -> Value { string(what) }

    static let status = tool(
        statusName, "Folders the person chose", on: "status", effect: .read,
        does: "Shows the folders the person chose for this server, and the path of its program file.",
        [:], readOnly)

    static let contentsOfDirectory = tool(
        contentsOfDirectoryName, "Contents of a folder", on: "folder", effect: .read,
        does: "Lists the items directly inside a folder with chosen resource values.",
        [
            "path": path("Folder to list."),
            "keys": stringArray(keysHelp, default: defaultContentsKeys),
            "skipsHiddenFiles": boolean("Leave out hidden items.", default: false),
            "limit": limit("Items", range: contentsLimitRange, default: defaultContentsLimit),
            "offset": offset,
        ], required: ["path"], readOnly)

    static let enumerate = tool(
        enumerateName, "Enumerate a folder's descendants", on: "folder", effect: .read,
        does: "Walks a folder and everything below it, reading chosen resource values of each item.",
        [
            "path": path("Folder to walk."),
            "keys": stringArray(keysHelp, default: defaultContentsKeys),
            "skipsSubdirectoryDescendants": boolean("Report only direct children.", default: false),
            "skipsPackageDescendants": boolean("Treat packages as items, not folders.", default: false),
            "skipsHiddenFiles": boolean("Leave out hidden items.", default: false),
            "maximumLevel": integer(
                "Deepest level to report; a direct child is level 1.",
                range: maximumLevelRange, default: maximumLevelRange.upperBound),
            "limit": limit("Items", range: enumerateLimitRange, default: defaultEnumerateLimit),
            "offset": offset,
        ], required: ["path"], readOnly)

    static let getResourceValues = tool(
        getResourceValuesName, "Read resource values", on: "item", effect: .read,
        does: "Reads chosen resource values of an item: type, size, dates, tags, volume and iCloud state.",
        [
            "path": path("Item to read. A final symbolic link or Finder alias is the item itself."),
            "keys": stringArray(keysHelp),
        ], required: ["path", "keys"], readOnly)

    static let setResourceValues = tool(
        setResourceValuesName, "Set resource values", on: "item", effect: .update,
        does: "Sets writable resource values of an item: flags, dates, label, tags and quarantine.",
        [
            "path": path("Item to change."),
            "confirm": confirmProperty,
            "values": objectProperty("Resource value name to its new value."),
        ], required: ["path", "values"], destructiveRepeatable,
        unconfirmedBecause: "An ordinary edit of an item's own metadata, read back and repeatable; only removing the quarantine, which cannot be undone, needs confirm=true.")

    static let getAttributes = tool(
        getAttributesName, "Read file attributes", on: "item", effect: .read,
        does: "Reads the file attributes of an item and of the volume that holds it.",
        ["path": path("Item to read. A final symbolic link or Finder alias is the item itself.")], required: ["path"], readOnly)

    static let setAttributes = tool(
        setAttributesName, "Set file attributes", on: "item", effect: .update,
        does: "Sets file attributes of an item: mode, owner, flags and dates.",
        [
            "path": path("Item to change."),
            "attributes": objectProperty("FileAttributeKey name to its new value."),
        ], required: ["path", "attributes"], destructiveRepeatable,
        unconfirmedBecause: "An ordinary edit of an item's own attributes, read back and repeatable with the values read first.")

    static let readText = tool(
        readTextName, "Read a text file", on: "file", effect: .read,
        does: "Reads part of a text file, counted in characters.",
        [
            "path": path("File to read."),
            "encoding": .object([
                "type": .string("string"),
                "description": .string("Text encoding to decode with; omitted, it is detected."),
                "enum": .array(encodingNames.map { .string($0) }),
            ]),
            "character_offset": integer("Characters to skip.", range: characterOffsetRange, default: 0),
            "max_characters": integer(
                "Characters to return.", range: maxCharactersRange, default: defaultMaxCharacters),
        ], required: ["path"], readOnly)

    static let grep = tool(
        grepName, "Regex search inside a folder's files", on: "folder", effect: .read,
        does: "Searches the lines of the text files in a folder for a regular expression.",
        [
            "path": path("Folder to search."),
            "pattern": string("Regular expression to match against each line."),
            "ignore_case": boolean("Match case-insensitively.", default: true),
            "name_pattern": string("Only read files whose name matches this regular expression."),
            "limit": limit("Matching lines", range: grepLimitRange, default: defaultGrepLimit),
            "offset": offset,
        ], required: ["path", "pattern"], readOnly)

    static let write = tool(
        writeName, "Write a text file", on: "file", effect: .update,
        does: "Writes text to a file: creates it, replaces its contents, appends to it or writes at a byte offset.",
        [
            "path": path("File to write."),
            "contents": string("The text to write, exactly as given."),
            "overwrite": boolean("Replace a file that exists.", default: false),
            "expected_name": string("The file name of the existing file being changed."),
            "append": boolean("Add to the end of the file.", default: false),
            "offset": integer(
                "Byte position to write at inside an existing file.", range: writeOffsetRange),
            "truncate": boolean("Cut the file at the end of the written bytes.", default: false),
        ], required: ["path", "contents"], destructive,
        unconfirmedBecause: "A new file is created by default, replacing one needs overwrite=true with expected_name, and so does writing at an offset of an existing file, which names the file being changed; append only adds.")

    static let edit = tool(
        editName, "Replace exact text in a file", on: "file", effect: .update,
        does: "Replaces an exact piece of text in a text file with other text.",
        [
            "path": path("File to edit."),
            "find": string("Exact text to replace, whitespace included."),
            "replace": string("Text to put in its place; empty deletes the passage."),
            "expected_count": integer(
                "How many occurrences are expected.", range: expectedCountRange, default: 1),
        ], required: ["path", "find", "replace"], destructive,
        unconfirmedBecause: "The call changes nothing unless the text occurs exactly expected_count times, and the caller supplies both the old and the new text.")

    static let createDirectory = tool(
        createDirectoryName, "Create a folder", on: "folder", effect: .create,
        does: "Creates a folder, and the missing folders above it.",
        [
            "path": path("Folder to create."),
            "withIntermediateDirectories": boolean("Create the missing folders above it too.", default: true),
            "posixPermissions": integer(
                "Mode of the created folder as a whole number.", range: posixPermissionsRange),
        ], required: ["path"], idempotentWrite)

    static let copyItem = tool(
        copyItemName, "Copy an item", on: "item", effect: .create,
        does: "Copies a file or folder to a new path and leaves the source as it is.",
        [
            "at": path("What to copy."),
            "to": path("Where the copy goes, including its name."),
        ], required: ["at", "to"], additive)

    static let moveItem = tool(
        moveItemName, "Move an item", on: "item", effect: .update,
        does: "Moves a file or folder to another path, keeping its name.",
        [
            "at": path("What to move."),
            "to": path("Where it goes, ending in the item's own name."),
            "expected_name": expectedName("item at `at`"),
        ], required: ["at", "to", "expected_name"], additive)

    static let renameItem = tool(
        renameItemName, "Rename an item", on: "item", effect: .update,
        does: "Renames a file or folder inside the folder that holds it.",
        [
            "at": path("What to rename."),
            "new_name": string("The new file name, without a slash."),
            "expected_name": expectedName("item at `at`"),
        ], required: ["at", "new_name", "expected_name"], additive)

    static let replaceItem = tool(
        replaceItemName, "Replace an item with another", on: "item", effect: .update,
        does: "Replaces the contents of one item with another item, which is consumed.",
        [
            "at": path("The item whose contents are replaced."),
            "withItemAt": path("The item that holds the new contents."),
            "expected_name": expectedName("item at `at`"),
            "backupItemName": string("File name under which the original is kept in its folder."),
            "options": stringArray("Replacement options.", allowed: replacementOptions),
            "confirm": confirmProperty,
        ], required: ["at", "withItemAt", "expected_name", "confirm"], destructive)

    static let trashItem = tool(
        trashItemName, "Move an item to the Trash", on: "item", effect: .delete,
        does: "Moves a file or folder to the Trash.",
        [
            "path": path("What to move to the Trash."),
            "expected_name": expectedName(),
            "confirm": confirmProperty,
        ], required: ["path", "expected_name", "confirm"], destructive)

    static let removeItem = tool(
        removeItemName, "Delete an item permanently", on: "item", effect: .delete,
        does: "Deletes a file or folder for good, with everything inside it and its old versions.",
        [
            "path": path("What to delete."),
            "expected_name": expectedName(),
            "confirm": confirmProperty,
        ], required: ["path", "expected_name", "confirm"], destructive)

    static let createSymbolicLink = tool(
        createSymbolicLinkName, "Create a symbolic link", on: "link", effect: .create,
        does: "Creates a symbolic link to an item.",
        [
            "at": path("Where the link is created, including its name."),
            "withDestinationURL": path("What the link points at."),
        ], required: ["at", "withDestinationURL"], additive)

    static let linkItem = tool(
        linkItemName, "Create a hard link", on: "link", effect: .create,
        does: "Creates a hard link: a second name for the same file contents.",
        [
            "at": path("The existing item."),
            "to": path("Where the hard link is created, including its name."),
        ], required: ["at", "to"], additive)

    static let createAlias = tool(
        createAliasName, "Create a Finder alias", on: "alias", effect: .create,
        does: "Creates a Finder alias file that points at an item.",
        [
            "at": path("Where the alias file is created."),
            "to": path("What the alias points at."),
        ], required: ["at", "to"], additive)

    static let resolveAlias = tool(
        resolveAliasName, "Resolve a Finder alias", on: "alias", effect: .read,
        does: "Resolves a Finder alias file to the item it points at.",
        ["path": path("The alias file.")], required: ["path"], readOnly)

    static let contentsEqual = tool(
        contentsEqualName, "Compare two items", on: "item", effect: .read,
        does: "Compares two files or two folders byte for byte.",
        [
            "path1": path("First item."),
            "path2": path("Second item."),
        ], required: ["path1", "path2"], readOnly)

    static let getRelationship = tool(
        getRelationshipName, "Relationship of an item to a folder", on: "item", effect: .read,
        does: "Tells how an item relates to a folder: contained in it, the same, or other.",
        [
            "directory": path("The folder."),
            "item": path("The item."),
        ], required: ["directory", "item"], readOnly)

    static let listVolumes = tool(
        listVolumesName, "List mounted volumes", on: "volume", effect: .read,
        does: "Lists the mounted volumes with chosen resource values.",
        [
            "keys": stringArray(keysHelp, default: defaultVolumeKeys),
            "skipHiddenVolumes": boolean("Leave out hidden volumes.", default: false),
            "limit": limit("Volumes", range: volumeLimitRange, default: defaultVolumeLimit),
            "offset": offset,
        ], readOnly)

    static let unmountVolume = tool(
        unmountVolumeName, "Unmount a volume", on: "volume", effect: .update,
        does: "Unmounts the volume mounted at a path.",
        [
            "path": string("The volume's mount point."),
            "expected_name": expectedName("mount point"),
            "options": stringArray("Unmount options.", allowed: unmountOptions, default: ["withoutUI"]),
            "confirm": confirmProperty,
        ], required: ["path", "expected_name", "confirm"], destructive)

    static let startDownloading = tool(
        startDownloadingName, "Start downloading an iCloud item", on: "item", effect: .update,
        does: "Starts downloading an iCloud Drive item that is stored only in the cloud.",
        ["path": path("The iCloud item.")], required: ["path"], openWorld(idempotentWrite),
        unconfirmedBecause: "It only asks the file provider to download an item the person already keeps in iCloud: nothing is lost and nothing leaves the Mac.")

    static let evict = tool(
        evictName, "Evict an iCloud item's local copy", on: "item", effect: .update,
        does: "Removes the local copy of an iCloud Drive item and keeps it in the cloud.",
        ["path": path("The iCloud item.")], required: ["path"], openWorld(idempotentWrite),
        unconfirmedBecause: "The item stays in iCloud and downloads again on demand, and the file provider refuses an item that has not been uploaded yet.")

    static let pauseSync = tool(
        pauseSyncName, "Pause syncing an item", on: "item", effect: .update,
        does: "Pauses syncing of an item with iCloud Drive.",
        ["path": path("The item.")], required: ["path"], openWorld(idempotentWrite),
        unconfirmedBecause: "Pausing loses nothing, and \(resumeSyncName) ends it.")

    static let resumeSync = tool(
        resumeSyncName, "Resume syncing an item", on: "item", effect: .update,
        does: "Resumes syncing of a paused item, keeping or dropping its local changes.",
        [
            "path": path("The paused item."),
            "behavior": choice("What to do with the local changes.", allowed: resumeBehaviors, default: "preserveLocalChanges"),
            "confirm": confirmProperty,
        ], required: ["path"], openWorld(destructive),
        unconfirmedBecause: "Only behavior=dropLocalChanges, the one behavior that discards edits, needs confirm=true; the other two keep them.")

    static let uploadLocalVersion = tool(
        uploadLocalVersionName, "Upload an item's local version", on: "item", effect: .update,
        does: "Uploads the local version of a paused item to its file provider.",
        [
            "path": path("The item."),
            "expected_name": expectedName(),
            "conflictResolutionPolicy": choice("What to do when the server's version differs.", allowed: conflictPolicies, default: "default"),
            "confirm": confirmProperty,
        ], required: ["path", "expected_name", "confirm"], openWorld(additive))

    static let replaceWithLatestRemoteVersion = tool(
        replaceWithLatestRemoteVersionName, "Replace an item with its latest remote version", on: "item", effect: .update,
        does: "Replaces a local item with the newest version on the server, losing local edits not yet uploaded.",
        [
            "path": path("The item."),
            "expected_name": expectedName(),
            "confirm": confirmProperty,
        ], required: ["path", "expected_name", "confirm"], openWorld(destructive))

    static let listVersions = tool(
        listVersionsName, "List an item's versions", on: "version", effect: .read,
        does: "Lists the versions of an item: current, other, conflicting and cloud-only.",
        [
            "path": path("The item."),
            "kinds": stringArray("Which kinds of version to list.", allowed: versionKinds, default: defaultVersionKinds),
            "limit": limit("Versions", range: versionLimitRange, default: defaultVersionLimit),
            "offset": offset,
        ], required: ["path"], readOnly)

    static let addVersion = tool(
        addVersionName, "Add a version", on: "version", effect: .create,
        does: "Stores a copy of a file as a new version of an item.",
        [
            "path": path("The item the version belongs to."),
            "contentsOf": path("The file whose contents become the version."),
        ], required: ["path", "contentsOf"], additive)

    static let replaceVersion = tool(
        replaceVersionName, "Restore a version", on: "item", effect: .update,
        does: "Restores a version of an item, replacing its current contents.",
        [
            "path": path("The item."),
            "expected_name": expectedName(),
            "versionIdentifier": string("Identifier of the version to restore."),
            "confirm": confirmProperty,
        ], required: ["path", "expected_name", "versionIdentifier", "confirm"], destructive)

    static let resolveVersion = tool(
        resolveVersionName, "Mark a conflict resolved", on: "version", effect: .update,
        does: "Marks a conflict version of an item as resolved.",
        [
            "path": path("The item."),
            "versionIdentifier": string("Identifier of the conflict version."),
        ], required: ["path", "versionIdentifier"], idempotentWrite)

    static let removeVersion = tool(
        removeVersionName, "Remove versions", on: "version", effect: .delete,
        does: "Deletes one version of an item, or every version except the current one.",
        [
            "path": path("The item."),
            "expected_name": expectedName(),
            "versionIdentifier": string("Identifier of the version to delete; omitted with others."),
            "others": boolean("Delete every version except the current one.", default: false),
            "confirm": confirmProperty,
        ], required: ["path", "expected_name", "confirm"], destructive)
}
