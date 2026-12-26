# apple-filesystem-mcp

A local MCP server, written in Swift, that exposes what Foundation offers for files to Claude: `FileManager`, URL resource values, links and aliases, volumes, `NSFileVersion` and the iCloud file methods. It ships as a Claude extension.

No Finder, no Apple events, no network. It runs inside the macOS App Sandbox, and the sandbox fixes what it reaches: read and write in `~/Desktop`, `~/Documents`, `~/Code` and `~/Downloads`, and nothing else. There is no setting for folders.

Not affiliated with or endorsed by Apple Inc.

## Tools

Tools and arguments carry Foundation's own names: URLResourceValues properties, FileAttributeKey names and FileManager parameter labels. Results are JSON, and every item in them is named by its file name (`name`) beside its path.

| Tool | What it does |
|---|---|
| `filesystem_status` | Reads the folders this server can reach and the path of its program file. It opens none of the folders and reads no file, so it shows no macOS permission dialog. |
| `filesystem_list_directory` | Lists the items directly inside one folder with FileManager.contentsOfDirectory(at:includingPropertiesForKeys:options:), and reads the chosen resource values of each. |
| `filesystem_list_directory_tree` | Walks one folder and everything below it with FileManager.enumerator(at:includingPropertiesForKeys:options:errorHandler:), reading the chosen resource values of each item. Links are reported, never followed. The walk stops after 100000 items or 100 seconds. |
| `filesystem_get_resource_values` | Reads URL.resourceValues(forKeys:) of one item, which covers type, size, dates, tags, permissions, volume, iCloud and sharing properties. A symbolic link or Finder alias at the end of the path is the item itself, not what it points at; an alias also carries `aliasOf` or `aliasProblem`. |
| `filesystem_set_resource_values` | Sets writable resource values of one item with URL.setResourceValues(_:), then reads them back, because the system ignores a value it cannot apply without an error. Tags, flags and dates it replaces are not kept. The name is not set here and volumeName is never set. |
| `filesystem_get_attributes` | Reads FileManager.attributesOfItem(atPath:) of one item (a link is described itself, with destinationOfSymbolicLink(atPath:) when it is one) and attributesOfFileSystem(forPath:) of the volume that holds it. |
| `filesystem_set_attributes` | Sets attributes of one item with FileManager.setAttributes(_:ofItemAtPath:), following a link at the end of the path, then reads them back because the system ignores a rejected attribute without an error. Changing an owner normally needs superuser rights, and a change that fails may leave others applied. Permissions, dates and flags it replaces are not kept. |
| `filesystem_read_text` | Reads a window of one text file, counted in characters. UTF-8 text of any size is read with FileHandle a chunk at a time, keeping only the window; a character's position is known only by decoding everything before it, so each call reads from the first byte and stops at 100 seconds. Any other encoding is decoded whole with String(contentsOf:usedEncoding:), or with the encoding named, and only up to 16 MB. |
| `filesystem_grep` | Searches the lines of the UTF-8 text files in one folder for a regular expression (ICU, the dialect of NSRegularExpression), reading the files itself because Foundation has no content search. It skips hidden items, the insides of packages, every symbolic link and Finder alias, files that are not UTF-8 text and files over 4.0 MB, and stops after 5000 files or 100 seconds. |
| `filesystem_write` | Writes UTF-8 text to one file. By default it creates the file with Data.write(to:options:) and the withoutOverwriting option, so an existing file is never replaced. overwrite=true writes the new contents to a copy of the file made in a hidden folder beside it with FileManager.copyItem, which carries its Finder tags, extended attributes, flags, permissions and creation date, then swaps the copy in with FileManager.replaceItemAt: a failure leaves the original whole, and the old contents are discarded on success (this server keeps no copy). A hard link to the file keeps the old contents. append=true adds to the end with FileHandle (creating the file when absent). offset writes in place at that byte position of an existing file with FileHandle, and truncate then cuts the file at the end of what was written. |
| `filesystem_edit` | Replaces an exact string in one UTF-8 text file of at most 16 MB with another, literally, whitespace and line endings included, and writes the new contents the way filesystem_write overwrite=true does, through a copy swapped in with FileManager.replaceItemAt that keeps the file's Finder tags, extended attributes, flags, permissions and creation date, and leaves the original whole on a failure. The old text is not kept. Foundation has no text edit. |
| `filesystem_create_directory` | Creates one folder with FileManager.createDirectory(at:withIntermediateDirectories:attributes:), and with withIntermediateDirectories=true, the default, every missing folder above it too. A folder that already exists is left as it is. |
| `filesystem_copy_item` | Copies a file or folder with FileManager.copyItem(at:to:), changing nothing at the source. A link is copied as a link. It stops after 180 seconds with an error while the copy carries on. |
| `filesystem_move_item` | Moves a file or folder with FileManager.moveItem(at:to:), keeping its name: a destination that ends in another name is refused. A link is moved as a link. Across volumes it copies and then removes the source, and it stops after 180 seconds with an error while the move carries on. |
| `filesystem_rename_item` | Renames a file or folder inside the folder that holds it, with FileManager.moveItem(at:to:) to a new name in the same folder, and checks the name it has now with `expected_name`. A name that is taken is refused. |
| `filesystem_replace_item` | Replaces the contents of one item with another item using FileManager.replaceItemAt(_:withItemAt:backupItemName:options:), which loses no data on failure. The new item is consumed: it no longer exists afterwards. The original's old contents are lost unless a backup is named and kept, and cannot be recovered otherwise. Both must be on one volume. The backup, if named, goes in the original's folder. |
| `filesystem_trash_item` | Moves a file or folder to the Trash with FileManager.trashItem(at:resultingItemURL:), where it stays until the Trash is emptied and Finder's Put Back returns it. A link is trashed itself. |
| `filesystem_remove_item` | Deletes a file or folder for good with FileManager.removeItem(at:): a folder goes with everything inside it, nothing goes to the Trash, and every old version of the item is removed too. It cannot be undone. A link is removed itself, never what it points at. |
| `filesystem_create_symbolic_link` | Creates a symbolic link with FileManager.createSymbolicLink(at:withDestinationURL:). The link stores the destination's canonical absolute path. |
| `filesystem_create_hard_link` | Creates a hard link with FileManager.linkItem(at:to:): a second name for the same file contents, so metadata changes show through either name. filesystem_write refuses append and offset on a file that has other names, and overwrite and edit replace one name only. A folder gets new folders holding hard links of its items. |
| `filesystem_create_alias` | Creates an alias file: URL.bookmarkData(options: .suitableForBookmarkFile) of the target, written with URL.writeBookmarkData(_:to:). The alias is read back to check that it resolves to the target. |
| `filesystem_resolve_alias` | Resolves an alias file with URL(resolvingAliasFileAt:options:) without UI and without mounting a volume. |
| `filesystem_compare_files` | Compares two files or two folders with FileManager.contentsEqual(atPath:andPath:): for files their size and then their bytes, for folders their lists of items and the contents of each. A link is compared as a link, never followed. |
| `filesystem_get_relationship` | Asks FileManager.getRelationship(_:ofDirectoryAt:toItemAt:) how an item relates to a folder. |
| `filesystem_list_volumes` | Lists FileManager.mountedVolumeURLs(includingResourceValuesForKeys:options:): every volume macOS reports as mounted, whether or not it holds a folder this server reaches. Reading a volume's files is a separate matter: only ~/Desktop, ~/Documents, ~/Code or ~/Downloads are reachable. |
| `filesystem_unmount_volume` | Unmounts the volume mounted at a path with FileManager.unmountVolume(at:options:). An encrypted volume is locked again. Without withoutUI the system may show a dialog that delays the answer. Only an ejectable or removable volume is unmounted. |
| `filesystem_start_downloading` | Starts downloading an iCloud Drive item that is stored only in the cloud, with FileManager.startDownloadingUbiquitousItem(at:). The call returns when the download is requested, not when it ends. |
| `filesystem_evict` | Removes the local copy of an iCloud Drive item and keeps it in the cloud, with FileManager.evictUbiquitousItem(at:). The item stays listed and can be downloaded again. |
| `filesystem_pause_sync` | Pauses syncing of one item with FileManager.pauseSyncForUbiquitousItem(at:): the file provider neither uploads local changes nor downloads remote ones. The pause outlives this server. |
| `filesystem_resume_sync` | Resumes syncing of a paused item with FileManager.resumeSyncForUbiquitousItem(at:with:). dropLocalChanges discards the local edits. |
| `filesystem_upload_local_version` | Uploads the local version of a paused item with FileManager.uploadLocalVersionOfUbiquitousItem(at:withConflictResolutionPolicy:). The file's contents leave this Mac for the file provider's server. |
| `filesystem_replace_with_latest_remote_version` | Fetches the newest server version of an item with FileManager.fetchLatestRemoteVersionOfItem(at:) and, when the server has a newer one and syncing is not paused, REPLACES the local item with it. Local edits not yet uploaded are then lost. When syncing is paused the version stays in a side location; with no newer version, the current one is returned. |
| `filesystem_list_versions` | Lists the NSFileVersion records of one item: the current version, the other versions, the unresolved conflicts and the versions held only in the cloud. |
| `filesystem_add_version` | Stores a copy of a file as a new version of an item with NSFileVersion.addOfItem(at:withContentsOf:options:), inside a coordinated write. |
| `filesystem_replace_version` | Replaces the item's contents with a version's, with NSFileVersion.replaceItem(at:options:), inside a coordinated write. The current contents are lost unless they are themselves a version. |
| `filesystem_resolve_version` | Sets isResolved to true on a conflict version, which removes it from the unresolved conflicts. The version and its contents stay until removed. |
| `filesystem_remove_version` | Deletes one version with NSFileVersion.remove(), or with others=true every version except the current one with NSFileVersion.removeOtherVersionsOfItem(at:), inside a coordinated write. It cannot be undone. |

Two tools are this server's own logic, because Foundation has no equivalent: `filesystem_grep` and `filesystem_edit`, and so is the handling of Finder aliases below. Every other tool is Foundation calls with argument validation and a read-back of what a write did; `filesystem_read_text` (`FileHandle` chunks) and the overwrite of `filesystem_write` and `filesystem_edit` (`copyItem`, then `replaceItemAt`) string several Foundation calls together so that text of any size is read by windows and a file is never lost half way.

## Finder aliases

A Finder alias in the middle of a path is always followed, and the folder check applies to the real location. An alias at the end of a path is treated by what the tool does with it, and the result's first lines say what happened:

- **Reading it or using it as a source** (read, grep and listing a folder, versions, relationship, `contentsOf`, the target of a new alias or link) follows it to the original.
- **Acting on the item** (resource values and attributes, copy, move, rename, replace, trash, remove, hard link, compare, the iCloud tools) acts on the alias itself, never on its original. `filesystem_get_resource_values` and `filesystem_get_attributes` add `aliasOf` or `aliasProblem`. `filesystem_replace_item` refuses a `withItemAt` that is an alias of `at` or of something inside it, because that content would be lost.
- **Writing into it** (write, edit, creating a folder at its path, unmounting, adding, restoring, resolving and removing versions) changes nothing and names the original to call with.

An original that is gone, or that is not in a folder this server reaches, is never followed and never named. Listings give every alias `aliasOf` or `aliasProblem`, and `filesystem_grep` does not follow the aliases it finds in a folder: it says how many it did not search. Symbolic links are handled as before.

## What it reaches

- The four folders are fixed in `Resources/entitlements.plist` and enforced by macOS: `com.apple.security.files.downloads.read-write` for Downloads and home-relative read-write exceptions for `/Desktop/`, `/Documents/` and `/Code/`. No entitlement opens `/`.
- macOS asks once, on first use, for Desktop, Documents and Downloads. Code is not protected by a privacy permission. A refusal names the folder and the switch under System Settings, Privacy & Security, Files & Folders.
- An error tells EPERM, the sandbox or a privacy permission, from EACCES, the file's own permissions, and names the four folders when a path is outside them.
- One thin check in the server resolves a path through `~`, `..` and links and refuses one that lands outside the four folders, with an error that names them and never says where a link leads. The sandbox is what enforces the folders; the check only gives the clear error.
- The four folders themselves are never removed, moved, renamed, replaced or trashed, and neither is a volume's mount point.
- An existing file is replaced only on purpose: `filesystem_write` needs `overwrite=true`, and copying and moving never replace one. Removing, trashing, moving, renaming, replacing, unmounting and removing versions take `expected_name`, the file's present name, and change nothing when it differs. Removing, trashing, replacing, unmounting and removing or restoring versions also need `confirm=true`.
- A regular file that has other names (hard links) is not changed in place by `filesystem_write` append or offset, `filesystem_set_attributes`, `filesystem_set_resource_values` or `filesystem_replace_version`, because its other names may lie outside the four folders.
- `filesystem_list_volumes` and `filesystem_unmount_volume` work on any mounted volume, because the sandbox lets the system unmount one that is ejectable or removable; the files of such a volume are not reachable. Volumes cannot be renamed from inside the sandbox, so there is no tool for it.

## Log

Every call is written to `~/Library/Logs/codes.eneko.mcp/apple-filesystem-mcp-<date>.jsonl`, one JSON object a line, readable by your account only and kept for 90 days. A line holds the time, the tool, its effect, the kind and the file name and path of each item it touched, the count, the outcome, the kind of error and the duration. A call that deletes, sends or runs is written once before it acts and once after. It never holds a file's contents, a search text, a result or the value of an argument.

## Install

### Requirements

- macOS 27 or later
- Swift 6.0 or later (Xcode 27 ships it)
- A code signing identity. Ad-hoc works, but every rebuild then asks for permission again, see Signing.

### Build and install

Releases on GitHub carry the source only, with no package, so you build the package yourself. With Xcode or its command line tools installed, run `./scripts/pack.sh` from the repository folder. It builds the release binary for Apple silicon, signs it, checks that it runs inside the sandbox and that its tools are declared as the standard asks, takes the icon of Finder from this Mac (or a drawing of its own where Finder is missing) and writes `dist/apple-filesystem-mcp.mcpb`. Then open `dist/apple-filesystem-mcp.mcpb` with Claude Desktop: double-click it, or choose Settings, Extensions, Advanced settings, Install Extension.

### Signing

The Swift build leaves a signature made by the linker. macOS treats a binary signed that way as signed by nobody and never shows it a permission dialog, so the packaging script always signs the binary again.

Unless told otherwise, it signs ad hoc: a signature with no certificate behind it. That is enough for macOS to run the server and to ask for the permissions it needs. But an ad-hoc signature carries no designated requirement, so macOS ties each permission to the hash of that one binary and asks again after every rebuild.

To keep permissions across rebuilds, sign with a certificate of your own: set `MCPB_SIGN_IDENTITY` to its name or its hash before running the script. Moving from ad hoc to a certificate, or from one certificate to another, costs one fresh round of permission dialogs.

## Known limits

- **Run against the real thing.** The tests run against folders they create and remove, and against a stand-in that records volume calls. The sandbox was proved with an ad hoc signed copy of this server whose four folders were stand-ins under `~/Library/Caches`, with invented files and invented disk images: reading, writing, copying, moving, replacing, removing, links, aliases, hard links, tags, permissions, versions, unmounting and the refusal of everything outside the folders ran. Not exercised: the real Desktop, Documents and Downloads (they ask for a permission), `files.downloads.read-write` itself, moving an item to the Trash through the server (Foundation's call itself ran inside the sandbox in a probe), and any iCloud Drive item.
- **The iCloud tools** were run only on an ordinary file, where Foundation refuses them with the same errors inside and outside the sandbox. Whether they work on an item of iCloud Drive that lies in Desktop or Documents is not known.
- **Version tools** add, list, restore, resolve and remove `NSFileVersion` records. An ordinary file usually has only its current version.
- **Links planted beforehand.** A symbolic link inside the four folders that leads outside is refused whenever a tool would follow it, and one that is acted on itself (removed, moved, described) leaves what it points at alone. A hard link planted inside the folders to a file outside is readable, because it is the same file; it is not changed in place.
- **No extended attributes, ACLs, Finder comments or iCloud publishing links.** Extended attributes belong to Darwin, not Foundation; ACLs need Core Foundation's `CFFileSecurity`; Foundation has no Finder comment setter; publishing needs the app's own ubiquity container. Finder tags are the `tagNames` resource value.
- **`filesystem_grep` stops early by design**, at 5,000 files searched or 100 seconds, and passes over files larger than 4.0 MB, files that are not UTF-8 text, hidden items, the insides of packages, every symbolic link and every Finder alias. Its first lines say when it stopped and how many files it passed over. A search that stopped is not an empty one.
- **`filesystem_list_directory_tree` stops after 100,000 items or 100 seconds** and says so. Each page is a new walk from the start, in the order the enumerator gives, so a folder that changes between two calls can move a row from one page to the next.
- **`filesystem_read_text` reads UTF-8 text of any size**, but a character's position is known only by decoding what comes before it, so each call reads from the first byte and a file too large to reach its end in 100 seconds returns the window it has and no total. Any other encoding is decoded whole by Foundation and is read up to 16 MB. `filesystem_edit` changes UTF-8 files of at most 16 MB.
- **Overwrite and edit swap in a copy**, made with `FileManager.copyItem` in a hidden folder beside the file and swapped in with `FileManager.replaceItemAt`, so a failure leaves the original whole (a crash can leave the hidden folder behind, the original intact; the folder must allow creating items) and Finder tags, extended attributes, flags, permissions and the creation date stay. The modification date and the file's inode change, and on a volume that cannot clone files the old contents are copied once. Append and offset write in place.
- **Time.** A scan that takes more than 100 seconds returns what it has and says it is partial, and a call still running after 180 seconds is answered with an error.
- **`filesystem_remove_item` is permanent**, with every old version of the item.
- **A long copy outlives its answer.** `filesystem_copy_item`, and `filesystem_move_item` across volumes, are answered with an error after 180 seconds while the operation carries on.

## Development

```bash
swift build
swift test
```

The tests read the repository's own files (the manifest, the README, `Info.plist`, `Package.swift` and the entitlements) and make their own temporary folders, which stand in for the four folders, and remove them; they never touch a real volume. See `CLAUDE.md` for the rule that applies to anything outside the repository.

## Licence

MIT.
