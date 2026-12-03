import Foundation

/// The exact replacement behind `filesystem_edit`, on bytes already read.
///
/// Pure, so the real store and the tests' in-memory tree run the same checks: the file is
/// held whole, so it is refused above `maximumBytes`; it is changed as UTF-8 only; and the
/// occurrences are counted before anything is replaced, so an edit meant for one place
/// never silently hits five.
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
        return (Data(text.replacingOccurrences(of: find, with: replace, options: .literal).utf8), occurrences)
    }

    /// Non-overlapping occurrences, which is what `replacingOccurrences` will replace.
    /// Counting any other way would make the expected-count guard disagree with the edit
    /// it is guarding. Both compare `.literal`ly: without it Foundation takes an accented
    /// letter and the same letter followed by a combining accent for one another.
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
