import Foundation
import XCTest
@testable import SpacePilotCore

final class SpaceInsightsTests: XCTestCase {
    private let home = URL(fileURLWithPath: "/SpacePilotTests", isDirectory: true)
    private let now = Date.now

    func testGoalClampsEstimatesAndKeepsDefaultIndependentOfInput() {
        let gb = SpaceGoal.gigabyte
        let goal = SpaceGoal(total: 500 * gb, available: 85 * gb, candidates: 3 * gb, customGB: 0)
        XCTAssertEqual(goal.target, 100 * gb)
        XCTAssertEqual(goal.deficit, 15 * gb)
        XCTAssertEqual(goal.estimatedDeficit, 12 * gb)
        let custom = SpaceGoal(total: 500 * gb, available: 85 * gb, candidates: 10 * gb, customGB: 90)
        XCTAssertEqual(custom.deficit, 5 * gb)
        XCTAssertEqual(custom.estimatedDeficit, 0)
        XCTAssertEqual(SpaceGoal(total: 500 * gb, available: 130 * gb, candidates: 0, customGB: .max).deficit, 0)
    }

    func testSourcesUseExactBoundariesAndOnlyCountEachIncreaseOnce() throws {
        let project = ApprovedProjectRoot(canonicalRootURL: home.appending(path: "work"))
        let app = ApplicationRecord(name: "Editor", bundleIdentifier: "org.editor", version: nil,
                                    url: home.appending(path: "Editor.app"), executableURL: nil, allocatedSize: 0)
        let history = StorageChangeHistory(entries: [
            entry("work/a", 50), entry("work/b", 25), entry("work-old/c", 11),
            entry("Library/Caches/org.editor/a", 99), entry("Library/Containers/org.editor/b", 10),
            entry("Library/Caches/org.editor.beta/c", 8), entry("work/d", -12),
            entry("work/e", 50, offset: -90_000), entry("work/f", 22, offset: 1)
        ])
        let value = SpaceGrowth(history: history, range: .day, projects: [project],
                                applications: [app], home: home, now: now)
        XCTAssertEqual(value.growthBytes, 203)
        XCTAssertEqual(value.groups.map(\.bytes), [109, 75, 11, 8])
        XCTAssertEqual(value.groups.first?.id, .application("org.editor"))
        XCTAssertEqual(value.groups[1].id, .project(project.canonicalRootURL.path))
        XCTAssertEqual(value.groups[2].id, .folder(home.appending(path: "work-old").path))
        let rules = Set(value.groups.map(\.id))
        XCTAssertEqual(try JSONDecoder().decode(Set<SpaceGrowth.Source>.self,
                                                from: JSONEncoder().encode(rules)), rules)
        let week = SpaceGrowth(history: history, range: .week, projects: [], applications: [], home: home, now: now)
        XCTAssertEqual(week.growthBytes, 253)
        XCTAssertFalse(week.groups.contains { $0.id == .project(project.canonicalRootURL.path) })
    }

    func testOnlyUnambiguousOwnedSnapshotPathsProvideAnAppIdentity() {
        let item = ScannedItem(url: home.appending(path: "data/resource"), logicalSize: 20,
                               allocatedSize: 20, category: .application, risk: .sensitive, explanation: "test")
        let history = StorageChangeHistory(entries: [entry("data/resource", 20)])
        func source(_ ownership: AssociationOwnership) -> SpaceGrowth.Source? {
            let id = UUID()
            let link = ArtifactAssociation(itemID: item.id, applicationID: id, evidence: .knownRule,
                                           confidence: .high, risk: .sensitive, ownership: ownership)
            let app = ApplicationRecord(id: id, name: "Editor", bundleIdentifier: "org.editor", version: nil,
                                        url: home.appending(path: "Editor.app"), executableURL: nil,
                                        allocatedSize: 0, associations: [link])
            return SpaceGrowth(history: history, range: .day, projects: [], applications: [app],
                               items: [item], home: home, now: now).groups.first?.id
        }
        XCTAssertEqual(source(.owned), .application("org.editor"))
        XCTAssertEqual(source(.shared), .folder(home.appending(path: "data").path))
    }

    func testSamplesRespectTimeRangeAndShowIncompleteCoverage() {
        let history = StorageChangeHistory(
            entries: (1...102).map { entry("data/\($0)", 1) },
            observations: [
                .init(observedAt: now, totalCapacity: 100, availableCapacity: 30),
                .init(observedAt: now.addingTimeInterval(-600), totalCapacity: 100, availableCapacity: 40),
                .init(observedAt: now.addingTimeInterval(20), totalCapacity: 100, availableCapacity: 80)
            ],
            coverageGaps: [.init(startedAt: now.addingTimeInterval(-60), reason: "gap")],
            baselineEstablishedAt: now.addingTimeInterval(-900_000)
        )
        let value = SpaceGrowth(history: history, range: .day, projects: [], applications: [], now: now)
        XCTAssertEqual(value.growthBytes, 102)
        XCTAssertEqual(value.availableDelta, -10)
        XCTAssertTrue(value.openGap && value.incomplete)
        XCTAssertEqual(value.sampleCount, 2)
        let single = SpaceGrowth(history: .init(observations: Array(history.observations.prefix(1))),
                                 range: .month, projects: [], applications: [], now: now)
        XCTAssertNil(single.availableDelta)
        XCTAssertTrue(single.incomplete)
    }

    func testParentInvalidationKeepsFileEvidenceAndIdleSamplesAreRateLimited() async throws {
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = try SQLiteIndexStore(url: root.appending(path: "index.sqlite"))
        let tracker = StorageChangeTracker(root: root, store: store)
        let file = root.appending(path: "fixture.bin")
        try Data(repeating: 42, count: 5 * 1_024 * 1_024).write(to: file)
        let reconciler = FileSystemChangeReconciler(root: root, debounceDuration: .seconds(30)) { batch in
            XCTAssertEqual(batch.changedPaths.map(\.path), [root.path])
            XCTAssertEqual(batch.filePaths.count, 2)
            _ = try? await tracker.track(batch)
        }
        await reconciler.submit(.init(changedPaths: [root, file, file], lastEventID: 1,
                                      requiresFullInvalidation: false, createdPaths: [file.path]))
        await reconciler.flushPending()
        let history = try await tracker.sampleCapacity()
        XCTAssertEqual(history.entries.count, 1)
        XCTAssertEqual(history.entries.first?.isAggregated, true)
        XCTAssertEqual(history.entries.first?.url.path, root.path)
        XCTAssertEqual(history.entries.first?.isSafeToClean, false)
        XCTAssertEqual(history.observations.count, 1)
        let later = try await tracker.sampleCapacity(at: .now.addingTimeInterval(901))
        XCTAssertEqual(later.observations.count, 2)
        try FileManager.default.removeItem(at: file)
        let after = try await tracker.track(.init(changedPaths: [file], lastEventID: 2, requiresFullInvalidation: false))
        XCTAssertTrue(after.entries.contains { $0.kind == .deleted })
    }

    func testFirstModificationOnlyEstablishesBaselineThenTracksGrowth() async throws {
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let tracker = StorageChangeTracker(root: root, store: try SQLiteIndexStore(url: root.appending(path: "index.sqlite")))
        let url = root.appending(path: "existing")
        let bytes = Data(repeating: 9, count: 6 * 1_024 * 1_024)
        try bytes.write(to: url)
        let first = try await tracker.track(.init(changedPaths: [url], lastEventID: 3, requiresFullInvalidation: false))
        XCTAssertTrue(first.entries.isEmpty)
        let handle = try FileHandle(forWritingTo: url)
        try handle.seekToEnd()
        try handle.write(contentsOf: bytes)
        try handle.close()
        let next = try await tracker.track(.init(changedPaths: [url], lastEventID: 4, requiresFullInvalidation: false))
        XCTAssertEqual(next.entries.map(\.kind), [.grown])
        XCTAssertEqual(next.entries.first?.confidence, .high)
        XCTAssertGreaterThan(next.entries.first?.beforeBytes ?? 0, 0)
    }

    private func entry(_ relative: String, _ delta: Int64, offset: TimeInterval = 0) -> StorageChangeEntry {
        .init(url: home.appending(path: relative), kind: delta > 0 ? .added : .deleted,
              beforeBytes: max(0, -delta), afterBytes: max(0, delta),
              startedAt: now, observedAt: now.addingTimeInterval(offset))
    }
}
