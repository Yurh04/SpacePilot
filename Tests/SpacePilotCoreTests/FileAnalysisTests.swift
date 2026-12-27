import Foundation
import XCTest
@testable import SpacePilotCore

final class FileAnalysisTests: XCTestCase {
    func testDuplicateContentsNotNamesAndWholeGroupFiltering() async throws {
        let tree = try TemporaryTree(files: [
            "A/original.mov": 600_000, "B/copy.MOV": 600_000, "C/renamed.mp4": 600_000,
            "Z/original.mov": 600_000, "a.pdf": 40, "b.pdf": 40, "small.jpg": 2
        ])
        let root = tree.url.resolvingSymlinksInPath()
        let file = try FileHandle(forWritingTo: root.appending(path: "Z/original.mov"))
        try file.seek(toOffset: 599_999)
        try file.write(contentsOf: Data([0x42]))
        try file.close()
        let result = try await FileAnalysis.scan(root: root, mode: .duplicates, minimumBytes: 40)
        XCTAssertEqual(result.groups.map(\.extraBytes), [1_200_000, 40])
        XCTAssertEqual(result.filtered("COPY.mov").groups.first?.files.count, 3)
        XCTAssertEqual(result.extraBytes, 1_200_040)
        XCTAssertEqual(result.filtered("copy.mov").extraBytes, 1_200_000)
        XCTAssertEqual(result.filtered("Z/original").groups.count, 0)
        XCTAssertEqual(result.groups[0].files.map { $0.url.lastPathComponent }, ["original.mov", "copy.MOV", "renamed.mp4"])
        XCTAssertTrue(result.files.isEmpty)
    }

    func testSkipsLinksPackagesLogsSessionsAndHiddenPaths() async throws {
        let tree = try TemporaryTree(files: [
            "image.png": 100, "hard.png": 100, "messages/chat.png": 100, "logs/a.png": 100,
            "example.app/Contents/file.png": 100, "hidden/.secret.png": 100, "sessions/1.pdf": 100,
            "chat.log": 100, "debug.log.gz": 100, "chat.zip": 100, "a.jsonl": 100
        ])
        let root = tree.url.resolvingSymlinksInPath()
        try FileManager.default.linkItem(at: root.appending(path: "hard.png"), to: root.appending(path: "same.png"))
        try FileManager.default.createSymbolicLink(at: root.appending(path: "loop"), withDestinationURL: root)
        let result = try await FileAnalysis.scan(root: root, mode: .duplicates, minimumBytes: 1)
        XCTAssertTrue(result.groups.isEmpty)
        XCTAssertGreaterThan(result.skipped, 0)
        let large = try await FileAnalysis.scan(root: root, mode: .large, minimumBytes: 1)
        XCTAssertEqual(large.files.filter { $0.url.pathExtension == "png" }.count, 2)
    }

    func testLargeSortBoundaryLimitAndFilter() async throws {
        let tree = try TemporaryTree(files: ["a.bin": 3, "Folder/b.bin": 20, "third.txt": 100])
        let root = tree.url.resolvingSymlinksInPath()
        let result = try await FileAnalysis.scan(root: root, mode: .large, minimumBytes: 20)
        XCTAssertEqual(result.files.map(\.size), [100,20])
        XCTAssertEqual(result.totalSize, 120)
        XCTAssertEqual(result.filtered("Folder/b").totalSize, 20)
        XCTAssertEqual(result.filtered("Folder/b").files.count, 1)
        XCTAssertFalse(result.truncated)
        let partial = try await FileAnalysis.run(root: root, mode: .large, minimumBytes: 1, limit: 1)
        XCTAssertTrue(partial.truncated)
        XCTAssertEqual(partial.files.count, 1)
    }

    func testRefusesHomeSymlinkAndPrivateRoot() async throws {
        let tree = try TemporaryTree(files: ["Logs/file.pdf": 100])
        let root = tree.url.resolvingSymlinksInPath()
        let link = root.appending(path: "alias")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: root)
        for path in [root.appending(path: "Logs"), link, FileManager.default.homeDirectoryForCurrentUser] {
            do {
                _ = try await FileAnalysis.scan(root: path, mode: .duplicates, minimumBytes: 1)
                XCTFail("Expected refusal")
            } catch FileAnalysis.Failure.invalidRoot {}
        }
    }

    func testReplacedFilesCannotBecomeDuplicates() async throws {
        let tree = try TemporaryTree(files: ["a.jpg": 1024, "b.jpg": 1024])
        let root = tree.url.resolvingSymlinksInPath()
        let result = try await FileAnalysis.scan(root: root, mode: .duplicates, minimumBytes: 1) { phase in
            if case .verifying(0, _) = phase {
                try? Data(repeating: 65, count: 1024).write(to: root.appending(path: "b.jpg"), options: .atomic)
            }
        }
        XCTAssertEqual(result.inaccessible, 1)
        XCTAssertTrue(result.groups.isEmpty)
    }

    func testCancelsWithinOneDirectoryEvenWhenAllFilesAreBelowThreshold() async throws {
        let tree = try TemporaryTree(files: ["a.pdf": 1, "b.pdf": 1])
        let root = tree.url.resolvingSymlinksInPath()
        let task = Task {
            try await FileAnalysis.scan(root: root, mode: .large, minimumBytes: 1_000_000) { phase in
                if case .enumerating(1) = phase { withUnsafeCurrentTask { $0?.cancel() } }
            }
        }
        do { _ = try await task.value; XCTFail("Published a cancelled scan") }
        catch is CancellationError {}
    }

    func testCancellationDuringVerification() async throws {
        let tree = try TemporaryTree(files: ["a.pdf": 4096, "b.pdf": 4096])
        let root = tree.url.resolvingSymlinksInPath()
        let task = Task {
            try await FileAnalysis.scan(root: root, mode: .duplicates, minimumBytes: 1) { phase in
                if case .verifying = phase { withUnsafeCurrentTask { $0?.cancel() } }
            }
        }
        do { _ = try await task.value; XCTFail("Cancelled result published") }
        catch is CancellationError {}
    }
}
