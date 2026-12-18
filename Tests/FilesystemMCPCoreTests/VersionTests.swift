import Foundation
import Testing

@testable import FilesystemMCPCore

@Suite("Release metadata")
struct VersionTests {
    private static let repositoryRoot = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()

    private func manifest() throws -> [String: Any] {
        let data = try Data(contentsOf: Self.repositoryRoot.appending(path: "extension/manifest.json"))
        return try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    }
    @Test("The manifest, the server constant and Info.plist carry the same version")
    func versionsAgree() throws {
        let manifestVersion = try #require(try manifest()["version"] as? String)
        let plistData = try Data(contentsOf: Self.repositoryRoot.appending(path: "Resources/Info.plist"))
        let plist = try #require(
            try PropertyListSerialization.propertyList(from: plistData, format: nil) as? [String: Any])
        #expect(manifestVersion == FilesystemMCPServer.version)
        #expect(plist["CFBundleShortVersionString"] as? String == FilesystemMCPServer.version)
    }
    @Test("The manifest lists exactly the tools the server offers")
    func manifestListsEveryTool() throws {
        let listed = try #require(try manifest()["tools"] as? [[String: Any]])
        let manifestNames = listed.compactMap { $0["name"] as? String }
        #expect(manifestNames == ToolCatalog.all().map(\.name))
        for tool in listed {
            #expect((tool["description"] as? String)?.isEmpty == false)
        }
    }
    @Test("The manifest states the time limits the server enforces")
    func manifestStatesTheTimeLimits() throws {
        let description = try #require(try manifest()["long_description"] as? String)
        #expect(description.contains("more than \(FilesystemTools.defaultScanBudget.components.seconds) seconds"))
        #expect(description.contains("after \(FilesystemTools.defaultTimeout.components.seconds) seconds"))
    }
    @Test("The README states the bounds the server enforces")
    func readmeStatesTheBounds() throws {
        let readme = try String(
            contentsOf: Self.repositoryRoot.appending(path: "README.md"), encoding: .utf8
        ).replacingOccurrences(of: "\n", with: " ").replacingOccurrences(of: "  ", with: " ")
        func thousands(_ number: Int) -> String {
            number.formatted(.number.grouping(.automatic).locale(Locale(identifier: "en_US")))
        }
        #expect(readme.contains("more than \(FilesystemTools.defaultScanBudget.components.seconds) seconds"))
        #expect(readme.contains("after \(FilesystemTools.defaultTimeout.components.seconds) seconds"))
        #expect(readme.contains("at \(thousands(ToolCatalog.grepFileCeiling)) files searched"))
        #expect(readme.contains("larger than \(Render.bytes(ToolCatalog.grepFileBytes))"))
        #expect(readme.contains("after \(thousands(ToolCatalog.enumerateVisitCeiling)) items"))
        #expect(readme.contains("up to \(Render.bytes(ToolCatalog.wholeFileBytes))"))
    }
    @Test("The package declares no third-party dependency")
    func noDependencies() throws {
        let package = try String(
            contentsOf: Self.repositoryRoot.appending(path: "Package.swift"), encoding: .utf8)
        #expect(!package.contains(".package("), "Package.swift declares a dependency")
        #expect(!package.contains(".product("))
    }
}
