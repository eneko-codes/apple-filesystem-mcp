# CLAUDE.md

## Data rule

Do not modify, move or delete an existing file outside this repository. Tests and end-to-end runs create their own folders, work only inside them and remove them; they never unmount a real volume, and never evict, download, pause or resume an item of the owner's iCloud Drive. The one test that trashes an item sends a file it created to the Trash and removes it from there.

Tests run against fakes: temporary folders that stand in for the four folders, and `FakeVolumes`, the only `VolumeControlling` a test passes (`FilesystemTools.init` takes it with no default; `VolumeTests` fails if another test file uses `SystemVolumes`). Data is invented for the test, never the owner's.

Debugging against live data is the owner's call, never yours. Ask in chat as an explicit choice, saying exactly what you will run, which live data it touches and what it creates, changes or deletes. A yes covers that run only. Take the gentlest route: read without writing, then your own file, then a throwaway one, then a copy.

## What this is

A local MCP server (Swift 6, stdio) that exposes what Foundation offers for files: `FileManager`, URL resource values, file attributes, links and aliases, volumes, `NSFileVersion` and the iCloud file methods. Tools, arguments and results carry Foundation's own names. No Finder, no Apple events, no network, no third-party dependency: adding a package needs the owner's say-so.

Own logic is two tools, by the owner's approval: `filesystem_grep` and `filesystem_edit`, because Foundation has neither a content search nor a text edit. `filesystem_read_text` (`FileHandle` chunks) and the overwrite of `filesystem_write` and `filesystem_edit` (`copyItem`, then `replaceItemAt`) string several Foundation calls together, which the owner asked for. Following, refusing and reporting Finder aliases (`FinderAlias.swift`, `Aliases.swift`) is own logic too, authorised by the owner; the README, under Finder aliases, says which tools do what. Do not add logic of this server's own anywhere else.

## Apple frameworks

[FileManager](https://developer.apple.com/documentation/foundation/filemanager) for listing, enumeration, attributes, copy, move, replace, trash, remove, links, relationships, volumes and the iCloud methods; [`URLResourceValues`](https://developer.apple.com/documentation/foundation/urlresourcevalues) for resource values and tags; [`NSFileVersion`](https://developer.apple.com/documentation/foundation/nsfileversion) with `NSFileCoordinator` for versions; `URL` bookmark data for aliases; [`NSRegularExpression`](https://developer.apple.com/documentation/foundation/nsregularexpression) for `filesystem_grep`.

## Access

- The folders are the four of `Folders.reachable()`: `~/Desktop`, `~/Documents`, `~/Code`, `~/Downloads`, read and write, fixed by `Resources/entitlements.plist` and enforced by macOS. There is no setting, argument or scope code for folders.
- `FilesystemTools.resolve` is the one thin check: it canonicalises a path (`PathResolver`) and refuses one outside the four folders with `ToolError.outsideFolders`, which echoes the requested path and never the resolved one, so an error never discloses where a link leads. A tool that acts on a link itself resolves with `LastLink.keep`; one that follows it resolves with `.follow`. Finder aliases are followed there too, before the folder check: `AliasAtEnd` says what a tool does with one at the end of its path, `.follow` by default, `.actOn` by default with `LastLink.keep`, `.refuse` for a tool that writes into the item and `.leave` for a new output path. `filesystem_unmount_volume` takes a mount point and does not use the check, because a volume is mounted outside the four folders.
- `FileErrors.map` turns EPERM into `macOSRefused` (the sandbox or a privacy permission) and EACCES into `filePermissionRefused` (the file's own mode); `ToolError.message(folders:)` names the four folders and, for Desktop, Documents and Downloads, the Files & Folders switch. The tests inject their own folders into `FilesystemTools`, and the packed server never reads them from a setting.
- `refuseFixedFolder` keeps the four folders and any volume mount point from being removed, moved, replaced or trashed, because `removeItem` on a mount point would delete what is on the volume.
- `HardLinks.require` refuses a regular file that has other names before `filesystem_write` append or offset, `filesystem_set_attributes`, `filesystem_set_resource_values` and `filesystem_replace_version` change it in place. Overwrite and edit replace one name only and leave the other names as they are.
- `expected_name` is compared with the item's present file name by `FilesystemTools.requireName`, ignoring letter case and surrounding spaces. `filesystem_write` takes it only with `overwrite=true` or with `offset` on an existing file.

## Native surface not used

- Extended attributes (`listxattr` and the rest) are Darwin, not Foundation. ACLs need `CFFileSecurity`, and `fileSecurity` is not a readable key. Finder comments have no Foundation setter. `setUbiquitous` and published iCloud links need the app's own ubiquity container. `isSystemImmutable` is read-only in Swift.
- Put Back and emptying the Trash have no call.
- File-presenter APIs. `NSFileCoordinator` wraps the version tools only, as Apple asks; it is not wrapped around evict.
- Renaming a volume: `URLResourceValues.volumeName` is refused by the sandbox on a volume under `/Volumes`, so there is no tool, and `filesystem_set_resource_values` refuses `volumeName` because it renames the whole volume that holds an item.

## Commands

```bash
swift build
swift test
./scripts/pack.sh
```

## Architecture

Apple silicon only: `scripts/pack.sh` builds for arm64 alone and fails if the binary holds any other architecture. Do not add an x86_64 slice back.

`FilesystemTools` (`Dispatch.swift`, `ReadingTools.swift`, `WritingTools.swift`, `CloudTools.swift`) parses the arguments, resolves each path, calls Foundation, reads back what a write did and returns a `Reply`: the text and the objects it touched, each named by its file name with the path as identifier. `ResourceKeys.swift` is the table of URLResourceValues properties and their keys, generated from the SDK's interface; `Attributes.swift` does the same for `FileAttributeKey`. `VolumeControlling` is the one seam: `SystemVolumes` is the real one and only the server's `run` builds it.

Traps from Apple's documentation that the code answers. `Data.write` with `.withoutOverwriting` traps when combined with `.atomic`. `setResourceValues` and `setAttributes` ignore a value they cannot apply without an error, so both are read back and `notApplied` names the misses. `setAttributes` follows a final link. `replaceItemAt` deletes an existing item named like the backup, so the backup name is refused when taken. `removeItem` removes old versions too. `Data.write` with `.atomic` swaps the inode and drops Finder tags and other extended attributes, and `replaceItemAt` with a new empty file drops the quarantine and the hidden flag, so an overwrite and an edit copy the file with `copyItem` into a hidden folder beside it, write the copy and swap it in with `replaceItemAt`: a failure leaves the original, and tags, extended attributes, flags, permissions and the creation date stay. That replaces the inode, so append and offset, which write in place, refuse a file that has other names. `unmountVolume` accepts any path and unmounts the volume that holds it, so only a path that is a mount point of an ejectable or removable volume that is not the system's is unmounted. Setting `isResolved` to false or `isDiscardable` on the current version raises, so neither is exposed. A version is addressed by `<file name>#version-<n>`, an identifier this server keeps for the version's archived `persistentIdentifier` and refuses once it does not point to the same item.

How a tool keeps to the tool standard here. Sizes are constants in `ToolCatalog`, and the schemas quote them by interpolation. `Arguments.int` moves a quantity into its range and collects the sentence that says so in `notices`; `Arguments.exactInt` refuses `expected_count` outside its range; a wrong type is refused with the form expected, and so is an argument the schema does not list. Rows that are all in hand go through `ToolStandard.page`; rows that are not (an enumeration, a grep) are paged at the source and announced with `Notice.page`, with no total when the scan stopped early. `filesystem_read_text` reads UTF-8 by windows through `TextReader`, and decodes any other encoding whole up to `wholeFileBytes`. `Deadline` abandons a call at `FilesystemTools.defaultTimeout`; a scan returns what it has at `defaultScanBudget`. `BoundsTests` holds the bounds, the lengths and the notices to this.

The text the model reads is code: update the tool and argument descriptions and the manifest `tools` and `long_description` in the same commit as the behaviour. The server sends no instructions.

## Diagnostics

stdout is the JSON-RPC stream: never `print`. `Diagnostics` writes to stderr only a fixed event, the tool name, the error's kind and a duration; do not log an argument, a result, an error's `localizedDescription` or a path there. Names and paths go to the call log, from `MCPHandler`.
