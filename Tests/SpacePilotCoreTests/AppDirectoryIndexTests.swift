import Foundation
import XCTest
@testable import SpacePilotCore

final class AppDirectoryIndexTests: XCTestCase {
    private let base = "Data/Documents/xwechat_files/sample"

    func testClassificationUsesOnlyKnownDirectoryRoles() {
        for (path, expected) in [("msg/attach/2026", AppDataCategory.attachments),
                                  ("msg/video", .video), ("msg/file", .files), ("msg/image", .images),
                                  ("msg/voice", .audio), ("db_storage/message", .database),
                                  ("cache/cache1", .cache), ("msg/video-backup", .other),
                                  ("other/cache", .other)] {
            XCTAssertEqual(AppDataCategory.classify(base + "/" + path), expected)
        }
        XCTAssertEqual(AppDataCategory.classify("Data/tmp"), .temporary)
        XCTAssertEqual(AppDataCategory.classify("Data/Library/Caches/image"), .cache)
        XCTAssertEqual(AppDataCategory.classify("Data/Documents/unknown/msg/video"), .other)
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
        let index = AppDirectoryIndex()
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
        var changes = AppDirectoryIndex.Changes()
        changes.add(FileSystemChangeBatch(changedPaths: [parent, nested], lastEventID: 1, requiresFullInvalidation: false))
        changes.invalidate(&entries, root: root.path)
        let updated = try await ApplicationContainerSizes.measure(root, previous: entries)
        XCTAssertEqual(updated.size.logical, 4096 + 32)
        XCTAssertEqual(updated.breakdown?.reusedDirectories, 2)
        changes.add(FileSystemChangeBatch(changedPaths: [], lastEventID: 2, requiresFullInvalidation: true))
        changes.invalidate(&entries, root: root.path)
        XCTAssertTrue(entries.isEmpty)
    }

    func testProfilesMatchOnlySupportedRootsAndKnownRoles() async throws {
        XCTAssertNil(AppDataProfile(bundleID: "com.google.Chrome.beta"))
        XCTAssertNil(AppDataProfile(bundleID: "com.tencent.qq.helper"))
        for (profile, path, category) in [
            (AppDataProfile.qq, "Data/Library/Application Support/QQ/123/FileRecv", AppDataCategory.files),
            (.telegram, "Data/Library/Caches/test", .cache),
            (.feishu, "Data/Library/Application Support/LarkShell/CodeCache", .cache),
            (.feishu, "Data/Library/Application Support/LarkShell/aha/users/local/profile_explorer/Service Worker/CacheStorage", .siteData),
            (.feishu, "Data/Library/Application Support/LarkShell/sdk_storage/log/xlog", .logs),
            (.chrome, "Default/IndexedDB/example", .siteData),
            (.chrome, "Profile 1/Extensions/package", .extensions),
            (.chrome, "Default/Code Cache/js", .cache),
            (.chrome, "NotDefault/Extensions/package", .other),
            (.telegram, "Data/Documents/xwechat_files/account/msg/video", .other)
        ] {
            let home = try TemporaryTree(files: [profile.relativeRoot + "/" + path + "/item": 8192])
            let root = home.url.resolvingSymlinksInPath().appending(path: profile.relativeRoot)
            let read = AppDataRead(index: AppDirectoryIndex(), profile: profile)
            let sizes = ApplicationContainerSizes(homeDirectory: home.url.resolvingSymlinksInPath(), stats: nil,
                                                 policy: .refresh, dataRead: read)
            let size = try await sizes.sizes(of: root)
            let report = await read.breakdown
            XCTAssertEqual(report?.allocated[category], size.allocated)
            XCTAssertEqual(report?.folders[category]?.first?.id, path)
        }
    }

    func testRestartReplaysOfflineEditsAndFallsBackForBrokenCheckpoint() async throws {
        let home = try TemporaryTree(files: ["root/Data/tmp/a/private-name": 8192, "root/Data/tmp/b/other": 4096])
        let root = home.url.resolvingSymlinksInPath().appending(path: "root")
        let cache = root.deletingLastPathComponent().appending(path: "stats")
        let file = root.appending(path: "Data/tmp/a/private-name")
        let first = try await AppDirectoryIndex(cacheDirectory: cache).measure(root)
        let url = try XCTUnwrap(FileManager.default.contentsOfDirectory(at: cache, includingPropertiesForKeys: nil).first)
        XCTAssertNil(try Data(contentsOf: url).range(of: Data("private-name".utf8)))
        try Data(repeating: 1, count: 32768).write(to: file)
        let index = AppDirectoryIndex(cacheDirectory: cache)
        let edited = try await index.measure(root)
        XCTAssertEqual(edited.size.logical, 32768 + 4096)
        XCTAssertEqual(edited.breakdown?.changes[.temporary]?.first?.change, edited.size.allocated - first.size.allocated)
        let restarted = try await AppDirectoryIndex(cacheDirectory: cache).measure(root)
        XCTAssertEqual(restarted.size, edited.size)
        XCTAssertGreaterThan(try XCTUnwrap(restarted.breakdown).reusedDirectories, 0)
        XCTAssertTrue(restarted.breakdown?.hasComparison == true)
        try Data([0]).write(to: url)
        let fallback = try await AppDirectoryIndex(cacheDirectory: cache).measure(root)
        XCTAssertEqual(fallback.breakdown?.reusedDirectories, 0)
        XCTAssertFalse(try XCTUnwrap(fallback.breakdown).hasComparison)
        XCTAssertEqual(fallback.size, edited.size)
    }

    func testRankingsAreBoundedAndRemovedDirectoriesRemainInChanges() async throws {
        var files = [String: Int]()
        for i in 1...35 { files["Data/tmp/dir-\(i)/item"] = i * 4096 }
        let home = try TemporaryTree(files: files)
        let first = try await ApplicationContainerSizes.measure(home.url, previous: [:])
        let rows = try XCTUnwrap(first.breakdown?.folders[.temporary])
        XCTAssertEqual(rows.count, 30)
        XCTAssertEqual(rows.first?.id, "Data/tmp/dir-35")
        try FileManager.default.removeItem(at: home.url.appending(path: "Data/tmp"))
        let next = try await ApplicationContainerSizes.measure(home.url, previous: [:], comparison: first.usage)
        XCTAssertEqual(next.breakdown?.changes[.temporary]?.first?.change, -(35 * 4096))
        XCTAssertEqual(next.size.logical, 0)
    }
}
