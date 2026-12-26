import Foundation

public struct FilesystemTools: ToolHandler {

    public struct ScanClock: Sendable {
        private let makeTimer: @Sendable () -> (() -> Bool)

        public init(_ makeTimer: @escaping @Sendable () -> (() -> Bool)) {
            self.makeTimer = makeTimer
        }

        public static func lasting(_ budget: Duration) -> ScanClock {
            ScanClock {
                let end = ContinuousClock.now + budget
                return { ContinuousClock.now >= end }
            }
        }

        func start() -> () -> Bool { makeTimer() }
    }

    struct Reply: Sendable {
        var text: String
        var objects: [TouchedObject]
        var count: Int?
    }

    let folders: [ReachableFolder]
    let render: Render
    let timeout: Duration
    let scanClock: ScanClock
    let volumes: any VolumeControlling

    public static let defaultTimeout = Duration.seconds(180)
    public static let defaultScanBudget = Duration.seconds(100)

    public init(
        folders: [ReachableFolder] = Folders.reachable(),
        timeZone: TimeZone = .current,
        timeout: Duration = FilesystemTools.defaultTimeout,
        scanClock: ScanClock = .lasting(FilesystemTools.defaultScanBudget),
        volumes: any VolumeControlling
    ) {
        self.folders = folders
        self.render = Render(timeZone: timeZone)
        self.timeout = timeout
        self.scanClock = scanClock
        self.volumes = volumes
    }

    public func handle(_ parameters: ToolCall) async -> ToolOutput {
        let started = ContinuousClock.now
        let trail = FinderAlias.Trail()
        let actedOn = AliasesActedOn()
        let outcome = await FinderAlias.$trail.withValue(trail) {
            await ToolStandard.$noticesAddedLater.withValue({ trail.notices + actedOn.notices }) {
                await AliasesActedOn.$current.withValue(actedOn) {
                    await Deadline.run(within: timeout) {
                        do {
                            let reply = try await withTaskExecutorPreference(BlockingExecutor.shared) { try await run(parameters) }
                            return Result<Reply, any Error>.success(reply)
                        } catch {
                            return .failure(error)
                        }
                    }
                }
            }
        }
        let notices = trail.notices + actedOn.notices
        switch outcome {
        case .success(let reply)?:
            return ToolOutput(
                text: AliasNotice.adding(notices, to: reply.text), objects: reply.objects, count: reply.count)
        case .failure(let error)?:
            return failure(error, call: parameters, since: started, notices: notices)
        case nil:
            let readOnly =
                ToolCatalog.all().first { $0.name == parameters.name }?.annotations.readOnlyHint == true
            return failure(
                ToolError.timedOut(readOnly: readOnly, seconds: Int(timeout.components.seconds)),
                call: parameters, since: started, notices: notices)
        }
    }

    private func failure(
        _ error: any Error, call: ToolCall, since started: ContinuousClock.Instant, notices: [String]
    ) -> ToolOutput {
        Diagnostics.toolFailed(call.name, error: error, since: started)
        let known = error as? ToolError ?? FileErrors.map(error, path: "")
        return ToolOutput(
            failure: Diagnostics.kind(of: known),
            text: ToolStandard.withNotices(notices, known.message(folders: folders)),
            objects: Self.namedObjects(call))
    }

    static func namedObjects(_ call: ToolCall) -> [TouchedObject] {
        ToolCatalog.pathArguments.compactMap { argument in
            call.arguments?[argument]?.stringValue.flatMap(PathResolver.object(forRaw:))
        }
    }

    private func run(_ parameters: ToolCall) async throws -> Reply {
        try Self.refuseUnknownArguments(parameters)
        let arguments = Arguments(parameters.arguments)

        switch parameters.name {
        case ToolCatalog.statusName: return status()
        case ToolCatalog.setResourceValuesName: return try setResourceValues(arguments)
        case ToolCatalog.setAttributesName: return try setAttributes(arguments)
        case ToolCatalog.writeName: return try write(arguments)
        case ToolCatalog.editName: return try edit(arguments)
        case ToolCatalog.createDirectoryName: return try createDirectory(arguments)
        case ToolCatalog.copyItemName: return try copyItem(arguments)
        case ToolCatalog.moveItemName: return try moveItem(arguments)
        case ToolCatalog.renameItemName: return try renameItem(arguments)
        case ToolCatalog.replaceItemName: return try replaceItem(arguments)
        case ToolCatalog.trashItemName: return try trashItem(arguments)
        case ToolCatalog.removeItemName: return try removeItem(arguments)
        case ToolCatalog.createSymbolicLinkName: return try createSymbolicLink(arguments)
        case ToolCatalog.linkItemName: return try linkItem(arguments)
        case ToolCatalog.createAliasName: return try createAlias(arguments)
        case ToolCatalog.addVersionName: return try addVersion(arguments)
        case ToolCatalog.replaceVersionName: return try replaceVersion(arguments)
        case ToolCatalog.resolveVersionName: return try resolveVersion(arguments)
        case ToolCatalog.removeVersionName: return try removeVersion(arguments)
        case ToolCatalog.contentsOfDirectoryName: return try contentsOfDirectory(arguments)
        case ToolCatalog.enumerateName: return try enumerate(arguments)
        case ToolCatalog.getResourceValuesName: return try getResourceValues(arguments)
        case ToolCatalog.getAttributesName: return try getAttributes(arguments)
        case ToolCatalog.readTextName: return try readText(arguments)
        case ToolCatalog.grepName: return try grep(arguments)
        case ToolCatalog.resolveAliasName: return try resolveAlias(arguments)
        case ToolCatalog.contentsEqualName: return try contentsEqual(arguments)
        case ToolCatalog.getRelationshipName: return try getRelationship(arguments)
        case ToolCatalog.listVolumesName: return try listVolumes(arguments)
        case ToolCatalog.unmountVolumeName: return try await unmountVolume(arguments)
        case ToolCatalog.startDownloadingName: return try startDownloading(arguments)
        case ToolCatalog.evictName: return try evict(arguments)
        case ToolCatalog.pauseSyncName: return try await pauseSync(arguments)
        case ToolCatalog.resumeSyncName: return try await resumeSync(arguments)
        case ToolCatalog.uploadLocalVersionName: return try await uploadLocalVersion(arguments)
        case ToolCatalog.replaceWithLatestRemoteVersionName: return try await replaceWithLatestRemoteVersion(arguments)
        case ToolCatalog.listVersionsName: return try await listVersions(arguments)
        default: throw ToolError.unknownTool(parameters.name)
        }
    }

    private static func refuseUnknownArguments(_ parameters: ToolCall) throws {
        guard let tool = ToolCatalog.all().first(where: { $0.name == parameters.name }),
            let given = parameters.arguments
        else { return }
        let allowed = Set(tool.inputSchema.objectValue?["properties"]?.objectValue?.keys.map { $0 } ?? [])
        let unknown = given.keys.filter { !allowed.contains($0) }.sorted()
        guard !unknown.isEmpty else { return }
        throw ToolError.unknownArguments(
            tool: tool.name, unknown: unknown, allowed: allowed.sorted())
    }

    var fileManager: FileManager { .default }

    func resolve(
        _ arguments: Arguments, _ argument: String, lastLink: LastLink = .follow, alias: AliasAtEnd? = nil
    ) throws -> ResolvedPath {
        try resolve(try arguments.path(argument), lastLink: lastLink, alias: alias)
    }

    func resolve(_ raw: String, lastLink: LastLink = .follow, alias: AliasAtEnd? = nil) throws -> ResolvedPath {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw ToolError.badArgument(name: "path", reason: "it is empty")
        }
        let atEnd = alias ?? (lastLink == .keep ? .actOn : .follow)
        let resolved = try canonicalise(trimmed, lastLink: lastLink, alias: atEnd)
        try Folders.require(resolved.path, requested: trimmed, in: folders)
        try apply(atEnd, to: resolved)
        return resolved
    }

    func reply(
        _ fields: [String: Value], notices: [String] = [], objects: [TouchedObject], count: Int? = nil
    ) -> Reply {
        Reply(
            text: ToolStandard.withNotices(notices, Render.json(.object(fields))), objects: objects, count: count)
    }

    func reply(
        _ summary: String, _ fields: [String: Value], notices: [String] = [], objects: [TouchedObject],
        count: Int? = nil
    ) -> Reply {
        var shown = fields
        shown["summary"] = .string(summary)
        return reply(shown, notices: notices, objects: objects, count: count)
    }

    func requireConfirmation(
        _ arguments: Arguments, _ action: (String) -> String, of argument: String = "path", consequence: String
    ) throws {
        guard try arguments.bool("confirm") else {
            let named = PathResolver.object(forRaw: (try? arguments.path(argument)) ?? "")?.name ?? "the item"
            throw ToolError.confirmationRequired(action: action(named), consequence: consequence)
        }
    }

    static func sameName(_ given: String, _ present: String) -> Bool {
        given.trimmingCharacters(in: .whitespaces)
            .compare(present.trimmingCharacters(in: .whitespaces), options: .caseInsensitive) == .orderedSame
    }

    func requireName(_ arguments: Arguments, of item: ResolvedPath, argument: String = "expected_name") throws {
        let expected = try arguments.requiredString(argument)
        guard Self.sameName(expected, item.name) else {
            throw ToolError.nameMismatch(expected: expected, present: item.name, path: item.path)
        }
    }

    func refuseFixedFolder(_ item: ResolvedPath) throws {
        guard !Folders.isOneOfThem(item.path, in: folders) else {
            throw ToolError.protectedFolder(path: item.path)
        }
        guard volumes.volume(mountedAt: item.path) == nil else {
            throw ToolError.unsupported(
                "'\(ToolStandard.echo(item.path))' is the mount point of a volume, so it is not removed, moved, replaced or trashed; \(ToolCatalog.unmountVolumeName) unmounts it. Nothing was changed.")
        }
    }

    func requireExisting(_ item: ResolvedPath) throws {
        guard item.exists else { throw ToolError.notFound(path: item.path) }
    }

    func requireFree(_ item: ResolvedPath) throws {
        guard !item.exists else { throw ToolError.alreadyExists(path: item.path) }
        guard item.parentExists else {
            throw ToolError.notFound(path: (item.path as NSString).deletingLastPathComponent)
        }
    }

    func requireSingleName(_ item: ResolvedPath, instead: String) throws {
        try HardLinks.require(item, instead: instead)
    }

    func keys(_ arguments: Arguments, default names: [String]) throws -> [(name: String, key: URLResourceKey)] {
        try ResourceKeys.keys(named: try arguments.optionalStringArray("keys") ?? names)
    }

    static func position(
        offset: Int, shown: Int, total: Int?, moreExist: Bool, things: String
    ) -> String? {
        if let total {
            return Notice.page(offset: offset, count: shown, total: total, things: things)
        }
        guard shown > 0, moreExist else { return nil }
        return Notice.page(offset: offset, count: shown, total: nil, things: things)
    }

    func rowValues(_ url: URL, keys: [(name: String, key: URLResourceKey)], extra: [String: Value] = [:]) -> Value {
        var row = extra
        row["name"] = .string(url.lastPathComponent)
        row["path"] = .string(url.path)
        row.merge(aliasFields(url.path)) { current, _ in current }
        do {
            row.merge(try ResourceKeys.read(url, keys: keys, render: render)) { current, _ in current }
        } catch {
            let failure = FileErrors.map(error, path: url.path)
            row["error"] = .string(ToolStandard.echo(Diagnostics.kind(of: failure)))
            for key in keys where row[key.name] == nil { row[key.name] = .null }
        }
        return .object(row)
    }

    private func status() -> Reply {
        let binaryPath = CommandLine.arguments.first.map { URL(fileURLWithPath: $0).standardizedFileURL.path } ?? "(unknown)"
        let text = Render.json([
            "binaryPath": .string(binaryPath),
            "folders": .array(
                folders.map { folder in
                    [
                        "name": .string(folder.name), "path": .string(folder.path),
                        "access": "read and write",
                        "privacyPermission": .string(
                            folder.isProtectedByPrivacy
                                ? "macOS asks once, on first use, under Privacy & Security → Files & Folders" : "none"),
                    ]
                }),
        ])
        return Reply(text: text, objects: [], count: nil)
    }
}
