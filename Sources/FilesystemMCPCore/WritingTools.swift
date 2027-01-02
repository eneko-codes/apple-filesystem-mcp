import Foundation

extension FilesystemTools {

    func setResourceValues(_ arguments: Arguments) throws -> Reply {
        let item = try resolve(arguments, "path", alias: .actOn)
        try requireExisting(item)
        let fields = try arguments.object("values")
        guard !fields.isEmpty else {
            throw ToolError.badArgument(name: "values", reason: "it is empty")
        }
        guard fields["volumeName"] == nil else {
            throw ToolError.badArgument(
                name: "values",
                reason: "volumeName is not set by any tool of this server: it renames the whole volume that holds the item")
        }
        guard fields["name"] == nil else {
            throw ToolError.badArgument(
                name: "values",
                reason: "name is not set here: \(ToolCatalog.renameItemName) renames an item and checks the name it has now")
        }
        try requireSingleName(item, instead: "Copy the file with \(ToolCatalog.copyItemName) and change the copy.")
        if let quarantine = fields["quarantineProperties"], quarantine.isNull {
            try requireConfirmation(
                arguments, { "Removing the quarantine of '\($0)'" },
                consequence: "Gatekeeper no longer checks the item before it first opens.")
        }
        var url = item.url
        try FileErrors.attempt(item.path, writing: true) { try ResourceKeys.apply(fields, to: &url) }
        let names = fields.keys.sorted()
        let keys = try ResourceKeys.keys(named: names.filter { ResourceKeys.byName[$0] != nil })
        let values = try FileErrors.attempt(item.path, writing: false) {
            try ResourceKeys.read(URL(fileURLWithPath: item.path), keys: keys, render: render)
        }
        let notApplied = names.filter { name in
            !(values[name].map { Attributes.agrees(fields[name] ?? .null, $0) } ?? false)
        }
        var shown = item.fields
        shown["values"] = .object(values)
        shown["notApplied"] = .array(notApplied.map(Value.string))
        let summary =
            notApplied.isEmpty
            ? "Set \(names.joined(separator: ", ")) on '\(item.name)' and read them back."
            : "Set \(names.joined(separator: ", ")) on '\(item.name)'; the system did not apply \(notApplied.joined(separator: ", ")), which reads back unchanged."
        return reply(summary, shown, objects: [item.object])
    }

    func setAttributes(_ arguments: Arguments) throws -> Reply {
        let item = try resolve(arguments, "path", alias: .actOn)
        try requireExisting(item)
        let fields = try arguments.object("attributes")
        guard !fields.isEmpty else {
            throw ToolError.badArgument(name: "attributes", reason: "it is empty")
        }
        let native = try Attributes.native(fields)
        try requireSingleName(item, instead: "Copy the file with \(ToolCatalog.copyItemName) and change the copy.")
        try FileErrors.attempt(item.path, writing: true) {
            try fileManager.setAttributes(native, ofItemAtPath: item.path)
        }
        let names = fields.keys.sorted()
        let current = Attributes.render(
            try FileErrors.attempt(item.path, writing: false) { try fileManager.attributesOfItem(atPath: item.path) },
            render: render, only: names)
        let notApplied = names.filter { name in
            !(current[name].map { Attributes.agrees(fields[name] ?? .null, $0) } ?? false)
        }
        var shown = item.fields
        shown["attributes"] = .object(current)
        shown["notApplied"] = .array(notApplied.map(Value.string))
        let summary =
            notApplied.isEmpty
            ? "Set \(names.joined(separator: ", ")) on '\(item.name)' and read them back."
            : "Set \(names.joined(separator: ", ")) on '\(item.name)'; the system did not apply \(notApplied.joined(separator: ", ")), which reads back unchanged."
        return reply(summary, shown, objects: [item.object])
    }

    func write(_ arguments: Arguments) throws -> Reply {
        let file = try resolve(arguments, "path", alias: .refuse)
        let contents = try arguments.requiredRawString("contents")
        let overwrite = try arguments.bool("overwrite")
        let append = try arguments.bool("append")
        let offset = try arguments.optionalInt("offset", in: ToolCatalog.writeOffsetRange)
        let truncate = try arguments.bool("truncate")
        if offset != nil, append || overwrite {
            throw ToolError.badArgument(name: "offset", reason: "it cannot be combined with append or overwrite")
        }
        if overwrite, append {
            throw ToolError.badArgument(name: "overwrite", reason: "it cannot be combined with append: overwrite replaces the file, append adds to it")
        }
        if truncate, offset == nil {
            throw ToolError.badArgument(name: "truncate", reason: "it needs offset")
        }
        if overwrite || (offset != nil && file.exists) {
            guard try arguments.optionalString("expected_name") != nil else {
                throw ToolError.badArgument(
                    name: "expected_name",
                    reason: "it is required with overwrite=true and with offset: the name of the file being changed")
            }
            if file.exists { try requireName(arguments, of: file) }
        }
        let receipt = try TextFiles.write(
            contents, to: file, overwrite: overwrite, append: append, offset: offset, truncate: truncate)
        let summary: String
        if receipt.created {
            summary = "Created '\(file.name)' with \(receipt.bytesWritten) bytes."
        } else if let offset {
            let cut = truncate ? " and cut it at the end of what was written, dropping \(max(receipt.previousSizeBytes - receipt.sizeBytes, 0)) bytes" : ""
            summary = "Wrote \(receipt.bytesWritten) bytes into '\(file.name)' from byte \(offset)\(cut); it now holds \(receipt.sizeBytes) bytes."
        } else if append {
            summary = "Added \(receipt.bytesWritten) bytes to the end of '\(file.name)'; it now holds \(receipt.sizeBytes) bytes."
        } else {
            summary = "Replaced the contents of '\(file.name)'; it now holds \(receipt.sizeBytes) bytes."
        }
        var fields = file.fields
        fields["bytesWritten"] = .int(receipt.bytesWritten)
        fields["created"] = .bool(receipt.created)
        fields["sizeBytes"] = .int(receipt.sizeBytes)
        return reply(summary, fields, objects: [file.object])
    }

    func edit(_ arguments: Arguments) throws -> Reply {
        let file = try resolve(arguments, "path", alias: .refuse)
        try requireExisting(file)
        let find = try arguments.requiredRawString("find")
        guard !find.isEmpty else {
            throw ToolError.badArgument(name: "find", reason: "it is empty, which would match everywhere and nowhere")
        }
        let replace = try arguments.requiredRawString("replace")
        let expected = try arguments.exactInt("expected_count", default: 1, in: ToolCatalog.expectedCountRange)
        let done = try TextFiles.edit(file, find: find, replace: replace, expectedCount: expected)
        var fields = file.fields
        fields["replacements"] = .int(done.replacements)
        fields["bytesWritten"] = .int(done.bytesWritten)
        return reply(
            "Replaced \(done.replacements) occurrence\(done.replacements == 1 ? "" : "s") of the text in '\(file.name)'; the file now holds \(done.bytesWritten) bytes.",
            fields, objects: [file.object])
    }

    func createDirectory(_ arguments: Arguments) throws -> Reply {
        let folder = try resolve(arguments, "path", alias: .refuse)
        let intermediates = try arguments.bool("withIntermediateDirectories", default: true)
        let permissions = try arguments.optionalInt("posixPermissions", in: ToolCatalog.posixPermissionsRange)
        var fields = folder.fields
        if folder.exists {
            guard folder.isDirectory else { throw ToolError.notADirectory(path: folder.path) }
            fields["created"] = .bool(false)
            return reply("The folder '\(folder.name)' already exists; nothing was changed.", fields, objects: [folder.object])
        }
        if !intermediates, !folder.parentExists {
            throw ToolError.notFound(path: (folder.path as NSString).deletingLastPathComponent)
        }
        let attributes: [FileAttributeKey: Any]? = permissions.map { [.posixPermissions: NSNumber(value: $0)] }
        var missingAbove: [String] = []
        var ancestor = (folder.path as NSString).deletingLastPathComponent
        while ancestor != "/", !presentAt(ancestor) {
            missingAbove.insert(ancestor, at: 0)
            ancestor = (ancestor as NSString).deletingLastPathComponent
        }
        try FileErrors.attempt(folder.path, writing: true) {
            try fileManager.createDirectory(
                at: folder.url, withIntermediateDirectories: intermediates, attributes: attributes)
        }
        var isDirectory: ObjCBool = false
        guard fileManager.fileExists(atPath: folder.path, isDirectory: &isDirectory), isDirectory.boolValue else {
            throw ToolError.storeFailure("the folder was created but does not read back")
        }
        fields["created"] = .bool(true)
        fields["alsoCreated"] = .array(missingAbove.map(Value.string))
        let parents = missingAbove.isEmpty ? "" : ", with \(missingAbove.count) missing folder\(missingAbove.count == 1 ? "" : "s") above it"
        return reply("Created the folder '\(folder.name)' at \(folder.path)\(parents).", fields, objects: [folder.object])
    }

    private func transferEnds(_ arguments: Arguments) throws -> (from: ResolvedPath, to: ResolvedPath) {
        let from = try resolve(arguments, "at", lastLink: .keep)
        let to = try resolve(arguments, "to", lastLink: .keep, alias: .leave)
        try requireExisting(from)
        if to.exists { throw ToolError.alreadyExists(path: to.path) }
        guard to.parentExists else {
            throw ToolError.notFound(path: (to.path as NSString).deletingLastPathComponent)
        }
        guard !(to.path == from.path || to.path.hasPrefix(from.path + "/")) else {
            throw ToolError.destinationInsideSource(from: from.path, to: to.path)
        }
        return (from, to)
    }

    private func refuseAliasOfTheReplaced(_ replacement: ResolvedPath, at replaced: ResolvedPath) throws {
        guard FinderAlias.isAlias(replacement.path),
            case .readable(let target) = FinderAlias.original(ofAliasAt: replacement.path, isReadable: { _ in true })
        else { return }
        let real = URL(fileURLWithPath: target).resolvingSymlinksInPath().path + "/"
        guard real.range(of: replaced.path + "/", options: [.caseInsensitive, .anchored]) == nil else {
            throw ToolError.badArgument(
                name: "withItemAt",
                reason: "it is a Finder alias of the item at `at` or of something inside it, whose content would be lost. Nothing was changed")
        }
    }

    private func presentAt(_ path: String) -> Bool {
        (try? fileManager.attributesOfItem(atPath: path)) != nil
    }

    private func transferFields(_ from: ResolvedPath, _ to: ResolvedPath) -> [String: Value] {
        [
            "at": .string(from.path), "atName": .string(from.name),
            "to": .string(to.path), "toName": .string(to.name),
        ]
    }

    func copyItem(_ arguments: Arguments) throws -> Reply {
        let ends = try transferEnds(arguments)
        try FileErrors.attempt(ends.to.path, writing: true) { try fileManager.copyItem(at: ends.from.url, to: ends.to.url) }
        guard presentAt(ends.to.path) else { throw ToolError.storeFailure("the copy was made but does not read back") }
        return reply(
            "Copied '\(ends.from.name)' to '\(ends.to.name)' at \(ends.to.path); the original is unchanged.",
            transferFields(ends.from, ends.to), objects: [ends.from.object, ends.to.object])
    }

    func moveItem(_ arguments: Arguments) throws -> Reply {
        let ends = try transferEnds(arguments)
        try refuseChosenFolder(ends.from)
        try requireName(arguments, of: ends.from)
        guard ends.to.name == ends.from.name else {
            throw ToolError.badArgument(
                name: "to",
                reason: "it ends in '\(ToolStandard.echo(ends.to.name))' but the item is '\(ToolStandard.echo(ends.from.name))', and a move keeps the name. End `to` with the same name, or change the name with \(ToolCatalog.renameItemName). Nothing was changed")
        }
        try FileErrors.attempt(ends.to.path, writing: true) { try fileManager.moveItem(at: ends.from.url, to: ends.to.url) }
        guard presentAt(ends.to.path) else { throw ToolError.storeFailure("the item was moved but is not at its new path") }
        let left = presentAt(ends.from.path)
        return reply(
            "Moved '\(ends.from.name)' from \(ends.from.path) to \(ends.to.path)."
                + (left ? " Something still exists at the old path." : ""),
            transferFields(ends.from, ends.to), objects: [ends.from.object, ends.to.object])
    }

    func renameItem(_ arguments: Arguments) throws -> Reply {
        let from = try resolve(arguments, "at", lastLink: .keep)
        try requireExisting(from)
        try refuseChosenFolder(from)
        try requireName(arguments, of: from)
        let newName = try arguments.requiredRawString("new_name")
        guard !newName.isEmpty, !newName.contains("/"), !newName.unicodeScalars.contains("\u{0}"),
            newName != ".", newName != "..", newName.utf8.count <= ToolCatalog.longestNameBytes
        else {
            throw ToolError.badArgument(
                name: "new_name",
                reason: "it must be a file name of 1 to \(ToolCatalog.longestNameBytes) bytes without a slash. Nothing was changed")
        }
        guard newName != from.name else {
            throw ToolError.badArgument(name: "new_name", reason: "'\(ToolStandard.echo(from.name))' already has that name. Nothing was changed")
        }
        let folder = (from.path as NSString).deletingLastPathComponent
        let to = try resolve((folder as NSString).appendingPathComponent(newName), lastLink: .keep, alias: .leave)
        let onlyCaseDiffers = from.name.lowercased() == newName.lowercased()
        if to.exists, !onlyCaseDiffers { throw ToolError.alreadyExists(path: to.path) }
        try FileErrors.attempt(to.path, writing: true) { try fileManager.moveItem(at: from.url, to: to.url) }
        guard presentAt(to.path) else { throw ToolError.storeFailure("the item was renamed but is not at its new path") }
        let left = !onlyCaseDiffers && presentAt(from.path)
        return reply(
            "Renamed '\(from.name)' to '\(to.name)' in \(folder)." + (left ? " Something still exists at the old path." : ""),
            transferFields(from, to), objects: [from.object, to.object])
    }

    func replaceItem(_ arguments: Arguments) throws -> Reply {
        try requireConfirmation(
            arguments, { "Replacing '\($0)'" }, of: "at",
            consequence: "Its contents are replaced and the item \(ToolCatalog.replaceItemName) was given is consumed.")
        let original = try resolve(arguments, "at", lastLink: .keep)
        let replacement = try resolve(arguments, "withItemAt", lastLink: .keep)
        try requireExisting(original)
        try requireExisting(replacement)
        try refuseChosenFolder(original)
        try refuseChosenFolder(replacement)
        guard original.path != replacement.path else {
            throw ToolError.badArgument(name: "withItemAt", reason: "it is the item being replaced")
        }
        try refuseAliasOfTheReplaced(replacement, at: original)
        try requireName(arguments, of: original)
        let backupName = try arguments.optionalString("backupItemName")
        var backupPath: String?
        if let backupName {
            guard !backupName.contains("/"), backupName != ".", backupName != "..",
                backupName.utf8.count <= ToolCatalog.longestNameBytes
            else {
                throw ToolError.badArgument(name: "backupItemName", reason: "it must be a file name without a slash")
            }
            let candidate = original.url.deletingLastPathComponent().appendingPathComponent(backupName).path
            if presentAt(candidate) {
                throw ToolError.badArgument(
                    name: "backupItemName",
                    reason: "an item with that name already exists in the folder and the system would delete it")
            }
            backupPath = candidate
        }
        let names = try arguments.choices("options", allowed: ToolCatalog.replacementOptions)
        if names.contains("withoutDeletingBackupItem"), backupName == nil {
            throw ToolError.badArgument(
                name: "options",
                reason: "withoutDeletingBackupItem keeps the backup, and there is none: give backupItemName too. Nothing was changed")
        }
        var options: FileManager.ItemReplacementOptions = []
        if names.contains("usingNewMetadataOnly") { options.insert(.usingNewMetadataOnly) }
        if names.contains("withoutDeletingBackupItem") { options.insert(.withoutDeletingBackupItem) }
        let result = try FileErrors.attempt(original.path, writing: true) {
            try fileManager.replaceItemAt(
                original.url, withItemAt: replacement.url, backupItemName: backupName, options: options)
        }
        let keptBackup = options.contains(.withoutDeletingBackupItem) ? backupPath : nil
        let landed = result?.path ?? original.path
        guard presentAt(landed), !presentAt(replacement.path) else {
            throw ToolError.storeFailure("the replacement was made but the paths do not read back as expected")
        }
        var fields = original.fields
        fields["resultingPath"] = .string(landed)
        fields["backupPath"] = Render.text(keptBackup)
        fields["consumedName"] = .string(replacement.name)
        fields["consumedPath"] = .string(replacement.path)
        return reply(
            "Replaced the contents of '\(original.name)' with those of '\(replacement.name)', which no longer exists."
                + (keptBackup.map { " The original is kept at \($0)." } ?? ""),
            fields, objects: [original.object, replacement.object])
    }

    func trashItem(_ arguments: Arguments) throws -> Reply {
        try requireConfirmation(
            arguments, { "Moving '\($0)' to the Trash" },
            consequence: "The item leaves where it is now; Finder's Put Back returns it.")
        let item = try resolve(arguments, "path", lastLink: .keep)
        try requireExisting(item)
        try refuseChosenFolder(item)
        try requireName(arguments, of: item)
        var landed: NSURL?
        try FileErrors.attempt(item.path, writing: true) { try fileManager.trashItem(at: item.url, resultingItemURL: &landed) }
        let trashed = (landed as URL?)?.path
        guard !presentAt(item.path) else {
            throw ToolError.storeFailure("the item was sent to the Trash but is still at its old path")
        }
        var fields = item.fields
        fields["resultingItemURL"] = Render.text(trashed)
        return reply(
            "Moved '\(item.name)' from \(item.path) to the Trash"
                + (trashed.map { ", where it is now \($0)" } ?? "")
                + "; Finder's Put Back returns it.",
            fields, objects: [item.object])
    }

    func removeItem(_ arguments: Arguments) throws -> Reply {
        try requireConfirmation(
            arguments, { "Deleting '\($0)'" },
            consequence: "It is deleted for good, with everything inside it and every old version, and does not go to the Trash.")
        let item = try resolve(arguments, "path", lastLink: .keep)
        try requireExisting(item)
        try refuseChosenFolder(item)
        try requireName(arguments, of: item)
        try FileErrors.attempt(item.path, writing: true) { try fileManager.removeItem(at: item.url) }
        guard !presentAt(item.path) else {
            throw ToolError.storeFailure("the item was deleted but still reads back at its path")
        }
        var fields = item.fields
        fields["removed"] = .bool(true)
        return reply(
            "Deleted '\(item.name)' at \(item.path) for good; it is not in the Trash.", fields, objects: [item.object])
    }

    func createSymbolicLink(_ arguments: Arguments) throws -> Reply {
        let link = try resolve(arguments, "at", lastLink: .keep, alias: .leave)
        let destination = try resolve(arguments, "withDestinationURL")
        try requireFree(link)
        try FileErrors.attempt(link.path, writing: true) {
            try fileManager.createSymbolicLink(at: link.url, withDestinationURL: destination.url)
        }
        let stored = try FileErrors.attempt(link.path, writing: false) {
            try fileManager.destinationOfSymbolicLink(atPath: link.path)
        }
        var fields = link.fields
        fields["destination"] = .string(stored)
        fields["destinationName"] = .string(destination.name)
        return reply(
            "Created the symbolic link '\(link.name)' at \(link.path), which points at '\(destination.name)' at \(stored).",
            fields, objects: [link.object, destination.object])
    }

    func linkItem(_ arguments: Arguments) throws -> Reply {
        let ends = try transferEnds(arguments)
        try FileErrors.attempt(ends.to.path, writing: true) { try fileManager.linkItem(at: ends.from.url, to: ends.to.url) }
        guard presentAt(ends.to.path) else { throw ToolError.storeFailure("the hard link was made but does not read back") }
        return reply(
            "Created the hard link '\(ends.to.name)' at \(ends.to.path): a second name for '\(ends.from.name)'.",
            transferFields(ends.from, ends.to), objects: [ends.from.object, ends.to.object])
    }

    func createAlias(_ arguments: Arguments) throws -> Reply {
        let alias = try resolve(arguments, "at", lastLink: .keep, alias: .leave)
        let target = try resolve(arguments, "to")
        try requireFree(alias)
        try requireExisting(target)
        try FileErrors.attempt(alias.path, writing: true) {
            let data = try target.url.bookmarkData(
                options: .suitableForBookmarkFile, includingResourceValuesForKeys: nil, relativeTo: nil)
            try URL.writeBookmarkData(data, to: alias.url)
        }
        let resolved = try FileErrors.attempt(alias.path, writing: false) {
            try URL(resolvingAliasFileAt: alias.url, options: [.withoutUI, .withoutMounting])
        }
        guard resolved.resolvingSymlinksInPath().path == target.path else {
            throw ToolError.storeFailure("the alias was written but does not resolve to the target")
        }
        var fields = alias.fields
        fields["resolvesTo"] = .string(target.path)
        fields["resolvesToName"] = .string(target.name)
        return reply(
            "Created the alias '\(alias.name)' at \(alias.path), which resolves to '\(target.name)' at \(target.path).",
            fields, objects: [alias.object, target.object])
    }
}
