import Foundation

extension FilesystemTools {

    func unmountVolume(_ arguments: Arguments) async throws -> Reply {
        try requireConfirmation(
            arguments, { "Unmounting '\($0)'" },
            consequence: "Every program using the volume loses it, and an encrypted volume is locked.")
        let mount = try canonicalise(try arguments.path("path"), lastLink: .follow, alias: .refuse)
        try apply(.refuse, to: mount)
        try requireExisting(mount)
        guard let facts = volumes.volume(mountedAt: mount.path) else {
            throw ToolError.unsupported(
                "'\(ToolStandard.echo(mount.path))' is not the mount point of a volume, and unmounting it would unmount the volume that holds it. Give a path \(ToolCatalog.listVolumesName) returned. Nothing was changed.")
        }
        if let refusal = VolumePolicy.refusal(for: facts) { throw ToolError.unsupported(refusal) }
        try requireName(arguments, of: mount)
        let names = try arguments.choices("options", allowed: ToolCatalog.unmountOptions, default: ["withoutUI"])
        var options: FileManager.UnmountOptions = []
        if names.contains("allPartitionsAndEjectDisk") { options.insert(.allPartitionsAndEjectDisk) }
        if names.contains("withoutUI") { options.insert(.withoutUI) }
        do {
            try await volumes.unmount(at: mount.url, options: options)
        } catch {
            let reason = FileErrors.map(error, path: mount.path)
            guard case .macOSRefused = reason else { throw reason }
            throw ToolError.unsupported("macOS did not let this server unmount '\(ToolStandard.echo(mount.path))'. Nothing was changed.")
        }
        guard volumes.volume(mountedAt: mount.path) == nil else {
            throw ToolError.storeFailure("the system accepted the unmount but the volume is still mounted")
        }
        var fields = mount.fields
        fields["unmounted"] = .bool(true)
        return reply("Unmounted the volume '\(mount.name)' that was mounted at \(mount.path).", fields, objects: [mount.object])
    }

    private func ubiquitousTarget(_ arguments: Arguments) throws -> ResolvedPath {
        let item = try resolve(arguments, "path", alias: .actOn)
        try requireExisting(item)
        return item
    }

    func startDownloading(_ arguments: Arguments) throws -> Reply {
        let item = try ubiquitousTarget(arguments)
        try FileErrors.attempt(item.path, writing: true) { try fileManager.startDownloadingUbiquitousItem(at: item.url) }
        var fields = item.fields
        fields["state"] = .object(Ubiquity.state(item.url, render: render))
        return reply(
            "Asked the file provider to download '\(item.name)'; the call returns when the download is requested, not when it ends.",
            fields, objects: [item.object])
    }

    func evict(_ arguments: Arguments) throws -> Reply {
        let item = try ubiquitousTarget(arguments)
        try FileErrors.attempt(item.path, writing: true) { try fileManager.evictUbiquitousItem(at: item.url) }
        var fields = item.fields
        fields["state"] = .object(
            Ubiquity.state(item.url, render: render, only: ["isUbiquitousItem", "ubiquitousItemDownloadingStatus"]))
        return reply(
            "Removed the local copy of '\(item.name)'; it stays in the cloud and can be downloaded again.", fields,
            objects: [item.object])
    }

    func pauseSync(_ arguments: Arguments) async throws -> Reply {
        let item = try ubiquitousTarget(arguments)
        do {
            try await fileManager.pauseSyncForUbiquitousItem(at: item.url)
        } catch {
            throw FileErrors.map(error, path: item.path)
        }
        var fields = item.fields
        fields["paused"] = .bool(true)
        return reply(
            "Paused syncing of '\(item.name)'. The pause outlives this server: \(ToolCatalog.resumeSyncName) ends it.",
            fields, objects: [item.object])
    }

    func resumeSync(_ arguments: Arguments) async throws -> Reply {
        let name = try arguments.choice("behavior", allowed: ToolCatalog.resumeBehaviors, default: "preserveLocalChanges")
        if name == "dropLocalChanges" {
            try requireConfirmation(
                arguments, { "Resuming '\($0)' with dropLocalChanges" },
                consequence: "The item's local edits are discarded for the server's version.")
        }
        let item = try ubiquitousTarget(arguments)
        let behavior: NSFileManagerResumeSyncBehavior =
            switch name {
            case "afterUploadWithFailOnConflict": .afterUploadWithFailOnConflict
            case "dropLocalChanges": .dropLocalChanges
            default: .preserveLocalChanges
            }
        do {
            try await fileManager.resumeSyncForUbiquitousItem(at: item.url, with: behavior)
        } catch {
            throw FileErrors.map(error, path: item.path)
        }
        var fields = item.fields
        fields["behavior"] = .string(name)
        return reply("Resumed syncing of '\(item.name)' with behavior \(name).", fields, objects: [item.object])
    }

    func uploadLocalVersion(_ arguments: Arguments) async throws -> Reply {
        try requireConfirmation(
            arguments, { "Uploading the local version of '\($0)'" },
            consequence: "The file's contents leave this Mac for the file provider's server.")
        let item = try ubiquitousTarget(arguments)
        try requireName(arguments, of: item)
        let name = try arguments.choice("conflictResolutionPolicy", allowed: ToolCatalog.conflictPolicies, default: "default")
        let policy: NSFileManagerUploadLocalVersionConflictPolicy = name == "failOnConflict" ? .conflictPolicyFailOnConflict : .conflictPolicyDefault
        let version: NSFileVersion
        do {
            version = try await fileManager.uploadLocalVersionOfUbiquitousItem(at: item.url, withConflictResolutionPolicy: policy)
        } catch {
            throw FileErrors.map(error, path: item.path)
        }
        var fields = item.fields
        fields["version"] = Versions.row(version, kind: nil, item: item.url, render: render)
        return reply("Uploaded the local version of '\(item.name)'.", fields, objects: [item.object])
    }

    func replaceWithLatestRemoteVersion(_ arguments: Arguments) async throws -> Reply {
        try requireConfirmation(
            arguments, { "Replacing '\($0)' with the latest remote version" },
            consequence: "When the server has a newer version and syncing is not paused, the local item is replaced by it.")
        let item = try ubiquitousTarget(arguments)
        try requireName(arguments, of: item)
        let version: NSFileVersion
        do {
            version = try await fileManager.fetchLatestRemoteVersionOfItem(at: item.url)
        } catch {
            throw FileErrors.map(error, path: item.path)
        }
        var fields = item.fields
        fields["version"] = Versions.row(version, kind: nil, item: item.url, render: render)
        return reply(
            "Fetched the latest remote version of '\(item.name)'. When the server had a newer one and syncing was not paused, the local item now holds it.",
            fields, objects: [item.object])
    }

    func addVersion(_ arguments: Arguments) throws -> Reply {
        let item = try resolve(arguments, "path", alias: .refuse)
        let contents = try resolve(arguments, "contentsOf")
        try requireExisting(item)
        try requireExisting(contents)
        let version = try FileErrors.attempt(item.path, writing: true) {
            try Versions.coordinatedWrite(item.url) { coordinated in
                try NSFileVersion.addOfItem(at: coordinated, withContentsOf: contents.url, options: [])
            }
        }
        var fields = item.fields
        fields["version"] = Versions.row(version, kind: nil, item: item.url, render: render)
        return reply(
            "Stored a copy of '\(contents.name)' as a new version of '\(item.name)'.", fields,
            objects: [item.object, contents.object])
    }

    func replaceVersion(_ arguments: Arguments) throws -> Reply {
        try requireConfirmation(
            arguments, { "Replacing '\($0)' with a version" },
            consequence: "The current contents are lost unless they are a version too.")
        let item = try resolve(arguments, "path", alias: .refuse)
        try requireExisting(item)
        try requireName(arguments, of: item)
        try requireSingleName(item, instead: "Copy the file with \(ToolCatalog.copyItemName) and restore the copy.")
        let version = try Versions.version(at: item.url, handle: try arguments.requiredString("versionIdentifier"))
        try FileErrors.attempt(item.path, writing: true) {
            try Versions.coordinatedWrite(item.url, options: .forReplacing) { coordinated in
                _ = try version.replaceItem(at: coordinated, options: [])
            }
        }
        var fields = item.fields
        fields["replaced"] = .bool(true)
        return reply(
            "Replaced the contents of '\(item.name)' with the chosen version.", fields, objects: [item.object])
    }

    func resolveVersion(_ arguments: Arguments) throws -> Reply {
        let item = try resolve(arguments, "path", alias: .refuse)
        try requireExisting(item)
        let version = try Versions.version(at: item.url, handle: try arguments.requiredString("versionIdentifier"))
        guard version.isConflict else {
            throw ToolError.badArgument(name: "versionIdentifier", reason: "that version is not a conflict")
        }
        version.isResolved = true
        guard version.isResolved else {
            throw ToolError.storeFailure("the version still reads as unresolved")
        }
        var fields = item.fields
        fields["version"] = Versions.row(version, kind: nil, item: item.url, render: render)
        return reply("Marked the conflict version of '\(item.name)' as resolved.", fields, objects: [item.object])
    }

    func removeVersion(_ arguments: Arguments) throws -> Reply {
        let others = try arguments.bool("others")
        try requireConfirmation(
            arguments, { others ? "Removing every other version of '\($0)'" : "Removing a version of '\($0)'" },
            consequence: "The versions are deleted from the version store.")
        let item = try resolve(arguments, "path", alias: .refuse)
        try requireExisting(item)
        try requireName(arguments, of: item)
        let identifier = try arguments.optionalString("versionIdentifier")
        guard others != (identifier != nil) else {
            throw ToolError.badArgument(
                name: "versionIdentifier", reason: "give either a versionIdentifier or others=true")
        }
        let version = try identifier.map { try Versions.version(at: item.url, handle: $0) }
        if let version, let current = NSFileVersion.currentVersionOfItem(at: item.url), version == current {
            throw ToolError.badArgument(name: "versionIdentifier", reason: "that is the current version, which is not removed")
        }
        try FileErrors.attempt(item.path, writing: true) {
            try Versions.coordinatedWrite(item.url) { coordinated in
                if let version {
                    try version.remove()
                } else {
                    try NSFileVersion.removeOtherVersionsOfItem(at: coordinated)
                }
            }
        }
        var fields = item.fields
        fields["removed"] = .string(others ? "everyOtherVersion" : "version")
        return reply(
            others
                ? "Removed every version of '\(item.name)' except the current one."
                : "Removed one version of '\(item.name)'.",
            fields, objects: [item.object])
    }
}
