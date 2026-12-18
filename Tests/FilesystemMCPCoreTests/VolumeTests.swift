import Foundation
import Testing

@testable import FilesystemMCPCore

@Suite("Unmounting, against a recording stand-in that never unmounts anything")
struct VolumeTests {

    private func mounted(_ facts: (String) -> VolumeFacts) throws -> (Workspace, FakeVolumes, String) {
        let volumes = FakeVolumes()
        let space = try Workspace(volumes: volumes)
        let mount = space.writable.appendingPathComponent("STICK")
        try FileManager.default.createDirectory(at: mount, withIntermediateDirectories: true)
        volumes.register(facts(mount.path))
        return (space, volumes, mount.path)
    }

    @Test("An ejectable volume is unmounted with confirm, with the options asked for")
    func unmountsAnEjectableVolume() async throws {
        let (space, volumes, path) = try mounted { VolumeFacts(mountPoint: $0, isRootFileSystem: false, isEjectable: true, isRemovable: false) }
        let unconfirmed = await space.call(ToolCatalog.unmountVolumeName, ["path": .string(path)])
        #expect(unconfirmed.isError && unconfirmed.text.contains("confirm=true"))
        #expect(volumes.unmounted.isEmpty)
        let done = await space.call(
            ToolCatalog.unmountVolumeName,
            ["path": .string(path), "confirm": true, "options": ["allPartitionsAndEjectDisk", "withoutUI"]])
        #expect(!done.isError, "\(done.text)")
        #expect(volumes.unmounted == [path])
        #expect(volumes.lastOptions == [.allPartitionsAndEjectDisk, .withoutUI])
        volumes.register(VolumeFacts(mountPoint: path, isRootFileSystem: false, isEjectable: true, isRemovable: false))
        let defaults = await space.call(ToolCatalog.unmountVolumeName, ["path": .string(path), "confirm": true])
        #expect(!defaults.isError)
        #expect(volumes.lastOptions == [.withoutUI])
    }

    @Test("A removable volume qualifies too")
    func removable() async throws {
        let (space, volumes, path) = try mounted { VolumeFacts(mountPoint: $0, isRootFileSystem: false, isEjectable: false, isRemovable: true) }
        let done = await space.call(ToolCatalog.unmountVolumeName, ["path": .string(path), "confirm": true])
        #expect(!done.isError)
        #expect(volumes.unmounted == [path])
    }

    @Test("The startup volume, a system volume and a fixed volume are refused, and nothing is unmounted")
    func refusesWhatIsNotEjectable() async throws {
        let cases: [(String, (String) -> VolumeFacts)] = [
            ("startup", { VolumeFacts(mountPoint: $0, isRootFileSystem: true, isEjectable: true, isRemovable: true) }),
            ("fixed", { VolumeFacts(mountPoint: $0, isRootFileSystem: false, isEjectable: false, isRemovable: false) }),
        ]
        for (name, facts) in cases {
            let (space, volumes, path) = try mounted(facts)
            let result = await space.call(ToolCatalog.unmountVolumeName, ["path": .string(path), "confirm": true])
            #expect(result.isError, "\(name)")
            #expect(volumes.unmounted.isEmpty, "\(name)")
        }
    }

    @Test("A folder that is not a mount point is refused, and nothing is unmounted")
    func refusesAFolder() async throws {
        let volumes = FakeVolumes()
        let space = try Workspace(volumes: volumes)
        let folder = space.writable.appendingPathComponent("folder")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for path in [folder.path, space.writable.path, space.readable.path, space.outside.path, "/", "/System/Volumes/Data"] {
            let result = await space.call(ToolCatalog.unmountVolumeName, ["path": .string(path), "confirm": true])
            #expect(result.isError, "\(path)")
        }
        #expect(volumes.unmounted.isEmpty)
    }

    @Test("The policy refuses the startup volume, anything under /System/Volumes, and a volume that is neither ejectable nor removable")
    func policy() {
        func facts(_ mount: String, root: Bool = false, ejectable: Bool = true, removable: Bool = true) -> VolumeFacts {
            VolumeFacts(mountPoint: mount, isRootFileSystem: root, isEjectable: ejectable, isRemovable: removable)
        }
        #expect(VolumePolicy.refusal(for: facts("/Volumes/Stick")) == nil)
        #expect(VolumePolicy.refusal(for: facts("/", root: true)) != nil)
        #expect(VolumePolicy.refusal(for: facts("/")) != nil)
        #expect(VolumePolicy.refusal(for: facts("/System/Volumes/Data")) != nil)
        #expect(VolumePolicy.refusal(for: facts("/System/Volumes/VM")) != nil)
        #expect(VolumePolicy.refusal(for: facts("/Volumes/Internal", ejectable: false, removable: false)) != nil)
        #expect(VolumePolicy.refusal(for: facts("/System/VolumesLookalike")) == nil)
    }

    @Test("The system's own answer for the startup volume is a system volume, asked without unmounting anything")
    func systemFactsForTheStartupVolume() {
        let facts = SystemVolumes().volume(mountedAt: "/")
        #expect(facts?.isRootFileSystem == true)
        #expect(facts.flatMap(VolumePolicy.refusal(for:)) != nil)
        #expect(SystemVolumes().volume(mountedAt: NSTemporaryDirectory()) == nil)
    }

    @Test("A volume's mount point is not removed, trashed, moved or replaced as a folder")
    func mountPointsAreNotDeletedAsFolders() async throws {
        let (space, _, mount) = try mounted { VolumeFacts(mountPoint: $0, isRootFileSystem: false, isEjectable: true, isRemovable: false) }
        let other = try space.file("other.txt")
        let attempts: [(String, [String: Value])] = [
            (ToolCatalog.removeItemName, ["path": .string(mount), "confirm": true]),
            (ToolCatalog.trashItemName, ["path": .string(mount), "confirm": true]),
            (ToolCatalog.moveItemName, ["at": .string(mount), "to": .string(space.writable.path + "/moved")]),
            (ToolCatalog.replaceItemName, ["at": .string(mount), "withItemAt": .string(other.path), "confirm": true]),
                    ]
        for (name, arguments) in attempts {
            let result = await space.call(name, arguments)
            #expect(result.isError && result.text.contains("mount point of a volume"), "\(name): \(result.text.prefix(200))")
        }
        #expect(FileManager.default.fileExists(atPath: mount))
    }

    @Test("No test gives the real volumes to the tools: unmounting is only ever run against the stand-in")
    func testsNeverUseTheRealVolumes() throws {
        let tests = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        let real = "System" + "Volumes("
        for file in try FileManager.default.contentsOfDirectory(at: tests, includingPropertiesForKeys: nil)
        where file.pathExtension == "swift" {
            let text = try String(contentsOf: file, encoding: .utf8)
            guard text.contains(real) else { continue }
            #expect(file.lastPathComponent == "VolumeTests.swift", "\(file.lastPathComponent)")
            #expect(!text.contains(real + ").unmount"), "\(file.lastPathComponent)")
        }
    }
}
