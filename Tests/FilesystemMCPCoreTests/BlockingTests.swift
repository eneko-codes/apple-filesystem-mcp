import Foundation
import Synchronization
import Testing

@testable import FilesystemMCPCore

enum VersionStore {
    static let answers: Bool = {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("invented-\(UUID().uuidString)")
        let file = folder.appendingPathComponent("a.txt")
        let source = folder.appendingPathComponent("b.txt")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? Data("a".utf8).write(to: file)
        try? Data("b".utf8).write(to: source)
        let answered = DispatchSemaphore(value: 0)
        Thread.detachNewThread {
            _ = try? NSFileVersion.addOfItem(at: file, withContentsOf: source, options: [])
            answered.signal()
        }
        let result = answered.wait(timeout: .now() + 15)
        guard result == .success else { return false }
        try? FileManager.default.removeItem(at: folder)
        return true
    }()
}

private final class Held: @unchecked Sendable {
    private let released = DispatchSemaphore(value: 0)

    func wait() { released.wait() }

    func release(_ count: Int) {
        for _ in 0..<count { released.signal() }
    }
}

@Suite("Calls that macOS never answers")
struct BlockingTests {

    @Test("More stuck calls than processors are all answered at their time limit")
    func stuckCallsAreAnswered() async throws {
        let space = try Workspace()
        _ = try space.file("a.txt")
        let held = Held()
        let calls = ProcessInfo.processInfo.activeProcessorCount * 2
        let tools = FilesystemTools(
            folders: space.folders,
            timeout: .seconds(1),
            scanClock: .init { { held.wait(); return false } },
            volumes: FakeVolumes())
        Thread.detachNewThread {
            Thread.sleep(forTimeInterval: 20)
            held.release(calls)
        }
        let started = ContinuousClock.now
        let answers = await withTaskGroup(of: ToolOutput.self) { group in
            for _ in 0..<calls {
                group.addTask {
                    await tools.handle(
                        ToolCall(name: ToolCatalog.readTextName, arguments: ["path": .string(space.writable.path + "/a.txt")]))
                }
            }
            return await group.reduce(into: [ToolOutput]()) { $0.append($1) }
        }
        #expect(ContinuousClock.now - started < .seconds(15))
        #expect(answers.count == calls && answers.allSatisfy(\.isError))
    }
}
