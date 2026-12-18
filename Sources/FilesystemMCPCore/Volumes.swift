import Foundation

public struct VolumeFacts: Sendable, Equatable {
    public let mountPoint: String
    public let isRootFileSystem: Bool
    public let isEjectable: Bool
    public let isRemovable: Bool

    public init(mountPoint: String, isRootFileSystem: Bool, isEjectable: Bool, isRemovable: Bool) {
        self.mountPoint = mountPoint
        self.isRootFileSystem = isRootFileSystem
        self.isEjectable = isEjectable
        self.isRemovable = isRemovable
    }
}

public protocol VolumeControlling: Sendable {
    func volume(mountedAt path: String) -> VolumeFacts?
    func unmount(at url: URL, options: FileManager.UnmountOptions) async throws
}

public struct SystemVolumes: VolumeControlling {

    public init() {}

    public func volume(mountedAt path: String) -> VolumeFacts? {
        let keys: [URLResourceKey] = [
            .volumeIsRootFileSystemKey, .volumeIsEjectableKey, .volumeIsRemovableKey,
        ]
        let mounted =
            FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: keys, options: []) ?? []
        guard let url = mounted.first(where: { $0.resolvingSymlinksInPath().path == path }) else { return nil }
        let values = try? url.resourceValues(forKeys: Set(keys))
        return VolumeFacts(
            mountPoint: path, isRootFileSystem: values?.volumeIsRootFileSystem ?? true,
            isEjectable: values?.volumeIsEjectable ?? false, isRemovable: values?.volumeIsRemovable ?? false)
    }

    public func unmount(at url: URL, options: FileManager.UnmountOptions) async throws {
        try await FileManager.default.unmountVolume(at: url, options: options)
    }
}

enum VolumePolicy {

    static let systemVolumesFolder = "/System/Volumes"

    static func isSystemVolume(_ facts: VolumeFacts) -> Bool {
        facts.isRootFileSystem || facts.mountPoint == "/"
            || facts.mountPoint == systemVolumesFolder || facts.mountPoint.hasPrefix(systemVolumesFolder + "/")
    }

    static func refusal(for facts: VolumeFacts) -> String? {
        if isSystemVolume(facts) {
            return "'\(facts.mountPoint)' belongs to the system: the startup volume and the volumes that make it up are never unmounted. Nothing was changed."
        }
        guard facts.isEjectable || facts.isRemovable else {
            return "'\(facts.mountPoint)' is neither an ejectable nor a removable volume, and this server unmounts only those. Nothing was changed."
        }
        return nil
    }
}
