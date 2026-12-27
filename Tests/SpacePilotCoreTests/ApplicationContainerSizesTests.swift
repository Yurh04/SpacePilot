import Foundation
import XCTest
@testable import SpacePilotCore

final class ApplicationContainerSizesTests: XCTestCase {
    private let home = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    private var root: URL { home.appending(path: "Library/Containers/com.example.test") }

    override func tearDownWithError() throws {
        if FileManager.default.fileExists(atPath: home.path) {
            try FileManager.default.removeItem(at: home)
        }
    }

    func testCacheMissDefersContainersButStillReadsOtherCandidates() async throws {
        let sizes = ApplicationContainerSizes(homeDirectory: home, stats: nil, policy: .cachedOnly)
        for path in [root, home.appending(path: "Library/Group Containers/example/Data")] {
            do {
                _ = try await sizes.sizes(of: path)
                XCTFail("Automatic analysis should not open a protected path")
            } catch let issue as ContainerReadIssue {
                XCTAssertEqual(issue, .needsRefresh)
            }
        }
        let ordinary = home.appending(path: "Library/ContainersBackup")
        try FileManager.default.createDirectory(at: ordinary, withIntermediateDirectories: true)
        try Data([1, 2]).write(to: ordinary.appending(path: "data"))
        let size = try await sizes.sizes(of: ordinary)
        XCTAssertEqual(size.logical, 2)
    }

    func testRefreshBypassesOnlyContainerStatistics() async throws {
        let cached = ApplicationContainerSizes(homeDirectory: home, stats: Stats(), policy: .cachedOnly)
        let refresh = ApplicationContainerSizes(homeDirectory: home, stats: Stats(), policy: .refresh)
        let old = try await cached.cachedDirectoryStat(at: root)
        let fresh = try await refresh.cachedDirectoryStat(at: root)
        let unrelated = try await refresh.cachedDirectoryStat(at: home.appending(path: "Library/Caches/example"))
        XCTAssertEqual(old?.totalLogicalSize, 42)
        XCTAssertNil(fresh)
        XCTAssertEqual(unrelated, old)
        let stale = ApplicationContainerSizes(homeDirectory: home, stats: Stats(dirty: true), policy: .cachedOnly)
        let invalid = try await stale.cachedDirectoryStat(at: root)
        XCTAssertNil(invalid)
    }

    func testBatchesIncludeHiddenFilesAndDeduplicateLinksAcrossSubtrees() async throws {
        let manager = FileManager.default
        let sizes = ApplicationContainerSizes(homeDirectory: home, stats: nil, policy: .refresh)
        try manager.createDirectory(at: root, withIntermediateDirectories: true)
        let original = home.appending(path: "outside")
        try Data(repeating: 5, count: 16384).write(to: original)
        for index in 0..<65 {
            let folder = root.appending(path: "Data/目录-\(index)/cache.bundle")
            try manager.createDirectory(at: folder, withIntermediateDirectories: true)
            try manager.linkItem(at: original, to: folder.appending(path: "copy"))
            try Data([0, 1, 2]).write(to: folder.appending(path: ".hidden"))
        }
        try manager.createSymbolicLink(at: root.appending(path: "cycle"), withDestinationURL: home)
        try manager.createSymbolicLink(at: root.appending(path: "link"), withDestinationURL: original)
        let expected = try FileSystemApplicationArtifactSizeResolver.calculateSizes(of: root)
        let result = try await sizes.sizes(of: root)
        XCTAssertEqual(result.logical, 16384 + 65 * 3)
        XCTAssertEqual(result, expected)
    }

    func testMissingContainerDoesNotBecomeZeroAndCancellationIsPropagated() async throws {
        let sizes = ApplicationContainerSizes(homeDirectory: home, stats: nil, policy: .refresh)
        do {
            _ = try await sizes.sizes(of: root)
            XCTFail("A failed read cannot be saved as zero")
        } catch let issue as ContainerReadIssue {
            XCTAssertEqual(issue, .inaccessible)
        }
        let url = root
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await sizes.sizes(of: url)
        }
        do {
            _ = try await task.value
            XCTFail("Expected cancellation")
        } catch is CancellationError {}
    }

    private struct Stats: DirectoryStatProviding {
        var dirty = false
        func cachedDirectoryStat(at url: URL) async throws -> DirectoryStat? {
            DirectoryStat(resourceID: "example", totalLogicalSize: 42, totalAllocatedSize: 4096,
                          indexedAt: .distantPast, isDirty: dirty)
        }
    }
}
