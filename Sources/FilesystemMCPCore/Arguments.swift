import Foundation

public final class Arguments {
    private let values: [String: Value]

    public private(set) var notices: [String] = []

    public init(_ values: [String: Value]?) {
        self.values = values ?? [:]
    }

    private func given(_ name: String) -> Value? {
        guard let raw = values[name], !raw.isNull else { return nil }
        return raw
    }

    private func text(_ name: String) throws -> String? {
        guard let raw = given(name) else { return nil }
        guard let text = raw.stringValue else {
            throw ToolError.badArgument(name: name, reason: "text was expected")
        }
        return text
    }

    private func name(_ name: String) throws -> String? {
        guard let text = try text(name) else { return nil }
        guard !text.unicodeScalars.contains("\u{0}") else {
            throw ToolError.badArgument(name: name, reason: "it holds a NUL character, which no path or name can")
        }
        return text
    }

    private func wholeNumber(_ name: String) throws -> Int? {
        guard let raw = given(name) else { return nil }
        guard let number = raw.intValue else {
            throw ToolError.badArgument(name: name, reason: "a whole number was expected")
        }
        return number
    }


    public func requiredString(_ name: String) throws -> String {
        guard let raw = try self.name(name) else { throw ToolError.missingArgument(name) }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw ToolError.badArgument(name: name, reason: "it is empty")
        }
        return trimmed
    }

    public func path(_ name: String) throws -> String {
        let path = try requiredString(name)
        guard path.utf8.count <= ToolCatalog.longestPathBytes else {
            throw ToolError.badArgument(
                name: name,
                reason: """
                    it is \(path.utf8.count) bytes long, starting '\(ToolStandard.echo(path))'. \
                    A path is at most \(ToolCatalog.longestPathBytes) bytes
                    """)
        }
        return path
    }

    public func requiredRawString(_ name: String) throws -> String {
        guard let raw = try text(name) else { throw ToolError.missingArgument(name) }
        return raw
    }

    public func optionalString(_ name: String) throws -> String? {
        guard let raw = try self.name(name) else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }


    public func bool(_ name: String, default fallback: Bool = false) throws -> Bool {
        guard let raw = given(name) else { return fallback }
        guard let flag = raw.boolValue else {
            throw ToolError.badArgument(name: name, reason: "true or false was expected")
        }
        return flag
    }

    public func int(_ name: String, default fallback: Int, in range: ClosedRange<Int>) throws
        -> Int
    {
        guard let number = try wholeNumber(name) else { return fallback }
        return ToolStandard.clamp(number, to: range, argument: name, notices: &notices)
    }

    public func exactInt(_ name: String, default fallback: Int, in range: ClosedRange<Int>) throws
        -> Int
    {
        guard let number = try wholeNumber(name) else { return fallback }
        guard range.contains(number) else {
            throw ToolError.badArgument(
                name: name,
                reason: "a whole number from \(range.lowerBound) to \(range.upperBound) was expected")
        }
        return number
    }

    public func page(defaultLimit: Int, limits: ClosedRange<Int>) throws -> (limit: Int, offset: Int) {
        (
            try int("limit", default: defaultLimit, in: limits),
            try int("offset", default: 0, in: ToolCatalog.offsetRange)
        )
    }


    public func requiredStringArray(_ name: String) throws -> [String] {
        guard let raw = given(name) else { throw ToolError.missingArgument(name) }
        guard let entries = raw.arrayValue, entries.allSatisfy({ $0.stringValue != nil }) else {
            throw ToolError.badArgument(name: name, reason: "a list of texts was expected")
        }
        return entries.compactMap(\.stringValue)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    public func optionalInt(_ name: String, in range: ClosedRange<Int>) throws -> Int? {
        guard let number = try wholeNumber(name) else { return nil }
        guard range.contains(number) else {
            throw ToolError.badArgument(
                name: name,
                reason: "a whole number from \(range.lowerBound) to \(range.upperBound) was expected")
        }
        return number
    }

    public func choice(_ name: String, allowed: [String], default fallback: String? = nil) throws
        -> String
    {
        guard let raw = try text(name) else {
            if let fallback { return fallback }
            throw ToolError.missingArgument(name)
        }
        guard allowed.contains(raw) else {
            throw ToolError.badArgument(
                name: name, reason: "one of \(allowed.joined(separator: ", ")) was expected")
        }
        return raw
    }

    public func choices(_ name: String, allowed: [String], default fallback: [String] = []) throws
        -> [String]
    {
        guard let raw = given(name) else { return fallback }
        guard let entries = raw.arrayValue, entries.allSatisfy({ $0.stringValue != nil }) else {
            throw ToolError.badArgument(name: name, reason: "a list of texts was expected")
        }
        let names = entries.compactMap(\.stringValue)
        if let unknown = names.first(where: { !allowed.contains($0) }) {
            throw ToolError.badArgument(
                name: name,
                reason: "'\(ToolStandard.echo(unknown))' is not one of \(allowed.joined(separator: ", "))")
        }
        return names
    }

    public func optionalStringArray(_ name: String) throws -> [String]? {
        guard given(name) != nil else { return nil }
        return try requiredStringArray(name)
    }

    public func object(_ name: String) throws -> [String: Value] {
        guard let raw = given(name) else { throw ToolError.missingArgument(name) }
        guard let fields = raw.objectValue else {
            throw ToolError.badArgument(name: name, reason: "an object was expected")
        }
        return fields
    }
}
