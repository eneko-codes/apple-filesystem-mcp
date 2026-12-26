import Foundation

enum FileErrors {

    static func posixCode(_ error: Error) -> Int? {
        let nsError = error as NSError
        if nsError.domain == NSPOSIXErrorDomain { return nsError.code }
        guard let underlying = nsError.userInfo[NSUnderlyingErrorKey] as? NSError,
            underlying.domain == NSPOSIXErrorDomain
        else { return nil }
        return underlying.code
    }

    static func isMissing(_ error: Error) -> Bool {
        let nsError = error as NSError
        if nsError.domain == NSCocoaErrorDomain,
            nsError.code == NSFileNoSuchFileError || nsError.code == NSFileReadNoSuchFileError
        {
            return true
        }
        guard let code = posixCode(error) else { return false }
        return code == Int(ENOENT) || code == Int(ENOTDIR)
    }

    static func isWriting(_ error: Error) -> Bool {
        let nsError = error as NSError
        return nsError.domain == NSCocoaErrorDomain && (512..<768).contains(nsError.code)
    }

    static func map(_ error: Error, path: String, writing: Bool? = nil) -> ToolError {
        if let toolError = error as? ToolError { return toolError }
        if let problem = error as? FinderAlias.Problem { return .finderAlias(problem) }
        let nsError = error as NSError
        let isWriting = writing ?? Self.isWriting(error)
        switch posixCode(error) {
        case Int(EPERM)?: return .macOSRefused(path: path, writing: isWriting)
        case Int(EACCES)?: return .filePermissionRefused(path: path, writing: isWriting)
        default: break
        }
        if isMissing(error) { return .notFound(path: path) }
        if nsError.domain == NSCocoaErrorDomain, nsError.code == NSFileWriteFileExistsError {
            return .alreadyExists(path: path)
        }
        return .storeFailure("\(nsError.domain) \(nsError.code): \(nsError.localizedDescription)")
    }

    static func attempt<Result>(_ path: String, writing: Bool? = nil, _ body: () throws -> Result) throws -> Result {
        do {
            return try body()
        } catch {
            throw map(error, path: path, writing: writing)
        }
    }
}
