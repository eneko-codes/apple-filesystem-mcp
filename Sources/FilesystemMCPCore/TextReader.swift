import Foundation

struct UTF8ChunkDecoder {
    private var heldBack = Data()

    mutating func decode(_ chunk: Data) -> String? {
        var bytes = heldBack + chunk
        let unfinished = Self.unfinishedSuffixLength(bytes)
        heldBack = Data(bytes.suffix(unfinished))
        bytes.removeLast(unfinished)
        return String(validating: bytes, as: UTF8.self)
    }

    var endedOnACharacter: Bool { heldBack.isEmpty }

    static func unfinishedSuffixLength(_ bytes: Data) -> Int {
        for back in 1...3 where back <= bytes.count {
            let byte = bytes[bytes.endIndex - back]
            if byte & 0b1100_0000 == 0b1000_0000 { continue }
            let length = byte >= 0xF0 ? 4 : byte >= 0xE0 ? 3 : byte >= 0xC0 ? 2 : 1
            return length > back ? back : 0
        }
        return 0
    }
}

struct CharacterWindow {
    let characterOffset: Int
    let maxCharacters: Int

    private(set) var text = ""
    private(set) var total = 0
    private var taken = 0
    private var unfinished = ""

    init(characterOffset: Int, maxCharacters: Int) {
        self.characterOffset = characterOffset
        self.maxCharacters = maxCharacters
    }

    mutating func append(_ piece: String) {
        let joined = unfinished + piece
        guard !joined.isEmpty else { return }
        let last = joined.index(before: joined.endIndex)
        count(joined[..<last])
        unfinished = String(joined[last...])
    }

    mutating func finish() {
        count(Substring(unfinished))
        unfinished = ""
    }

    private mutating func count(_ settled: Substring) {
        let count = settled.count
        defer { total += count }
        let room = maxCharacters - taken
        guard room > 0, total + count > characterOffset else { return }
        let start = settled.index(settled.startIndex, offsetBy: Swift.max(characterOffset - total, 0))
        let end = settled.index(start, offsetBy: room, limitedBy: settled.endIndex) ?? settled.endIndex
        text += settled[start..<end]
        taken += settled.distance(from: start, to: end)
    }
}

enum TextReader {

    typealias Chunks = ((Data) throws -> Bool) throws -> Void

    struct Window: Equatable {
        let text: String
        let totalCharacters: Int
        let isWholeFile: Bool
    }

    enum Outcome: Equatable {
        case window(Window)
        case binary
        case notUTF8
        case timeLimit(bytesRead: Int)
    }

    static let binaryProbeBytes = 8_000

    static func startsWithByteOrderMark(_ chunk: Data) -> Bool {
        let mark = Array(chunk.prefix(4))
        return mark.starts(with: [0xFF, 0xFE]) || mark.starts(with: [0xFE, 0xFF])
            || mark.starts(with: [0x00, 0x00, 0xFE, 0xFF])
    }

    static func read(
        characterOffset: Int, maxCharacters: Int, expired: @escaping () -> Bool, chunks: Chunks
    ) throws -> Outcome {
        var window = CharacterWindow(characterOffset: characterOffset, maxCharacters: maxCharacters)
        var decoder = UTF8ChunkDecoder()
        var bytesRead = 0
        var atTheStart = true
        var verdict: Outcome?
        var ranOutOfTime = false

        try chunks { chunk in
            if expired() {
                ranOutOfTime = true
                return false
            }
            if bytesRead == 0 {
                if startsWithByteOrderMark(chunk) {
                    verdict = .notUTF8
                    return false
                }
                if chunk.prefix(binaryProbeBytes).contains(0) {
                    verdict = .binary
                    return false
                }
            }
            bytesRead += chunk.count
            guard var text = decoder.decode(chunk) else {
                verdict = .notUTF8
                return false
            }
            if atTheStart, !text.isEmpty {
                if text.unicodeScalars.first == "\u{FEFF}" { text.unicodeScalars.removeFirst() }
                atTheStart = false
            }
            window.append(text)
            return true
        }
        if let verdict { return verdict }
        if ranOutOfTime {
            guard !window.text.isEmpty else { return .timeLimit(bytesRead: bytesRead) }
            return .window(Window(text: window.text, totalCharacters: window.total, isWholeFile: false))
        }
        guard decoder.endedOnACharacter else { return .notUTF8 }
        window.finish()
        return .window(Window(text: window.text, totalCharacters: window.total, isWholeFile: true))
    }
}
