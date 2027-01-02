import Foundation

enum TextFiles {

    struct TextRead {
        let text: String
        let encodingName: String
        let sizeBytes: Int
        let totalCharacters: Int?
    }

    static func name(of encoding: String.Encoding) -> String {
        ToolCatalog.textEncodings.first { $0.value == encoding }?.key ?? "rawValue \(encoding.rawValue)"
    }

    static func requireRegularFile(_ url: URL, path: String) throws -> Int {
        let values = try FileErrors.attempt(path, writing: false) {
            try url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
        }
        guard values.isRegularFile == true else {
            throw ToolError.unsupported(
                "'\(path)' is not a regular file (a pipe, a device or a socket, for example), so this server does not open it. Nothing was changed.")
        }
        return values.fileSize ?? 0
    }

    static func read(
        url: URL, path: String, encoding: String.Encoding?, characterOffset: Int, maxCharacters: Int,
        expired: @escaping () -> Bool
    ) throws -> TextRead {
        let size = try requireRegularFile(url, path: path)
        guard encoding == nil || encoding == .utf8 else {
            return try readWhole(
                url: url, path: path, size: size, encoding: encoding, characterOffset: characterOffset,
                maxCharacters: maxCharacters)
        }
        let outcome = try FileErrors.attempt(path, writing: false) {
            let handle = try FileHandle(forReadingFrom: url)
            defer { try? handle.close() }
            return try TextReader.read(
                characterOffset: characterOffset, maxCharacters: maxCharacters, expired: expired
            ) { body in
                while let chunk = try handle.read(upToCount: ToolCatalog.readChunkBytes), !chunk.isEmpty {
                    guard try body(chunk) else { return }
                }
            }
        }
        switch outcome {
        case .window(let window):
            return TextRead(
                text: window.text, encodingName: name(of: .utf8), sizeBytes: size,
                totalCharacters: window.isWholeFile ? window.totalCharacters : nil)
        case .binary:
            throw ToolError.undecodableText(path: path)
        case .timeLimit(let bytesRead):
            throw ToolError.readTimeLimit(
                path: path, bytesRead: bytesRead, seconds: Int(FilesystemTools.defaultScanBudget.components.seconds))
        case .notUTF8:
            guard encoding == nil else { throw ToolError.undecodableText(path: path) }
            return try readWhole(
                url: url, path: path, size: size, encoding: nil, characterOffset: characterOffset,
                maxCharacters: maxCharacters)
        }
    }

    private static func readWhole(
        url: URL, path: String, size: Int, encoding: String.Encoding?, characterOffset: Int,
        maxCharacters: Int
    ) throws -> TextRead {
        guard size <= ToolCatalog.wholeFileBytes else {
            throw ToolError.tooLargeToRead(path: path, bytes: size, maximum: ToolCatalog.wholeFileBytes)
        }
        let text: String
        let usedName: String
        do {
            if let encoding {
                text = try String(contentsOf: url, encoding: encoding)
                usedName = name(of: encoding)
            } else {
                var used = String.Encoding.utf8
                text = try String(contentsOf: url, usedEncoding: &used)
                usedName = name(of: used)
            }
        } catch let error as NSError
            where error.domain == NSCocoaErrorDomain
            && (error.code == NSFileReadInapplicableStringEncodingError
                || error.code == NSFileReadCorruptFileError)
        {
            throw ToolError.undecodableText(path: path)
        } catch {
            throw FileErrors.map(error, path: path)
        }
        let part = ToolStandard.window(of: text, characterOffset: characterOffset, maxCharacters: maxCharacters)
        return TextRead(text: part.text, encodingName: usedName, sizeBytes: size, totalCharacters: text.count)
    }

    struct WriteReceipt {
        let bytesWritten: Int
        let created: Bool
        let sizeBytes: Int
        let previousSizeBytes: Int
    }

    static func write(
        _ text: String, to path: ResolvedPath, overwrite: Bool, append: Bool, offset: Int?,
        truncate: Bool
    ) throws -> WriteReceipt {
        let url = path.url
        let data = Data(text.utf8)
        guard !path.isDirectory else { throw ToolError.notAFile(path: path.path) }
        guard path.exists || path.parentExists else { throw ToolError.notFound(path: path.path) }
        let previousSize = path.exists ? (try? FileManager.default.attributesOfItem(atPath: path.path)[.size] as? Int) ?? 0 : 0
        if path.exists, offset != nil || append {
            _ = try requireRegularFile(url, path: path.path)
            try HardLinks.require(path, instead: "overwrite=true and \(ToolCatalog.editName) replace the file with a new one and leave the other names as they are.")
        }
        try FileErrors.attempt(path.path, writing: true) {
            if let offset {
                guard path.exists else {
                    throw ToolError.badArgument(
                        name: "offset", reason: "the file does not exist; omit offset to create it")
                }
                let handle = try FileHandle(forWritingTo: url)
                defer { try? handle.close() }
                try handle.seek(toOffset: UInt64(offset))
                try handle.write(contentsOf: data)
                if truncate { try handle.truncate(atOffset: UInt64(offset + data.count)) }
            } else if append, path.exists {
                let handle = try FileHandle(forWritingTo: url)
                defer { try? handle.close() }
                try handle.seekToEnd()
                try handle.write(contentsOf: data)
            } else if path.exists {
                guard overwrite else { throw ToolError.alreadyExists(path: path.path) }
                _ = try requireRegularFile(url, path: path.path)
                try replaceContents(of: url, with: data)
            } else {
                try data.write(to: url, options: [.withoutOverwriting])
            }
        }
        let size = try FileErrors.attempt(path.path, writing: false) {
            try URL(fileURLWithPath: path.path).resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
        }
        return WriteReceipt(bytesWritten: data.count, created: !path.exists, sizeBytes: size, previousSizeBytes: previousSize)
    }

    static let stagingFolderPrefix = "filesystem-mcp-replacing-"

    static func replaceContents(of url: URL, with data: Data) throws {
        let fileManager = FileManager.default
        let staging = url.deletingLastPathComponent()
            .appendingPathComponent(".\(stagingFolderPrefix)\(UUID().uuidString)", isDirectory: true)
        try fileManager.createDirectory(at: staging, withIntermediateDirectories: false)
        defer { try? fileManager.removeItem(at: staging) }
        let staged = staging.appendingPathComponent(url.lastPathComponent)
        try fileManager.copyItem(at: url, to: staged)
        let handle = try FileHandle(forWritingTo: staged)
        do {
            try handle.truncate(atOffset: 0)
            try handle.write(contentsOf: data)
            try handle.synchronize()
            try handle.close()
        } catch {
            try? handle.close()
            throw error
        }
        _ = try fileManager.replaceItemAt(url, withItemAt: staged)
    }

    static func edit(
        _ path: ResolvedPath, find: String, replace: String, expectedCount: Int
    ) throws -> (replacements: Int, bytesWritten: Int) {
        guard !path.isDirectory else { throw ToolError.notAFile(path: path.path) }
        let url = path.url
        _ = try requireRegularFile(url, path: path.path)
        let data = try FileErrors.attempt(path.path, writing: false) {
            let handle = try FileHandle(forReadingFrom: url)
            defer { try? handle.close() }
            return try handle.read(upToCount: ToolCatalog.wholeFileBytes + 1) ?? Data()
        }
        let edited = try TextEdit.apply(
            to: data, path: path.path, find: find, replace: replace, expectedCount: expectedCount,
            maximumBytes: ToolCatalog.wholeFileBytes)
        try FileErrors.attempt(path.path, writing: true) { try replaceContents(of: url, with: edited.data) }
        return (edited.replacements, edited.data.count)
    }
}

enum TextEdit {

    static func apply(
        to data: Data, path: String, find: String, replace: String, expectedCount: Int,
        maximumBytes: Int
    ) throws -> (data: Data, replacements: Int) {
        guard data.count <= maximumBytes else {
            throw ToolError.tooLargeToEdit(path: path, maximum: maximumBytes)
        }
        guard let text = String(data: data, encoding: .utf8) else {
            throw ToolError.notUTF8(path: path)
        }
        let occurrences = count(of: find, in: text)
        guard occurrences > 0 else {
            throw ToolError.editTextNotFound(path: path, find: find)
        }
        guard occurrences == expectedCount else {
            throw ToolError.editTextAmbiguous(path: path, find: find, found: occurrences)
        }
        return (
            Data(text.replacingOccurrences(of: find, with: replace, options: .literal).utf8),
            occurrences
        )
    }

    static func count(of needle: String, in haystack: String) -> Int {
        guard !needle.isEmpty else { return 0 }
        var count = 0
        var searchRange = haystack.startIndex..<haystack.endIndex
        while let found = haystack.range(of: needle, options: .literal, range: searchRange) {
            count += 1
            searchRange = found.upperBound..<haystack.endIndex
        }
        return count
    }
}

struct GrepPage {
    struct Match {
        let path: String
        let lineNumber: Int
        let line: String
        let isClipped: Bool
    }

    enum Stop { case finished, pageFull, fileCeiling, timeLimit }

    var matches: [Match] = []
    var matchesFound = 0
    var filesSearched = 0
    var filesTooLarge = 0
    var filesNotText = 0
    var filesNotRead = 0
    var foldersNotListed = 0
    var hiddenSkipped = 0
    var packagesSkipped = 0
    var linksSkipped = 0
    var aliasesSkipped = 0
    var stop = Stop.finished
}

enum Grep {

    static func run(
        root: URL, expression: NSRegularExpression, nameExpression: NSRegularExpression?,
        limit: Int, offset: Int, expired: () -> Bool
    ) -> GrepPage {
        var page = GrepPage()
        let counter = Counter()
        let keys: [URLResourceKey] = [
            .isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey, .isHiddenKey, .isPackageKey,
            .isDirectoryKey, .isAliasFileKey,
        ]
        guard
            let enumerator = FileManager.default.enumerator(
                at: root, includingPropertiesForKeys: keys,
                options: [],
                errorHandler: { _, _ in
                    counter.value += 1
                    return true
                })
        else { return page }

        walk: while let url = enumerator.nextObject() as? URL {
            if expired() {
                page.stop = .timeLimit
                break
            }
            guard let values = try? url.resourceValues(forKeys: Set(keys)) else { continue }
            if values.isHidden == true || url.lastPathComponent.hasPrefix(".") {
                page.hiddenSkipped += 1
                if values.isDirectory == true { enumerator.skipDescendants() }
                continue
            }
            if values.isSymbolicLink == true {
                page.linksSkipped += 1
                continue
            }
            if values.isAliasFile == true {
                page.aliasesSkipped += 1
                continue
            }
            if values.isPackage == true {
                page.packagesSkipped += 1
                enumerator.skipDescendants()
                continue
            }
            guard values.isRegularFile == true else { continue }
            let name = url.lastPathComponent
            if let nameExpression,
                nameExpression.firstMatch(in: name, range: NSRange(name.startIndex..., in: name)) == nil
            {
                continue
            }
            guard page.filesSearched < ToolCatalog.grepFileCeiling else {
                page.stop = .fileCeiling
                break
            }
            guard (values.fileSize ?? 0) <= ToolCatalog.grepFileBytes else {
                page.filesTooLarge += 1
                continue
            }
            guard let data = try? Data(contentsOf: url) else {
                page.filesNotRead += 1
                continue
            }
            guard !data.prefix(8_000).contains(0), let text = String(data: data, encoding: .utf8)
            else {
                page.filesNotText += 1
                continue
            }
            page.filesSearched += 1
            let lines = text.split(omittingEmptySubsequences: false) { $0 == "\n" || $0 == "\r\n" }
            for (index, line) in lines.enumerated() {
                guard let matched = isMatch(expression, String(line), expired: expired) else {
                    page.stop = .timeLimit
                    break walk
                }
                guard matched else { continue }
                guard page.matchesFound < offset + limit else {
                    page.stop = .pageFull
                    break walk
                }
                if page.matchesFound >= offset {
                    let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
                    page.matches.append(
                        GrepPage.Match(
                            path: url.path, lineNumber: index + 1,
                            line: String(trimmed.prefix(ToolCatalog.grepLineWidth)),
                            isClipped: trimmed.count > ToolCatalog.grepLineWidth))
                }
                page.matchesFound += 1
            }
        }
        page.foldersNotListed = counter.value
        return page
    }

    final class Counter {
        var value = 0
    }

    private static func isMatch(
        _ expression: NSRegularExpression, _ line: String, expired: () -> Bool
    ) -> Bool? {
        var isMatch = false
        var gaveUp = false
        expression.enumerateMatches(
            in: line, options: [.reportProgress], range: NSRange(line.startIndex..., in: line)
        ) { result, flags, stop in
            if result != nil {
                isMatch = true
                stop.pointee = true
            } else if flags.contains(.progress), expired() {
                gaveUp = true
                stop.pointee = true
            }
        }
        return gaveUp ? nil : isMatch
    }
}
