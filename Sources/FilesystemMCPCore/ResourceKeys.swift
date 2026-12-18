import Foundation

enum ResourceKeys {
    static let readable: [(name: String, key: URLResourceKey)] = [
        ("addedToDirectoryDate", .addedToDirectoryDateKey),
        ("applicationIsScriptable", .applicationIsScriptableKey),
        ("attributeModificationDate", .attributeModificationDateKey),
        ("canonicalPath", .canonicalPathKey),
        ("contentAccessDate", .contentAccessDateKey),
        ("contentModificationDate", .contentModificationDateKey),
        ("contentType", .contentTypeKey),
        ("creationDate", .creationDateKey),
        ("directoryEntryCount", .directoryEntryCountKey),
        ("documentIdentifier", .documentIdentifierKey),
        ("fileAllocatedSize", .fileAllocatedSizeKey),
        ("fileContentIdentifier", .fileContentIdentifierKey),
        ("fileIdentifier", .fileIdentifierKey),
        ("fileProtection", .fileProtectionKey),
        ("fileResourceIdentifier", .fileResourceIdentifierKey),
        ("fileResourceType", .fileResourceTypeKey),
        ("fileSize", .fileSizeKey),
        ("generationIdentifier", .generationIdentifierKey),
        ("hasHiddenExtension", .hasHiddenExtensionKey),
        ("isAliasFile", .isAliasFileKey),
        ("isApplication", .isApplicationKey),
        ("isDirectory", .isDirectoryKey),
        ("isExcludedFromBackup", .isExcludedFromBackupKey),
        ("isExecutable", .isExecutableKey),
        ("isHidden", .isHiddenKey),
        ("isMountTrigger", .isMountTriggerKey),
        ("isPackage", .isPackageKey),
        ("isPurgeable", .isPurgeableKey),
        ("isReadable", .isReadableKey),
        ("isRegularFile", .isRegularFileKey),
        ("isSparse", .isSparseKey),
        ("isSymbolicLink", .isSymbolicLinkKey),
        ("isSystemImmutable", .isSystemImmutableKey),
        ("isUbiquitousItem", .isUbiquitousItemKey),
        ("isUserImmutable", .isUserImmutableKey),
        ("isVolume", .isVolumeKey),
        ("isWritable", .isWritableKey),
        ("labelNumber", .labelNumberKey),
        ("linkCount", .linkCountKey),
        ("localizedLabel", .localizedLabelKey),
        ("localizedName", .localizedNameKey),
        ("localizedTypeDescription", .localizedTypeDescriptionKey),
        ("mayHaveExtendedAttributes", .mayHaveExtendedAttributesKey),
        ("mayShareFileContent", .mayShareFileContentKey),
        ("name", .nameKey),
        ("parentDirectory", .parentDirectoryURLKey),
        ("path", .pathKey),
        ("preferredIOBlockSize", .preferredIOBlockSizeKey),
        ("quarantineProperties", .quarantinePropertiesKey),
        ("tagNames", .tagNamesKey),
        ("totalFileAllocatedSize", .totalFileAllocatedSizeKey),
        ("totalFileSize", .totalFileSizeKey),
        ("ubiquitousItemContainerDisplayName", .ubiquitousItemContainerDisplayNameKey),
        ("ubiquitousItemDownloadRequested", .ubiquitousItemDownloadRequestedKey),
        ("ubiquitousItemDownloadingError", .ubiquitousItemDownloadingErrorKey),
        ("ubiquitousItemDownloadingStatus", .ubiquitousItemDownloadingStatusKey),
        ("ubiquitousItemHasUnresolvedConflicts", .ubiquitousItemHasUnresolvedConflictsKey),
        ("ubiquitousItemIsDownloading", .ubiquitousItemIsDownloadingKey),
        ("ubiquitousItemIsExcludedFromSync", .ubiquitousItemIsExcludedFromSyncKey),
        ("ubiquitousItemIsShared", .ubiquitousItemIsSharedKey),
        ("ubiquitousItemIsUploaded", .ubiquitousItemIsUploadedKey),
        ("ubiquitousItemIsUploading", .ubiquitousItemIsUploadingKey),
        ("ubiquitousItemSupportedSyncControls", .ubiquitousItemSupportedSyncControlsKey),
        ("ubiquitousItemUploadingError", .ubiquitousItemUploadingErrorKey),
        ("ubiquitousSharedItemCurrentUserPermissions", .ubiquitousSharedItemCurrentUserPermissionsKey),
        ("ubiquitousSharedItemCurrentUserRole", .ubiquitousSharedItemCurrentUserRoleKey),
        ("ubiquitousSharedItemMostRecentEditorNameComponents", .ubiquitousSharedItemMostRecentEditorNameComponentsKey),
        ("ubiquitousSharedItemOwnerNameComponents", .ubiquitousSharedItemOwnerNameComponentsKey),
        ("volume", .volumeURLKey),
        ("volumeAvailableCapacity", .volumeAvailableCapacityKey),
        ("volumeAvailableCapacityForImportantUsage", .volumeAvailableCapacityForImportantUsageKey),
        ("volumeAvailableCapacityForOpportunisticUsage", .volumeAvailableCapacityForOpportunisticUsageKey),
        ("volumeCreationDate", .volumeCreationDateKey),
        ("volumeIdentifier", .volumeIdentifierKey),
        ("volumeIsAutomounted", .volumeIsAutomountedKey),
        ("volumeIsBrowsable", .volumeIsBrowsableKey),
        ("volumeIsEjectable", .volumeIsEjectableKey),
        ("volumeIsEncrypted", .volumeIsEncryptedKey),
        ("volumeIsInternal", .volumeIsInternalKey),
        ("volumeIsJournaling", .volumeIsJournalingKey),
        ("volumeIsLocal", .volumeIsLocalKey),
        ("volumeIsReadOnly", .volumeIsReadOnlyKey),
        ("volumeIsRemovable", .volumeIsRemovableKey),
        ("volumeIsRootFileSystem", .volumeIsRootFileSystemKey),
        ("volumeLocalizedFormatDescription", .volumeLocalizedFormatDescriptionKey),
        ("volumeLocalizedName", .volumeLocalizedNameKey),
        ("volumeMaximumFileSize", .volumeMaximumFileSizeKey),
        ("volumeMountFromLocation", .volumeMountFromLocationKey),
        ("volumeName", .volumeNameKey),
        ("volumeResourceCount", .volumeResourceCountKey),
        ("volumeSubtype", .volumeSubtypeKey),
        ("volumeSupportsAccessPermissions", .volumeSupportsAccessPermissionsKey),
        ("volumeSupportsAdvisoryFileLocking", .volumeSupportsAdvisoryFileLockingKey),
        ("volumeSupportsCasePreservedNames", .volumeSupportsCasePreservedNamesKey),
        ("volumeSupportsCaseSensitiveNames", .volumeSupportsCaseSensitiveNamesKey),
        ("volumeSupportsCompression", .volumeSupportsCompressionKey),
        ("volumeSupportsExclusiveRenaming", .volumeSupportsExclusiveRenamingKey),
        ("volumeSupportsExtendedSecurity", .volumeSupportsExtendedSecurityKey),
        ("volumeSupportsFileCloning", .volumeSupportsFileCloningKey),
        ("volumeSupportsHardLinks", .volumeSupportsHardLinksKey),
        ("volumeSupportsImmutableFiles", .volumeSupportsImmutableFilesKey),
        ("volumeSupportsJournaling", .volumeSupportsJournalingKey),
        ("volumeSupportsPersistentIDs", .volumeSupportsPersistentIDsKey),
        ("volumeSupportsRenaming", .volumeSupportsRenamingKey),
        ("volumeSupportsRootDirectoryDates", .volumeSupportsRootDirectoryDatesKey),
        ("volumeSupportsSparseFiles", .volumeSupportsSparseFilesKey),
        ("volumeSupportsSwapRenaming", .volumeSupportsSwapRenamingKey),
        ("volumeSupportsSymbolicLinks", .volumeSupportsSymbolicLinksKey),
        ("volumeSupportsVolumeSizes", .volumeSupportsVolumeSizesKey),
        ("volumeSupportsZeroRuns", .volumeSupportsZeroRunsKey),
        ("volumeTotalCapacity", .volumeTotalCapacityKey),
        ("volumeTypeName", .volumeTypeNameKey),
        ("volumeURLForRemounting", .volumeURLForRemountingKey),
        ("volumeUUIDString", .volumeUUIDStringKey),
    ]
}

extension ResourceKeys {

    static let names: [String] = readable.map(\.name)

    static let byName: [String: URLResourceKey] = Dictionary(
        uniqueKeysWithValues: readable.map { ($0.name, $0.key) })

    static let writableNames: [String] = [
        "name", "isPackage", "isUserImmutable", "isHidden", "hasHiddenExtension", "creationDate",
        "contentAccessDate", "contentModificationDate", "labelNumber", "isExcludedFromBackup",
        "tagNames", "quarantineProperties", "ubiquitousItemIsExcludedFromSync",
    ]

    static let labelNumbers = 0...7

    static func keys(named requested: [String]) throws -> [(name: String, key: URLResourceKey)] {
        try requested.map { name in
            guard let key = byName[name] else {
                let shown = names.prefix(ToolCatalog.keysShown).joined(separator: ", ")
                throw ToolError.badArgument(
                    name: "keys",
                    reason: "'\(ToolStandard.echo(name))' is not a URLResourceValues property this server reads. It reads \(names.count) properties, the names of URLResourceValues except fileSecurity, among them \(shown)")
            }
            return (name, key)
        }
    }

    static func read(_ url: URL, keys: [(name: String, key: URLResourceKey)], render: Render) throws
        -> [String: Value]
    {
        let fetched = try url.resourceValues(forKeys: Set(keys.map(\.key))).allValues
        var row: [String: Value] = [:]
        for (name, key) in keys { row[name] = render.value(fetched[key]) }
        return row
    }

    static func apply(_ fields: [String: Value], to url: inout URL) throws {
        var values = URLResourceValues()
        for (name, field) in fields {
            func flag() throws -> Bool {
                guard let flag = field.boolValue else { throw wrongType(name, "true or false") }
                return flag
            }
            func moment() throws -> Date {
                guard let text = field.stringValue, let date = Render.parseDate(text) else {
                    throw wrongType(name, "an ISO 8601 date such as 2026-08-12T09:00:00+02:00")
                }
                return date
            }
            switch name {
            case "name":
                guard let text = field.stringValue, !text.isEmpty, !text.contains("/"),
                    !text.unicodeScalars.contains("\u{0}"), text != ".", text != ".."
                else { throw wrongType(name, "a file name without a slash") }
                values.name = text
            case "isPackage": values.isPackage = try flag()
            case "isUserImmutable": values.isUserImmutable = try flag()
            case "isHidden": values.isHidden = try flag()
            case "hasHiddenExtension": values.hasHiddenExtension = try flag()
            case "creationDate": values.creationDate = try moment()
            case "contentAccessDate": values.contentAccessDate = try moment()
            case "contentModificationDate": values.contentModificationDate = try moment()
            case "labelNumber":
                guard let number = field.intValue, labelNumbers.contains(number) else {
                    throw wrongType(name, "a whole number from \(labelNumbers.lowerBound) to \(labelNumbers.upperBound)")
                }
                values.labelNumber = number
            case "isExcludedFromBackup": values.isExcludedFromBackup = try flag()
            case "tagNames":
                guard let list = field.arrayValue, list.allSatisfy({ $0.stringValue != nil }) else {
                    throw wrongType(name, "a list of texts")
                }
                values.tagNames = list.compactMap(\.stringValue)
            case "quarantineProperties":
                if field.isNull {
                    values.quarantineProperties = nil
                } else if let table = field.objectValue {
                    values.quarantineProperties = table.mapValues(Self.native)
                } else {
                    throw wrongType(name, "an object, or null to remove the quarantine")
                }
            case "ubiquitousItemIsExcludedFromSync": values.ubiquitousItemIsExcludedFromSync = try flag()
            default:
                throw ToolError.badArgument(
                    name: "values",
                    reason: "'\(ToolStandard.echo(name))' cannot be set. Settable: \(writableNames.joined(separator: ", "))")
            }
        }
        try url.setResourceValues(values)
    }

    private static func wrongType(_ name: String, _ expected: String) -> ToolError {
        .badArgument(name: "values", reason: "\(name) takes \(expected)")
    }

    private static func native(_ value: Value) -> Any {
        switch value {
        case .null: return NSNull()
        case .bool(let flag): return flag
        case .int(let number): return number
        case .double(let number): return number
        case .string(let text): return text
        case .array(let items): return items.map(native)
        case .object(let fields): return fields.mapValues(native)
        }
    }
}
