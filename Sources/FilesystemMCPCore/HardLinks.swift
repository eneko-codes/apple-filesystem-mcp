import Foundation

enum HardLinks {

    static func require(_ item: ResolvedPath, instead: String) throws {
        let attributes = try FileErrors.attempt(item.path) {
            try FileManager.default.attributesOfItem(atPath: item.path)
        }
        guard attributes[.type] as? FileAttributeType == .typeRegular else { return }
        let names = (attributes[.referenceCount] as? NSNumber)?.intValue ?? 1
        guard names <= 1 else {
            throw ToolError.hardLinked(path: item.path, names: names, instead: instead)
        }
    }
}
