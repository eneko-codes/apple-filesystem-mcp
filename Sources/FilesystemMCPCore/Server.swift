import Foundation

public enum FilesystemMCPServer {

    public static let name = "apple-filesystem-mcp"
    public static let version = "2.0.0"

    public static func run(folders: [ReachableFolder] = Folders.reachable()) async {
        Diagnostics.started(version: version)
        await serveStandardStreams(
            handler: handler(tools: FilesystemTools(folders: folders, volumes: SystemVolumes())))
    }

    public static func handler(
        tools: FilesystemTools, log: @escaping @Sendable (String) -> Void = CallLog(server: name).append
    ) -> MCPHandler {
        MCPHandler(
            name: name, version: version,
            catalog: ToolCatalog.all(), tools: tools, log: log)
    }
}
