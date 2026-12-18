// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "apple-filesystem-mcp",
    platforms: [.macOS("27.0")],
    targets: [
        .target(name: "FilesystemMCPCore"),
        .executableTarget(
            name: "apple-filesystem-mcp",
            dependencies: ["FilesystemMCPCore"],
            linkerSettings: [
                .unsafeFlags([
                    "-Xlinker", "-sectcreate",
                    "-Xlinker", "__TEXT",
                    "-Xlinker", "__info_plist",
                    "-Xlinker", "Resources/Info.plist",
                ])
            ]
        ),
        .testTarget(name: "FilesystemMCPCoreTests", dependencies: ["FilesystemMCPCore"]),
    ]
)
