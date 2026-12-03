<p align="center">
  <img src="extension/icon.png" width="128" height="128" alt="apple-filesystem-mcp icon">
</p>

# apple-filesystem-mcp

A local MCP server, written in Swift, exposing the macOS filesystem to Claude through
`FileManager`. It ships as a Claude extension.

No Finder, no Apple events, no network. Everything is a direct filesystem call, gated by
two separate allow-lists chosen when the extension is installed: a broad list of folders
Claude may **read**, and a narrower list of folders it may **write to**. Nothing outside
either list is reachable, by any tool.

Not affiliated with or endorsed by Apple Inc.

## Tools

| Tool | What it does |
|---|---|
| `filesystem_status` | Checks which folders this server may read and which it may change, and whether macOS actually lets it reach each one. It reads no file contents. |
| `filesystem_list` | Lists the items directly inside one folder, without going into its subfolders. Hidden items are listed only with 'include_hidden'. Each file on the page is hashed unless 'hashes' is false; a page whose hashing takes more than 100 seconds ends early. |
| `filesystem_stat` | Reads the metadata of one file or folder. |
| `filesystem_tree` | Walks one folder 3 levels deep. Hidden items are walked only with 'include_hidden'. A page far into a large tree walks everything before it again, and a walk of more than 100 seconds returns what it reached and says it is partial. |
| `filesystem_read_text` | Reads a window of one text file. A UTF-8 file of any size is read; a file in another encoding (UTF-16 by its byte-order mark, otherwise a guess such as ISO Latin 1 or Mac OS Roman) is read only up to 16 MB. A window is counted in characters, so every call reads the file from its start. |
| `filesystem_grep` | Walks one folder and matches each line of its text files against a regular expression (ICU, the dialect of NSRegularExpression), reading the files itself; 'name_pattern' narrows which files are read. It does not search hidden items, the insides of packages such as applications, anything behind a symbolic link, binary files or files larger than 4.0 MB. The scan stops after 5000 files or 100 seconds. |
| `filesystem_get_tags` | Lists the Finder tags of one file or folder, read from an extended attribute without opening the file. |
| `filesystem_write` | Creates a UTF-8 text file, replaces one with overwrite=true, or adds to the end of one with append=true. Replacing discards the old contents: this server keeps no copy. |
| `filesystem_edit` | Replaces an exact string in one text file with another. The match is literal, whitespace, indentation and line endings included; no regular expression is involved. |
| `filesystem_mkdir` | Creates one folder inside a configured writable folder, together with the folders above it that are missing unless that is turned off. A folder that already exists is left as it is. |
| `filesystem_move` | Moves one file or folder to a new path, which is also how it is renamed. A move to another volume is a copy, and one that takes more than 180 seconds is answered with an error while it carries on. |
| `filesystem_copy` | Copies one file or folder and changes nothing at the source. A copy that takes more than 180 seconds is answered with an error while it carries on. |
| `filesystem_set_tags` | Replaces all the Finder tags of one file or folder with the list given: a tag that is not in the list is removed, and [] removes every tag. |
| `filesystem_trash` | Moves one file or folder to the Trash, where it stays until the person empties it; Finder's File → Put Back returns it to where it was. This server deletes nothing for good and cannot empty the Trash. |

## Install

### Requirements

- macOS 26 or later — the `tagNames` setter `filesystem_set_tags` needs does not exist
  earlier
- Swift 6.0 or later (Xcode 26 ships it)
- A code signing identity. Ad-hoc works, but every rebuild then asks for permission
  again — see Signing.

### Build and install

Releases on GitHub carry the source only, with no package, so you build the package yourself. With Xcode or its command line tools installed, run `./scripts/pack.sh` from the repository folder. It builds the release binary for Apple silicon, signs it and writes `dist/apple-filesystem-mcp.mcpb`. Then open `dist/apple-filesystem-mcp.mcpb` with Claude Desktop: double-click it, or choose Settings › Extensions › Advanced settings › Install Extension.

### Signing

The Swift build leaves a signature made by the linker. macOS treats a binary signed that way as signed by nobody and never shows it a permission dialog, so the packaging script always signs the binary again.

Unless told otherwise, it signs ad hoc: a signature with no certificate behind it. That is enough for macOS to run the server and to ask for the permissions it needs. But an ad-hoc signature carries no designated requirement, so macOS ties each permission to the hash of that one binary and asks again after every rebuild.

To keep permissions across rebuilds, sign with a certificate of your own: set `MCPB_SIGN_IDENTITY` to its name or its hash before running the script. Moving from ad hoc to a certificate, or from one certificate to another, costs one fresh round of permission dialogs.

### Set up

#### Configure the read and write scopes

This server is the one deliberate exception to "nothing to configure": `read_roots` and
`write_roots` are not a preference with a sensible default,
they are the security boundary itself. In Claude Desktop → Settings → Extensions →
Files, set:

- **Folders Claude may read** — required. Claude can list and read anything inside
  these; nothing outside them is reachable at all.
- **Folders Claude may write to** — optional. Keep this narrower than the read list and
  inside it. Leave it empty for a strictly read-only server.

Both are `multiple: true` directory pickers, passed to the binary as `--read-roots …`
and `--write-roots …`. There is no hardcoded fallback like `~/Documents` — an
unconfigured install reaches nothing, deliberately, rather than reaching folders nobody
chose.

#### Grant the permission

The first call that touches a folder raises the macOS consent dialog for it, one dialog
per top-level location, under System Settings → Privacy & Security → Files and Folders.
The embedded `Info.plist` declares separate usage descriptions for Desktop, Documents,
Downloads, removable volumes and network volumes — a read root anywhere else (iCloud
Drive, `~/Code`) falls under **Full Disk Access** instead, which has
no per-folder prompt and has to be granted by hand.

A root that is configured but never actually reached will not prompt. `filesystem_status`
probes every configured root and reports what it found, which is the quickest way to
tell "not yet touched" from "denied" from "outside the scope entirely".

If no dialog ever appears:

```bash
otool -P extension/server/apple-filesystem-mcp | grep UsageDescription
```

## Known limits

- **No duplicate-finding, disk-usage or "recent files" tool**, by design.
  `filesystem_list` and `filesystem_stat` give you the rows, with size and content hash;
  the comparison is yours.
- **`filesystem_grep` reads every file itself**, so it is far slower than a Spotlight
  search and should be scoped to the smallest folder that could hold the answer.
- **No content index, PDF text extraction or OCR here.** `filesystem_grep` is the only
  content-matching tool, and it reads the bytes itself.
- **`filesystem_grep` stops early by design**, at 5,000 files searched or 100 seconds, and
  passes over files larger than 4.0 MB, binary files, hidden items, the insides of packages
  and anything behind a symbolic link. Its first lines say when it stopped and how many
  files it passed over. A search that stopped is not an empty one.
- **A page deep into a large tree or search costs as much as everything before it.** Each
  call walks from the start, so narrowing the folder is cheaper than a large `offset`.
  `filesystem_tree` states a total only for a tree of at most 10,000 entries.
- **Each page is a new reading.** A folder that changes between two calls can move a row
  from one page to the next.
- **A long copy outlives its answer.** `filesystem_copy`, and `filesystem_move` across
  volumes, are answered with an error after 180 seconds while the operation carries on;
  there is no call that reports on it afterwards.
- **Files larger than 16 MB are listed without a hash** in `filesystem_list` and
  `filesystem_stat`, to avoid reading a whole folder of large files just to produce a
  listing.
- **`filesystem_edit` changes UTF-8 files of at most 16 MB.** It holds the whole file in
  memory to change it, and refuses a larger one without reading it.

## Development

```bash
swift build
swift test
```

The tests read only the repository's own files (the manifest, the README, `Info.plist`,
`Package.swift` and the sources) and temporary folders they make themselves and remove.
`PathScopeTests` runs against a modelled filesystem whose methods throw (bar
`canonicalise` and `probe`, which return values), so a scope test that accidentally
reached the disk fails loudly rather than quietly passing. The tools are driven against
`InMemoryStore`, an invented tree held in memory; the walks, the paging, the windows and
the checks of an edit it exercises are the same pure code (`FolderScan`, `TextReader`,
`TextEdit`) the real store runs. `SystemStoreTests` drives the real store in a temporary
folder of its own, for what only the disk can show: symbolic links, a refusal by macOS,
a file where a folder is expected. See `CLAUDE.md`, whose first section is the hard rule
that makes this non-negotiable: no agent working in this repository may touch a file
outside it.

Manual verification against real folders is the owner's job, by hand, with MCP
Inspector.

## Licence

MIT.
