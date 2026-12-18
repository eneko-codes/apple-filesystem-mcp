import Foundation

public struct Render: Sendable {
    let timeZone: TimeZone

    public init(timeZone: TimeZone = .current) {
        self.timeZone = timeZone
    }

    static func json(_ value: Value) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        guard let data = try? encoder.encode(value), let text = String(data: data, encoding: .utf8)
        else { return "null" }
        return text
    }

    func date(_ date: Date) -> Value {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        formatter.timeZone = timeZone
        return .string(formatter.string(from: date))
    }

    func date(_ date: Date?) -> Value { date.map(self.date) ?? .null }

    static func parseDate(_ text: String) -> Date? {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        if let date = formatter.date(from: text) { return date }
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.date(from: text)
    }

    static func text(_ text: String?) -> Value { text.map(Value.string) ?? .null }

    func value(_ any: Any?) -> Value {
        guard let any else { return .null }
        switch any {
        case is NSNull:
            return .null
        case let date as Date:
            return self.date(date)
        case let url as URL:
            return .string(url.isFileURL ? url.path : url.absoluteString)
        case let text as String:
            return .string(text)
        case let type as FileAttributeType:
            return .string(type.rawValue)
        case let number as NSNumber:
            if CFGetTypeID(number) == CFBooleanGetTypeID() { return .bool(number.boolValue) }
            if CFNumberIsFloatType(number) { return .double(number.doubleValue) }
            return .int(number.intValue)
        case let error as NSError:
            return [
                "domain": .string(error.domain), "code": .int(error.code),
                "localizedDescription": .string(error.localizedDescription),
            ]
        case let name as PersonNameComponents:
            return [
                "namePrefix": Self.text(name.namePrefix), "givenName": Self.text(name.givenName),
                "middleName": Self.text(name.middleName), "familyName": Self.text(name.familyName),
                "nameSuffix": Self.text(name.nameSuffix), "nickname": Self.text(name.nickname),
            ]
        case let data as Data:
            return .string(data.base64EncodedString())
        case let list as [Any]:
            return .array(list.map { value($0) })
        case let table as [String: Any]:
            return .object(table.mapValues { value($0) })
        case let raw as any RawRepresentable:
            return value(raw.rawValue)
        default:
            return .string(String(describing: any))
        }
    }

    static func bytes(_ count: Int) -> String {
        guard count >= 1024 else { return "\(count) B" }
        let units = ["KB", "MB", "GB", "TB"]
        var value = Double(count) / 1024
        var unit = 0
        while value >= 1024, unit < units.count - 1 {
            value /= 1024
            unit += 1
        }
        return String(format: value < 10 ? "%.1f %@" : "%.0f %@", value, units[unit])
    }

    static func excerpt(_ text: String) -> String {
        ToolStandard.echo(text.replacingOccurrences(of: "\n", with: "⏎"))
    }
}
