import Foundation
import XCTest
@testable import SpacePilotCore

private struct TestFileMover: TrashMoving {
    let target: URL
    var removeKeeper: URL?
    func moveToTrash(_ url: URL) throws -> URL {
        let dest = target.appending(path: url.lastPathComponent)
        try FileManager.default.moveItem(at: url, to: dest)
        if let removeKeeper { try FileManager.default.moveItem(at: removeKeeper, to: target.appending(path: "changed")) }
        return dest
    }
}

final class FileCleanupReviewTests: XCTestCase {
    private func refused(_ operation: () async throws -> Void) async {
        do { try await operation(); XCTFail("Expected rejection") } catch {}
    }

    func testDuplicateRequiresSurvivorAndRechecksItForEachMove() async throws {
        let tree = try TemporaryTree(files: ["Downloads/a.pdf": 512, "Downloads/b.pdf": 512, "Downloads/c.pdf": 512])
        let home = tree.url.resolvingSymlinksInPath()
        let report = try await FileAnalysis.scan(root: home.appending(path: "Downloads"), mode: .duplicates, minimumBytes: 1)
        let urls = try XCTUnwrap(report.groups.first).files.map(\.url)
        await refused { _ = try await FileCleanupReview.prepare(report: report, selected: Set(urls), home: home) }
        let review = try await FileCleanupReview.prepare(report: report, selected: Set(urls.prefix(2)), home: home)
        XCTAssertEqual(review.entries.map { $0.keeper?.url }, [urls[2], urls[2]])
        let (_, result) = try await review.execute(snapshotID: UUID(), explanation: "test",
            mover: TestFileMover(target: home, removeKeeper: urls[2]))
        XCTAssertEqual(result.outcomes.map(\.status), [.movedToTrash, .skippedChanged])
        XCTAssertTrue(FileManager.default.fileExists(atPath: urls[1].path))
    }

    func testLargeOnlyMovesExplicitSelectionAndRejectsReplacements() async throws {
        let tree = try TemporaryTree(files: ["Documents/b.mov": 300, "Documents/a.mov": 200, "Other/c.mov": 400])
        let home = tree.url.resolvingSymlinksInPath()
        let report = try await FileAnalysis.scan(root: home, mode: .large, minimumBytes: 1)
        let urls = report.files.map(\.url)
        XCTAssertEqual(urls.count, 3)
        await refused { _ = try await FileCleanupReview.prepare(report: report, selected: [], home: home) }
        await refused { _ = try await FileCleanupReview.prepare(report: report, selected: [urls[0]], home: home) }
        let review = try await FileCleanupReview.prepare(report: report, selected: [urls[1]], home: home)
        try Data(repeating: 8, count: 300).write(to: urls[1], options: .atomic)
        await refused { _ = try await review.execute(snapshotID: UUID(), explanation: "", mover: TestFileMover(target: home)) }
        let next = try await FileCleanupReview.prepare(report: report, selected: [urls[2]], home: home)
        let (_, result) = try await next.execute(snapshotID: UUID(), explanation: "", mover: TestFileMover(target: home))
        XCTAssertEqual(result.summary, .success)
        XCTAssertTrue(FileManager.default.fileExists(atPath: urls[1].path))
    }

    func testSymlinkAndHardLinkChangesBlockCleanup() async throws {
        let tree = try TemporaryTree(files: ["Downloads/a.pdf": 512, "Downloads/b.pdf": 512])
        let home = tree.url.resolvingSymlinksInPath()
        let report = try await FileAnalysis.scan(root: home, mode: .duplicates, minimumBytes: 1)
        let files = try XCTUnwrap(report.groups.first).files
        let review = try await FileCleanupReview.prepare(report: report, selected: [files[0].url], home: home)
        try FileManager.default.linkItem(at: files[1].url, to: home.appending(path: "newlink"))
        await refused { _ = try await review.execute(snapshotID: UUID(), explanation: "", mover: TestFileMover(target: home)) }
        let parent = home.appending(path: "Downloads")
        try FileManager.default.moveItem(at: parent, to: home.appending(path: "old"))
        try FileManager.default.createSymbolicLink(at: parent, withDestinationURL: home.appending(path: "old"))
        await refused { _ = try await review.execute(snapshotID: UUID(), explanation: "", mover: TestFileMover(target: home)) }
    }
}
