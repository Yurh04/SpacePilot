import Foundation
import XCTest
@testable import SpacePilotCore

final class WeChatDirectoryIndexTests: XCTestCase {
    private let base = "Data/Documents/xwechat_files/sample"

    func testClassificationUsesOnlyKnownDirectoryRoles() {
        for (path, expected) in [("msg/attach/2026", WeChatCategory.attachments),
                                  ("msg/video", .video), ("msg/file", .files), ("msg/image", .images),
                                  ("msg/voice", .audio), ("db_storage/message", .database),
                                  ("cache/cache1", .cache), ("msg/video-backup", .other),
                                  ("other/cache", .other)] {
            XCTAssertEqual(WeChatCategory.classify(base + "/" + path), expected)
        }
        XCTAssertEqual(WeChatCategory.classify("Data/tmp"), .temporary)
        XCTAssertEqual(WeChatCategory.classify("Data/Library/Caches/image"), .cache)
        XCTAssertEqual(WeChatCategory.classify("Data/Documents/unknown/msg/video"), .other)
    }

    func testDirectoryTotalsRespectLinksAndDoNotFollowSymlinks() async throws {
        let tree = try TemporaryTree(files: [base + "/msg/attach/item.dat": 8192,
                                             base + "/msg/video/clip": 4096, "Data/tmp/.hidden": 48])
        let root = tree.url
        let original = root.appending(path: base + "/msg/attach/item.dat")
        try FileManager.default.linkItem(at: original, to: root.appending(path: "Data/tmp/copy"))
        try FileManager.default.createSymbolicLink(at: root.appending(path: "Data/tmp/loop"), withDestinationURL: root)
        let result = try await ApplicationContainerSizes.measure(root, previous: [:])
        let report = try XCTUnwrap(result.breakdown)
        XCTAssertEqual(result.size.logical, 8192 + 4096 + 48)
        XCTAssertEqual(result.size, try FileSystemApplicationArtifactSizeResolver.calculateSizes(of: root))
        XCTAssertEqual(report.total, result.size.allocated)
        XCTAssertEqual(report.allocated[.attachments], 8192)
        XCTAssertEqual(report.allocated[.video], 4096)
        XCTAssertEqual(report.reusedDirectories, 0)
    }

    func testLiveEventsInvalidateEditedAddedAndRemovedFiles() async throws {
        let tree = try TemporaryTree(files: [base + "/msg/attach/item": 4096, base + "/cache/unchanged": 512])
        let root = tree.url.resolvingSymlinksInPath()
        let index = WeChatDirectoryIndex()
        let first = try await index.measure(root)
        // FSEvents may deliver fixture creation after subscription or coalesce
        // a subsequent edit. Require convergence within a bounded interval.
        func settled(_ matches: (ContainerMeasurement) -> Bool) async throws -> ContainerMeasurement {
            let deadline = ContinuousClock.now + .seconds(5)
            var result = try await index.measure(root)
            while !matches(result), ContinuousClock.now < deadline {
                try await Task.sleep(for: .milliseconds(100))
                result = try await index.measure(root)
            }
            return result
        }
        let warm = try await settled { ($0.breakdown?.reusedDirectories ?? 0) > 0 }
        XCTAssertEqual(first.size, warm.size)
        XCTAssertGreaterThan(try XCTUnwrap(warm.breakdown).reusedDirectories, 0)
        let folder = root.appending(path: base + "/msg/attach")
        let file = folder.appending(path: "item")
        try Data(repeating: 1, count: 16384).write(to: file)
        let edited = try await settled { $0.size.logical == 16384 + 512 }
        XCTAssertEqual(edited.size.logical, 16384 + 512)
        try FileManager.default.removeItem(at: file)
        try Data(repeating: 1, count: 1024).write(to: folder.appending(path: "new"))
        let changed = try await settled { $0.size.logical == 1024 + 512 }
        XCTAssertEqual(changed.size.logical, 1024 + 512)
        XCTAssertEqual(changed.size, try FileSystemApplicationArtifactSizeResolver.calculateSizes(of: root))
        let rebuilt = try await index.measure(root, rebuild: true)
        XCTAssertEqual(rebuilt.breakdown?.reusedDirectories, 0)
        XCTAssertEqual(changed.size, rebuilt.size)
        XCTAssertEqual(changed.breakdown?.allocated, rebuilt.breakdown?.allocated)
    }

    func testDirectoryReplacementAndDroppedEventsDiscardStaleDescendants() async throws {
        let tree = try TemporaryTree(files: ["Data/a/nested/item": 1024, "Data/b/item": 4096])
        let root = tree.url
        let first = try await ApplicationContainerSizes.measure(root, previous: [:])
        var entries = first.directories
        let parent = root.appending(path: "Data/a")
        let nested = parent.appending(path: "nested/item")
        try FileManager.default.removeItem(at: parent)
        try FileManager.default.createDirectory(at: nested.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(repeating: 0, count: 32).write(to: nested)
        var changes = WeChatDirectoryIndex.Changes()
        changes.add(FileSystemChangeBatch(changedPaths: [parent, nested], lastEventID: 1, requiresFullInvalidation: false))
        changes.invalidate(&entries, root: root.path)
        let updated = try await ApplicationContainerSizes.measure(root, previous: entries)
        XCTAssertEqual(updated.size.logical, 4096 + 32)
        XCTAssertEqual(updated.breakdown?.reusedDirectories, 2)
        changes.add(FileSystemChangeBatch(changedPaths: [], lastEventID: 2, requiresFullInvalidation: true))
        changes.invalidate(&entries, root: root.path)
        XCTAssertTrue(entries.isEmpty)
    }
}
