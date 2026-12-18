import Foundation

public enum FilesystemMCPServer {

    public static let name = "apple-filesystem-mcp"
    public static let version = "1.0.0"

    public static let instructions = """
        Reads, writes and organises files through Foundation: FileManager, URL resource values, links and aliases, volumes, NSFileVersion and the iCloud file methods. Tools and arguments carry Foundation's own names. Results are JSON, and each names an item by its file name (name) beside its path.

        The macOS App Sandbox fixes what this server can reach: read and write in ~/Desktop, ~/Documents, ~/Code and ~/Downloads, nothing else. Those four folders are never removed, moved, renamed or trashed. A path outside them, or a link that leads outside, is refused with an error that says so. macOS asks once, on first use, for Desktop, Documents and Downloads; a refusal says which switch to turn on under System Settings → Privacy & Security → Files & Folders.

        Long results come in parts: rows with limit and offset, text with character_offset and max_characters. A result that does not hold everything says so in its first lines and gives the exact arguments for the rest.

        An existing file is replaced only on purpose: \(ToolCatalog.writeName) needs overwrite=true, copying and moving never replace. Removing, trashing, moving, replacing, unmounting and removing versions take the item's expected_name, and nothing is changed when it differs from the present name. Removing, trashing, replacing, unmounting and removing or restoring versions also need confirm=true. A file that has other names (hard links) is not changed in place.

        \(ToolCatalog.grepName) and \(ToolCatalog.editName) are this server's own logic; Foundation has neither. Indexed search, PDF text and OCR belong to other servers.
        """

    public static func run(folders: [ReachableFolder] = Folders.reachable()) async {
        Diagnostics.started(version: version)
        await serveStandardStreams(
            handler: handler(tools: FilesystemTools(folders: folders, volumes: SystemVolumes())))
    }

    public static func handler(
        tools: FilesystemTools, log: @escaping @Sendable (String) -> Void = CallLog(server: name).append
    ) -> MCPHandler {
        MCPHandler(
            name: name, version: version, instructions: instructions,
            catalog: ToolCatalog.all(), tools: tools, log: log)
    }
}
