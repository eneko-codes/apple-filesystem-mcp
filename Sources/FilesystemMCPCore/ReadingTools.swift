import Foundation

extension FilesystemTools {

    private final class WalkErrors {
        var count = 0
    }

    func contentsOfDirectory(_ arguments: Arguments) throws -> Reply {
        let folder = try resolve(arguments, "path")
        try requireExisting(folder)
        guard folder.isDirectory else { throw ToolError.notADirectory(path: folder.path) }
        let keys = try keys(arguments, default: ToolCatalog.defaultContentsKeys)
        let skipsHidden = try arguments.bool("skipsHiddenFiles")
        let page = try arguments.page(
            defaultLimit: ToolCatalog.defaultContentsLimit, limits: ToolCatalog.contentsLimitRange)
        let urls = try FileErrors.attempt(folder.path, writing: false) {
            try fileManager.contentsOfDirectory(
                at: folder.url, includingPropertiesForKeys: keys.map(\.key),
                options: skipsHidden ? [.skipsHiddenFiles] : [])
        }.sorted { $0.path.localizedStandardCompare($1.path) == .orderedAscending }
        var shown = 0
        let text = ToolStandard.page(
            of: urls, limit: page.limit, offset: page.offset, things: "items",
            notices: arguments.notices
        ) { rows in
            shown = rows.count
            return Render.json(.array(rows.map { rowValues($0, keys: keys) }))
        }
        return Reply(text: text, objects: [folder.object], count: shown)
    }

    func enumerate(_ arguments: Arguments) throws -> Reply {
        let folder = try resolve(arguments, "path")
        try requireExisting(folder)
        guard folder.isDirectory else { throw ToolError.notADirectory(path: folder.path) }
        let keys = try keys(arguments, default: ToolCatalog.defaultContentsKeys)
        var options: FileManager.DirectoryEnumerationOptions = []
        if try arguments.bool("skipsSubdirectoryDescendants") { options.insert(.skipsSubdirectoryDescendants) }
        if try arguments.bool("skipsPackageDescendants") { options.insert(.skipsPackageDescendants) }
        if try arguments.bool("skipsHiddenFiles") { options.insert(.skipsHiddenFiles) }
        let maximumLevel = try arguments.int(
            "maximumLevel", default: ToolCatalog.maximumLevelRange.upperBound, in: ToolCatalog.maximumLevelRange)
        let page = try arguments.page(
            defaultLimit: ToolCatalog.defaultEnumerateLimit, limits: ToolCatalog.enumerateLimitRange)

        let errors = WalkErrors()
        guard
            let enumerator = fileManager.enumerator(
                at: folder.url, includingPropertiesForKeys: keys.map(\.key) + [.isDirectoryKey],
                options: options,
                errorHandler: { _, _ in
                    errors.count += 1
                    return true
                })
        else { throw ToolError.notADirectory(path: folder.path) }

        let expired = scanClock.start()
        var rows: [Value] = []
        var visited = 0
        var moreExist = false
        var stoppedForTime = false
        var stoppedAtCeiling = false
        while let url = enumerator.nextObject() as? URL {
            if visited >= page.offset + page.limit {
                moreExist = true
                break
            }
            if visited >= ToolCatalog.enumerateVisitCeiling {
                stoppedAtCeiling = true
                break
            }
            if expired() {
                stoppedForTime = true
                break
            }
            let level = enumerator.level
            if visited >= page.offset {
                rows.append(rowValues(url, keys: keys, extra: ["level": .int(level)]))
            }
            visited += 1
            if level >= maximumLevel,
                (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true
            {
                enumerator.skipDescendants()
            }
        }

        var notices = arguments.notices
        if errors.count > 0 {
            notices.append("\(errors.count) folders could not be opened, so nothing inside them is listed.")
        }
        if stoppedAtCeiling {
            notices.append(
                Notice.scanStopped(
                    after: visited, things: "items", narrowBy: "path, maximumLevel or skipsHiddenFiles"))
        }
        if stoppedForTime {
            notices.append(Notice.partial(after: visited, things: "items", narrowBy: "path or maximumLevel"))
        }
        let finished = !moreExist && !stoppedForTime && !stoppedAtCeiling
        var shownCount = 0
        let text = ToolStandard.fitting(rows.count) { size in
            let shown = Array(rows.prefix(size))
            shownCount = shown.count
            let position = Self.position(
                offset: page.offset, shown: shown.count, total: finished ? visited : nil,
                moreExist: moreExist || shown.count < rows.count, things: "items")
            return ToolStandard.withNotices(
                notices + [position].compactMap { $0 }, Render.json(.array(shown)))
        }
        return Reply(text: text, objects: [folder.object], count: shownCount)
    }

    func getResourceValues(_ arguments: Arguments) throws -> Reply {
        let item = try resolve(arguments, "path", lastLink: .keep)
        try requireExisting(item)
        let keys = try ResourceKeys.keys(named: try arguments.requiredStringArray("keys"))
        let values = try FileErrors.attempt(item.path, writing: false) {
            try ResourceKeys.read(item.url, keys: keys, render: render)
        }
        let fields = item.fields.merging(aliasFields(item.path)) { current, _ in current }
        return reply(fields.merging(["values": .object(values)]) { current, _ in current }, objects: [item.object])
    }

    func getAttributes(_ arguments: Arguments) throws -> Reply {
        let item = try resolve(arguments, "path", lastLink: .keep)
        try requireExisting(item)
        let attributes = try FileErrors.attempt(item.path, writing: false) {
            try fileManager.attributesOfItem(atPath: item.path)
        }
        let system = try FileErrors.attempt(item.path, writing: false) {
            try fileManager.attributesOfFileSystem(forPath: item.path)
        }
        var fields = item.fields.merging(aliasFields(item.path)) { current, _ in current }
        fields["attributesOfItem"] = .object(Attributes.render(attributes, render: render))
        fields["attributesOfFileSystem"] = .object(Attributes.render(system, render: render))
        if attributes[.type] as? FileAttributeType == .typeSymbolicLink {
            fields["destinationOfSymbolicLink"] = Render.text(
                try? fileManager.destinationOfSymbolicLink(atPath: item.path))
        }
        return reply(fields, objects: [item.object])
    }

    func readText(_ arguments: Arguments) throws -> Reply {
        let file = try resolve(arguments, "path")
        try requireExisting(file)
        guard !file.isDirectory else { throw ToolError.notAFile(path: file.path) }
        let encodingName = try arguments.choice(
            "encoding", allowed: ToolCatalog.encodingNames, default: "")
        let characterOffset = try arguments.int(
            "character_offset", default: 0, in: ToolCatalog.characterOffsetRange)
        let maxCharacters = try arguments.int(
            "max_characters", default: ToolCatalog.defaultMaxCharacters,
            in: ToolCatalog.maxCharactersRange)
        let read = try TextFiles.read(
            url: file.url, path: file.path, encoding: ToolCatalog.textEncodings[encodingName],
            characterOffset: characterOffset, maxCharacters: maxCharacters, expired: scanClock.start())
        let text = ToolStandard.fitting(maxCharacters) { size in
            let part = String(read.text.prefix(size))
            var notices = arguments.notices
            if let total = read.totalCharacters {
                notices += [Notice.window(offset: characterOffset, count: part.count, total: total)]
                    .compactMap { $0 }
            } else {
                notices.append(
                    Notice.partial(
                        after: characterOffset + read.text.count, things: "characters counted",
                        narrowBy: "character_offset=\(characterOffset + part.count) to read on"))
            }
            var fields = file.fields
            fields["encoding"] = .string(read.encodingName)
            fields["sizeBytes"] = .int(read.sizeBytes)
            fields["characters"] = read.totalCharacters.map(Value.int) ?? .null
            fields["text"] = .string(part)
            return ToolStandard.withNotices(notices, Render.json(.object(fields)))
        }
        return Reply(text: text, objects: [file.object], count: nil)
    }

    func grep(_ arguments: Arguments) throws -> Reply {
        let folder = try resolve(arguments, "path")
        try requireExisting(folder)
        guard folder.isDirectory else { throw ToolError.notADirectory(path: folder.path) }
        let pattern = try arguments.requiredString("pattern")
        let ignoreCase = try arguments.bool("ignore_case", default: true)
        guard
            let expression = try? NSRegularExpression(
                pattern: pattern, options: ignoreCase ? [.caseInsensitive] : [])
        else { throw ToolError.badRegex(argument: "pattern", pattern: pattern) }
        var nameExpression: NSRegularExpression?
        if let namePattern = try arguments.optionalString("name_pattern") {
            guard
                let compiled = try? NSRegularExpression(pattern: namePattern, options: [.caseInsensitive])
            else { throw ToolError.badRegex(argument: "name_pattern", pattern: namePattern) }
            nameExpression = compiled
        }
        let page = try arguments.page(
            defaultLimit: ToolCatalog.defaultGrepLimit, limits: ToolCatalog.grepLimitRange)

        let found = Grep.run(
            root: folder.url, expression: expression, nameExpression: nameExpression,
            limit: page.limit, offset: page.offset, expired: scanClock.start())

        var notices = arguments.notices
        let passedOver = found.filesTooLarge + found.filesNotText + found.filesNotRead
        if passedOver > 0 {
            var reasons = [
                "\(found.filesTooLarge) larger than \(Render.bytes(ToolCatalog.grepFileBytes))",
                "\(found.filesNotText) binary or not UTF-8 text",
            ]
            if found.filesNotRead > 0 { reasons.append("\(found.filesNotRead) could not be opened") }
            notices.append(
                "\(passedOver) files were not searched: \(reasons.joined(separator: ", ")). Read a large text file with \(ToolCatalog.readTextName).")
        }
        let neverSearched = found.hiddenSkipped + found.packagesSkipped + found.linksSkipped
        if found.aliasesSkipped > 0 {
            notices.append(AliasNotice.notSearched(found.aliasesSkipped))
        }
        if neverSearched > 0 {
            notices.append(
                "\(found.hiddenSkipped) hidden items, \(found.packagesSkipped) packages and \(found.linksSkipped) symbolic links were not searched: this tool never searches them.")
        }
        if found.foldersNotListed > 0 {
            notices.append("\(found.foldersNotListed) folders could not be opened, so nothing inside them was searched.")
        }
        switch found.stop {
        case .fileCeiling:
            notices.append(
                Notice.scanStopped(after: found.filesSearched, things: "files", narrowBy: "path or name_pattern"))
        case .timeLimit:
            notices.append(
                Notice.partial(after: found.filesSearched, things: "files", narrowBy: "path or name_pattern"))
        case .finished, .pageFull:
            break
        }
        var shownCount = 0
        let text = ToolStandard.fitting(found.matches.count) { size in
            let rows = Array(found.matches.prefix(size))
            shownCount = rows.count
            var notices = notices
            if let position = Self.position(
                offset: page.offset, shown: rows.count,
                total: found.stop == .finished ? found.matchesFound : nil,
                moreExist: found.stop == .pageFull || rows.count < found.matches.count,
                things: "matching lines")
            {
                notices.append(position)
            }
            if rows.contains(where: \.isClipped) {
                notices.append(
                    Notice.clipped(field: "Line", width: ToolCatalog.grepLineWidth, tool: ToolCatalog.readTextName))
            }
            return ToolStandard.withNotices(
                notices,
                Render.json(
                    .array(
                        rows.map {
                            [
                                "name": .string(URL(fileURLWithPath: $0.path).lastPathComponent),
                                "path": .string($0.path), "lineNumber": .int($0.lineNumber),
                                "line": .string($0.line),
                            ]
                        })))
        }
        return Reply(text: text, objects: [folder.object], count: shownCount)
    }

    func resolveAlias(_ arguments: Arguments) throws -> Reply {
        let alias = try resolve(arguments, "path", alias: .leave)
        try requireExisting(alias)
        let resolved: URL
        do {
            resolved = try URL(resolvingAliasFileAt: alias.url, options: [.withoutUI, .withoutMounting])
        } catch {
            if FinderAlias.isAlias(alias.path), FileErrors.isMissing(error) {
                throw FinderAlias.Problem.originalNotFound(alias: alias.path)
            }
            throw FileErrors.map(error, path: alias.path, writing: false)
        }
        let target: ResolvedPath
        do {
            target = try resolve(resolved.path, alias: .leave)
        } catch ToolError.outsideFolders {
            throw FinderAlias.Problem.originalNotReadable(alias: alias.path)
        }
        guard !FinderAlias.isAlias(alias.path) || isInReach(target.path) else {
            throw FinderAlias.Problem.originalNotReadable(alias: alias.path)
        }
        var fields = alias.fields
        fields["resolvesTo"] = .string(target.path)
        fields["resolvesToName"] = .string(target.name)
        return reply(
            "The alias '\(alias.name)' resolves to '\(target.name)' at \(target.path).", fields,
            objects: [alias.object, target.object])
    }

    func contentsEqual(_ arguments: Arguments) throws -> Reply {
        let first = try resolve(arguments, "path1", lastLink: .keep)
        let second = try resolve(arguments, "path2", lastLink: .keep)
        try requireExisting(first)
        try requireExisting(second)
        let equal = fileManager.contentsEqual(atPath: first.path, andPath: second.path)
        return reply(
            [
                "path1": .string(first.path), "name1": .string(first.name),
                "path2": .string(second.path), "name2": .string(second.name), "equal": .bool(equal),
            ], objects: [first.object, second.object])
    }

    func getRelationship(_ arguments: Arguments) throws -> Reply {
        let directory = try resolve(arguments, "directory")
        let item = try resolve(arguments, "item")
        try requireExisting(directory)
        try requireExisting(item)
        guard directory.isDirectory else { throw ToolError.notADirectory(path: directory.path) }
        var relationship = FileManager.URLRelationship.other
        try FileErrors.attempt(item.path, writing: false) {
            try fileManager.getRelationship(&relationship, ofDirectoryAt: directory.url, toItemAt: item.url)
        }
        let name: String =
            switch relationship {
            case .contains: "contains"
            case .same: "same"
            default: "other"
            }
        return reply(
            [
                "directory": .string(directory.path), "directoryName": .string(directory.name),
                "item": .string(item.path), "itemName": .string(item.name),
                "relationship": .string(name),
            ], objects: [directory.object, item.object])
    }

    func listVolumes(_ arguments: Arguments) throws -> Reply {
        let keys = try keys(arguments, default: ToolCatalog.defaultVolumeKeys)
        let skipHidden = try arguments.bool("skipHiddenVolumes")
        let page = try arguments.page(
            defaultLimit: ToolCatalog.defaultVolumeLimit, limits: ToolCatalog.volumeLimitRange)
        let all =
            fileManager.mountedVolumeURLs(
                includingResourceValuesForKeys: keys.map(\.key),
                options: skipHidden ? [.skipHiddenVolumes] : []) ?? []
        var shown: [URL] = []
        let text = ToolStandard.page(
            of: all, limit: page.limit, offset: page.offset, things: "volumes", notices: arguments.notices
        ) { rows in
            shown = rows
            return Render.json(.array(rows.map { rowValues($0, keys: keys) }))
        }
        return Reply(
            text: text,
            objects: shown.map { TouchedObject(name: $0.lastPathComponent.isEmpty ? "/" : $0.lastPathComponent, identifier: $0.path) },
            count: nil)
    }

    func listVersions(_ arguments: Arguments) async throws -> Reply {
        let item = try resolve(arguments, "path")
        try requireExisting(item)
        let kinds = try arguments.choices("kinds", allowed: ToolCatalog.versionKinds, default: ToolCatalog.defaultVersionKinds)
        let page = try arguments.page(
            defaultLimit: ToolCatalog.defaultVersionLimit, limits: ToolCatalog.versionLimitRange)
        let versions: [(kind: String, version: NSFileVersion)]
        do {
            versions = try await Versions.all(item.url, kinds: kinds)
        } catch {
            throw FileErrors.map(error, path: item.path)
        }
        let rows = versions.map { Versions.row($0.version, kind: $0.kind, item: item.url, render: render) }
        let text = ToolStandard.page(
            of: rows, limit: page.limit, offset: page.offset, things: "versions",
            notices: arguments.notices
        ) { page in
            Render.json(.object(item.fields.merging(["versions": .array(page)]) { current, _ in current }))
        }
        return Reply(text: text, objects: [item.object], count: nil)
    }
}
