import Foundation

enum Attributes {

    static let known: [(name: String, key: FileAttributeKey)] = [
        ("type", .type), ("size", .size), ("modificationDate", .modificationDate),
        ("referenceCount", .referenceCount), ("deviceIdentifier", .deviceIdentifier),
        ("ownerAccountName", .ownerAccountName), ("groupOwnerAccountName", .groupOwnerAccountName),
        ("posixPermissions", .posixPermissions), ("systemNumber", .systemNumber),
        ("systemFileNumber", .systemFileNumber), ("extensionHidden", .extensionHidden),
        ("hfsCreatorCode", .hfsCreatorCode), ("hfsTypeCode", .hfsTypeCode),
        ("immutable", .immutable), ("appendOnly", .appendOnly), ("creationDate", .creationDate),
        ("ownerAccountID", .ownerAccountID), ("groupOwnerAccountID", .groupOwnerAccountID),
        ("busy", .busy), ("protectionKey", .protectionKey), ("systemSize", .systemSize),
        ("systemFreeSize", .systemFreeSize), ("systemNodes", .systemNodes),
        ("systemFreeNodes", .systemFreeNodes),
    ]

    static let settableNames = [
        "posixPermissions", "ownerAccountName", "groupOwnerAccountName", "ownerAccountID",
        "groupOwnerAccountID", "immutable", "appendOnly", "extensionHidden", "busy", "creationDate",
        "modificationDate",
    ]

    static func render(_ attributes: [FileAttributeKey: Any], render: Render, only names: [String]? = nil)
        -> [String: Value]
    {
        var row: [String: Value] = [:]
        for (key, value) in attributes {
            guard let name = known.first(where: { $0.key == key })?.name else { continue }
            if let names, !names.contains(name) { continue }
            row[name] = render.value(value)
        }
        return row
    }

    static func native(_ fields: [String: Value]) throws -> [FileAttributeKey: Any] {
        var result: [FileAttributeKey: Any] = [:]
        for (name, field) in fields {
            guard let entry = known.first(where: { $0.name == name }), settableNames.contains(name)
            else {
                throw ToolError.badArgument(
                    name: "attributes",
                    reason: "'\(ToolStandard.echo(name))' cannot be set. Settable: \(settableNames.joined(separator: ", "))")
            }
            func wrong(_ expected: String) -> ToolError {
                .badArgument(name: "attributes", reason: "\(name) takes \(expected)")
            }
            switch name {
            case "posixPermissions":
                guard let number = field.intValue, ToolCatalog.posixPermissionsRange.contains(number)
                else { throw wrong("a whole number from 0 to \(ToolCatalog.posixPermissionsRange.upperBound)") }
                result[entry.key] = NSNumber(value: number)
            case "ownerAccountName", "groupOwnerAccountName":
                guard let text = field.stringValue, !text.isEmpty else { throw wrong("an account name") }
                result[entry.key] = text
            case "ownerAccountID", "groupOwnerAccountID":
                guard let number = field.intValue, number >= 0 else { throw wrong("a whole number") }
                result[entry.key] = NSNumber(value: number)
            case "immutable", "appendOnly", "extensionHidden", "busy":
                guard let flag = field.boolValue else { throw wrong("true or false") }
                result[entry.key] = NSNumber(value: flag)
            default:
                guard let text = field.stringValue, let date = Render.parseDate(text) else {
                    throw wrong("an ISO 8601 date such as 2026-08-12T09:00:00+02:00")
                }
                result[entry.key] = date
            }
        }
        return result
    }

    static func agrees(_ requested: Value, _ current: Value) -> Bool {
        switch (requested, current) {
        case (.string(let left), .string(let right)):
            if let first = Render.parseDate(left), let second = Render.parseDate(right) {
                return abs(first.timeIntervalSince(second)) < 1
            }
            return left == right
        case (.array(let left), .array(let right)):
            return Set(left.compactMap(\.stringValue)) == Set(right.compactMap(\.stringValue))
        case (.object(let left), .object(let right)):
            return left.keys.allSatisfy { right[$0] != nil }
        case (.double, _), (_, .double):
            return requested.doubleValue == current.doubleValue
        default:
            return requested == current
        }
    }
}
