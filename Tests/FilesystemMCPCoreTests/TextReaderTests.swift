import Foundation
import Testing

@testable import FilesystemMCPCore

private func chunks(of data: Data, size: Int) -> TextReader.Chunks {
    { body in
        var start = 0
        while start < data.count {
            let end = min(start + size, data.count)
            guard try body(data.subdata(in: start..<end)) else { return }
            start = end
        }
    }
}

private func countdown(_ allowed: Int) -> () -> Bool {
    let seen = Seen()
    return { seen.next() > allowed }
}

private final class Seen: @unchecked Sendable {
    private let lock = NSLock()
    private var value = 0
    func next() -> Int { lock.withLock { value += 1; return value } }
}

@Suite("Reading text by windows")
struct TextReaderTests {

    private static let awkward =
        "añ👩‍👩‍👧 e\u{301}x\r\ny🇪🇸🇫🇷z\u{FEFF}日本語\n" + String(repeating: "línea ñ\r\n", count: 40)

    private func window(
        of data: Data, chunk: Int, offset: Int, size: Int, expired: @escaping () -> Bool = { false }
    ) throws -> TextReader.Outcome {
        try TextReader.read(
            characterOffset: offset, maxCharacters: size, expired: expired,
            chunks: chunks(of: data, size: chunk))
    }

    @Test("UTF-8 cut at any byte decodes to the same text as the whole")
    func chunkedDecodingMatchesTheWhole() {
        let data = Data(Self.awkward.utf8)
        for size in 1...9 {
            var decoder = UTF8ChunkDecoder()
            var joined = ""
            var start = 0
            while start < data.count {
                let end = min(start + size, data.count)
                joined += decoder.decode(data.subdata(in: start..<end)) ?? "<not UTF-8>"
                start = end
            }
            #expect(decoder.endedOnACharacter, "chunks of \(size)")
            #expect(joined == Self.awkward, "chunks of \(size)")
        }
    }

    @Test("Bytes that are not UTF-8, or stop in the middle of a character, are not taken for it")
    func invalidUTF8IsRefused() {
        var decoder = UTF8ChunkDecoder()
        #expect(decoder.decode(Data([0x61, 0xFF, 0x62])) == nil)
        var cut = UTF8ChunkDecoder()
        #expect(cut.decode(Data([0x61, 0xC3])) == "a")
        #expect(!cut.endedOnACharacter)
    }

    @Test("A window cut from pieces is the window cut from the whole, wherever the pieces break")
    func pieceWindowMatchesTheWhole() {
        let whole = Self.awkward
        let scalars = Array(whole.unicodeScalars)
        for pieceSize in [1, 2, 3, 5, 8, 13] {
            for (offset, size) in [(0, 5), (3, 4), (7, 30), (0, 10_000), (whole.count - 2, 9), (whole.count + 4, 3)] {
                var window = CharacterWindow(characterOffset: offset, maxCharacters: size)
                var start = 0
                while start < scalars.count {
                    let end = min(start + pieceSize, scalars.count)
                    var piece = String.UnicodeScalarView()
                    piece.append(contentsOf: scalars[start..<end])
                    window.append(String(piece))
                    start = end
                }
                window.finish()
                let expected = ToolStandard.window(of: whole, characterOffset: offset, maxCharacters: size)
                #expect(window.text == expected.text, "pieces of \(pieceSize), window \(offset)+\(size)")
                #expect(window.total == whole.count, "pieces of \(pieceSize)")
            }
        }
    }

    @Test("A file read in chunks of any size gives the same windows and the same count")
    func chunkedReadMatchesTheWhole() throws {
        let data = Data(Self.awkward.utf8)
        for chunk in [1, 2, 3, 4, 7, 64, 1_000_000] {
            var offset = 0
            var joined = ""
            while offset < Self.awkward.count {
                guard case .window(let window) = try window(of: data, chunk: chunk, offset: offset, size: 17) else {
                    Issue.record("chunks of \(chunk): no window")
                    return
                }
                #expect(window.totalCharacters == Self.awkward.count, "chunks of \(chunk)")
                #expect(window.isWholeFile)
                guard !window.text.isEmpty else {
                    Issue.record("chunks of \(chunk): an empty window before the end")
                    return
                }
                joined += window.text
                offset += window.text.count
            }
            #expect(joined == Self.awkward, "chunks of \(chunk)")
        }
    }

    @Test("A byte-order mark at the start is left out, whatever the first chunk holds of it")
    func byteOrderMarkIsNotText() throws {
        let data = Data([0xEF, 0xBB, 0xBF]) + Data("marked".utf8)
        for chunk in [1, 2, 3, 4, 100] {
            #expect(
                try window(of: data, chunk: chunk, offset: 0, size: 100)
                    == .window(.init(text: "marked", totalCharacters: 6, isWholeFile: true)),
                "chunks of \(chunk)")
        }
    }

    @Test("An empty file is an empty text")
    func emptyFile() throws {
        #expect(
            try window(of: Data(), chunk: 10, offset: 0, size: 10)
                == .window(.init(text: "", totalCharacters: 0, isWholeFile: true)))
    }

    @Test("Binary data, a UTF-16 mark and other bytes are told apart")
    func verdicts() throws {
        #expect(try window(of: Data([0x89, 0x50, 0x4E, 0x47, 0x00, 0x00, 0x01]), chunk: 64, offset: 0, size: 10) == .binary)
        #expect(try window(of: Data([0xFF, 0xFE, 0x61, 0x00]), chunk: 64, offset: 0, size: 10) == .notUTF8)
        #expect(try window(of: Data([0x00, 0x00, 0xFE, 0xFF, 0x00, 0x00, 0x00, 0x61]), chunk: 64, offset: 0, size: 10) == .notUTF8)
        #expect(try window(of: Data([0x63, 0x61, 0x66, 0xE9]), chunk: 64, offset: 0, size: 10) == .notUTF8)
        #expect(try window(of: Data([0x63, 0x61, 0x66, 0xC3]), chunk: 64, offset: 0, size: 10) == .notUTF8)
    }

    @Test("A read that runs out of time after the window was cut returns it and says the length is unknown")
    func timeLimitAfterTheWindow() throws {
        let data = Data(String(repeating: "x", count: 1000).utf8)
        let outcome = try window(of: data, chunk: 100, offset: 0, size: 10, expired: countdown(3))
        guard case .window(let window) = outcome else {
            Issue.record("expected the window that was cut")
            return
        }
        #expect(window.text == "xxxxxxxxxx")
        #expect(!window.isWholeFile)
        #expect(window.totalCharacters <= 300)
    }

    @Test("A read that runs out of time before the window is reached says how far it got")
    func timeLimitBeforeTheWindow() throws {
        let data = Data(String(repeating: "x", count: 1000).utf8)
        let outcome = try window(of: data, chunk: 100, offset: 500, size: 10, expired: countdown(3))
        #expect(outcome == .timeLimit(bytesRead: 300))
    }
}

@Suite("filesystem_read_text on large files")
struct ReadTextLargeFileTests {

    private static let line = "línea ancha número ñ\n"
    private static let lines = 800_000

    private static func largeFile(in space: Workspace) throws -> URL {
        try space.file("large.txt", String(repeating: line, count: lines))
    }

    private func body(_ call: Call) -> String { call.object["text"] as? String ?? "" }

    @Test("A UTF-8 file larger than 16 MB is read by windows, from the start, the middle and the end")
    func windowsOfALargeFile() async throws {
        let space = try Workspace()
        let file = try Self.largeFile(in: space)
        let size = try #require(file.resourceValues(forKeys: [.fileSizeKey]).fileSize)
        #expect(size > ToolCatalog.wholeFileBytes)
        let perLine = Self.line.count
        let total = perLine * Self.lines

        let start = await space.call(ToolCatalog.readTextName, ["path": .string(file.path), "max_characters": 30])
        #expect(!start.isError, "\(start.text.prefix(300))")
        #expect(start.object["encoding"] as? String == "utf8")
        #expect(start.object["sizeBytes"] as? Int == size)
        #expect(start.object["characters"] as? Int == total)
        #expect(body(start) == String(String(repeating: Self.line, count: 2).prefix(30)))
        #expect(start.notices == "Characters 1–30 of \(total). Pass character_offset=30 for the rest.")

        let middleOffset = perLine * 400_000 + 3
        let middle = await space.call(
            ToolCatalog.readTextName,
            ["path": .string(file.path), "character_offset": .int(middleOffset), "max_characters": 50])
        #expect(body(middle) == String(String(repeating: Self.line, count: 4).dropFirst(3).prefix(50)))

        let tail = await space.call(
            ToolCatalog.readTextName, ["path": .string(file.path), "character_offset": .int(total - 5)])
        #expect(body(tail) == String(Self.line.suffix(5)))
        #expect(tail.notices == "Characters \(total - 4)–\(total) of \(total). That is all.")

        let past = await space.call(
            ToolCatalog.readTextName, ["path": .string(file.path), "character_offset": .int(total + 10)])
        #expect(body(past).isEmpty)
        #expect(past.notices.contains("is past the end. That is all."))
    }

    @Test("A read of a large file that runs out of time returns its window with a partial notice, or an error before it")
    func largeFileTimeLimit() async throws {
        let space = try Workspace()
        let file = try Self.largeFile(in: space)
        let expiring = FilesystemTools(
            folders: space.folders, scanClock: .init { let seen = Seen(); return { seen.next() > 2 } },
            volumes: FakeVolumes())
        let first = await expiring.handle(
            ToolCall(name: ToolCatalog.readTextName, arguments: ["path": .string(file.path), "max_characters": 10]))
        #expect(!first.isError)
        #expect(first.text.hasPrefix("Partial: the time limit was reached after "))
        #expect(first.text.contains("Narrow by character_offset=10 to read on."))
        #expect(first.text.contains("\"characters\":null"))

        let deep = await expiring.handle(
            ToolCall(
                name: ToolCatalog.readTextName,
                arguments: ["path": .string(file.path), "character_offset": .int(15_000_000)]))
        #expect(deep.isError && deep.text.contains("did not reach the requested characters"))
    }

    @Test("A file that is not UTF-8 is decoded whole up to 16 MB and refused beyond it, naming the reason")
    func otherEncodingsHaveACeiling() async throws {
        let space = try Workspace()
        let small = space.writable.appendingPathComponent("small-latin.txt")
        try #require(String(repeating: "señal ", count: 100).data(using: .isoLatin1)).write(to: small)
        let guessed = await space.call(ToolCatalog.readTextName, ["path": .string(small.path)])
        #expect(guessed.isError && guessed.text.contains("Pass encoding"), "\(guessed.text.prefix(200))")
        let read = await space.call(
            ToolCatalog.readTextName,
            ["path": .string(small.path), "encoding": "isoLatin1", "max_characters": 12])
        #expect(!read.isError, "\(read.text.prefix(200))")
        #expect(body(read) == "señal señal ")
        #expect(read.object["characters"] as? Int == 600)

        let big = space.writable.appendingPathComponent("big-latin.txt")
        try #require(String(repeating: "señal ", count: 3_000_000).data(using: .isoLatin1)).write(to: big)
        for arguments: [String: Value] in [["path": .string(big.path)], ["path": .string(big.path), "encoding": "isoLatin1"]] {
            let refused = await space.call(ToolCatalog.readTextName, arguments)
            #expect(refused.isError && refused.text.contains("is not UTF-8 text"), "\(refused.text.prefix(200))")
            #expect(refused.text.contains("up to 16 MB"))
        }
    }

    @Test("UTF-16 with a byte-order mark is still detected, and an explicit utf8 on it is refused")
    func utf16() async throws {
        let space = try Workspace()
        let file = space.writable.appendingPathComponent("wide.txt")
        try #require("wide text".data(using: .utf16)).write(to: file)
        let detected = await space.call(ToolCatalog.readTextName, ["path": .string(file.path)])
        #expect(body(detected) == "wide text")
        #expect(detected.object["encoding"] as? String == "utf16")
        let forced = await space.call(ToolCatalog.readTextName, ["path": .string(file.path), "encoding": "utf8"])
        #expect(forced.isError && forced.text.contains("not text in the encoding asked for"))
    }
}
