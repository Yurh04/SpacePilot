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

    func testParallelBatchesKeepNamesAndVisitExtensionlessDirectories() async throws {
        var files = Dictionary(uniqueKeysWithValues: (0..<1100).map { ("item-\($0)", $0 + 1) })
        files["Folder/录音.MP3"] = 1200
        files["another.data/sub/copy.mp3"] = 1200
        files["other.data"] = 1200
        let tree = try TemporaryTree(files: files)
        let root = tree.url.resolvingSymlinksInPath()
        let large = try await FileAnalysis.scan(root: root, mode: .large, minimumBytes: 900)
        XCTAssertEqual(large.files.count, 204)
        XCTAssertEqual(large.inaccessible, 0)
        for file in large.files where file.url.lastPathComponent.hasPrefix("item-") {
            XCTAssertEqual(file.size, Int64(try XCTUnwrap(files[file.url.lastPathComponent])))
        }
        let duplicates = try await FileAnalysis.scan(root: root, mode: .duplicates, minimumBytes: 1)
        XCTAssertEqual(duplicates.groups.count, 1)
        XCTAssertEqual(duplicates.groups.first?.files.count, 2)
        XCTAssertEqual(duplicates.examined, large.examined)
        XCTAssertFalse(duplicates.truncated)
    }

    func testSampleMatchesStillRequireFullContentAndReview() async throws {
        let tree = try TemporaryTree(files: [:])
        let home = tree.url.resolvingSymlinksInPath()
        let root = home.appending(path: "Downloads")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let length: UInt64 = 9 * 1024 * 1024
        for (name, offset) in [("a.mov", length), ("b.mov", length), ("c.mov", length/2),
                               ("d.mov", 0), ("e.mov", length-1)] {
            let url = root.appending(path: name)
            try Data().write(to: url)
            let handle = try FileHandle(forWritingTo: url)
            try handle.truncate(atOffset: length)
            if offset < length {
                try handle.seek(toOffset: offset)
                try handle.write(contentsOf: Data([1]))
            }
            try handle.close()
        }
        let report = try await FileAnalysis.scan(root: root, mode: .duplicates, minimumBytes: 1)
        XCTAssertEqual(report.inaccessible, 0)
        XCTAssertEqual(report.groups.count, 1)
        let group = try XCTUnwrap(report.groups.first)
        XCTAssertEqual(group.files.map { $0.url.lastPathComponent }, ["a.mov", "b.mov"])
        let review = try await FileCleanupReview.prepare(report: report, selected: [group.files[1].url], home: home)
        XCTAssertEqual(review.entries.first?.keeper?.url, group.files[0].url)
    }
}
