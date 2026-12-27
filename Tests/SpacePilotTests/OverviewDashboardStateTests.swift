import Foundation
import SpacePilotCore
import XCTest
@testable import SpacePilot

final class OverviewDashboardStateTests: XCTestCase {
    func testGoalDraftStartsFromSavedValueAndDoesNotCommitCancelledEdits() {
        let total: Int64 = 494_380_000_000
        var draft = SpaceGoalDraft(customGB: 123, total: total)
        XCTAssertFalse(draft.automatic)
        XCTAssertEqual(draft.input, "123")
        XCTAssertEqual(draft.value, 123)
        for invalid in ["", " ", "0", "-1", "1.2", "+42", "495", "999999999999999999999999"] {
            draft.input = invalid
            XCTAssertNil(draft.value)
        }
        draft.input = " 494 "
        XCTAssertEqual(draft.value, 494)
        let reopened = SpaceGoalDraft(customGB: 123, total: total)
        XCTAssertNotEqual(reopened.id, draft.id)
        XCTAssertEqual(reopened.value, 123)
        draft.automatic = true
        XCTAssertEqual(draft.value, 0)
        let standard = SpaceGoalDraft(customGB: 0, total: total)
        XCTAssertTrue(standard.automatic)
        XCTAssertEqual(standard.input, "99")
        XCTAssertTrue(SpaceGoalDraft(customGB: 500, total: total).automatic)
    }

    func testOverviewUsesGrowthRankingIncludingIgnoredSourcesAndAllEvents() throws {
        let now = Date.now
        let entries = (0..<105).map { index in
            StorageChangeEntry(url: URL(fileURLWithPath: "/tmp/growth/data-\(index)"),
                               kind: .added, beforeBytes: 0, afterBytes: 10, startedAt: now, observedAt: now)
        }
        let history = StorageChangeHistory(entries: entries)
        let summary = try XCTUnwrap(OverviewDashboardState.weeklySummary(history, now: now))
        XCTAssertEqual(summary.increases.count, 1)
        XCTAssertEqual(summary.increases.first?.bytes, 1050)
        let hidden = try XCTUnwrap(OverviewDashboardState.weeklySummary(
            history, ignored: [.folder("/tmp/growth")], now: now
        ))
        XCTAssertTrue(hidden.increases.isEmpty)
        XCTAssertEqual(summary.addedBytes, hidden.addedBytes)
    }

    func testCapacityStatusUsesAvailableSpaceThresholds() {
        XCTAssertEqual(
            state(totalCapacity: 1_000, availableCapacity: 300).capacityStatus,
            .healthy
        )
        XCTAssertEqual(
            state(totalCapacity: 1_000, availableCapacity: 200).capacityStatus,
            .attention
        )
        XCTAssertEqual(
            state(totalCapacity: 1_000, availableCapacity: 100).capacityStatus,
            .critical
        )
    }

    func testCapacityStatusIsUnknownWithoutVerifiedWholeDiskCapacity() {
        let projection = OverviewProjection(snapshot: ScanSnapshot(
            completedAt: .now,
            volume: nil,
            items: [],
            applications: [],
            aiApplications: [],
            plugins: [],
            skills: [],
            coverage: .complete
        ))

        XCTAssertEqual(
            OverviewDashboardState(
                projection: projection,
                latestCleanup: nil
            ).capacityStatus,
            .unknown
        )
    }

    func testRecentCleanupCountsOnlyMovedItemsAndKeepsVerifiedSpace() throws {
        let completedAt = Date(timeIntervalSince1970: 123)
        let transaction = CleanupTransaction(
            planID: UUID(),
            completedAt: completedAt,
            outcomes: [
                CleanupOutcome(
                    candidateID: UUID(),
                    status: .movedToTrash,
                    resultingURL: URL(fileURLWithPath: "/Trash/cache"),
                    message: "Moved"
                ),
                CleanupOutcome(
                    candidateID: UUID(),
                    status: .skippedChanged,
                    resultingURL: nil,
                    message: "Changed"
                )
            ],
            verifiedFreedBytes: 512
        )

        let summary = try XCTUnwrap(
            state(
                totalCapacity: 1_000,
                availableCapacity: 300,
                latestCleanup: transaction
            ).recentCleanup
        )

        XCTAssertEqual(summary.completedAt, completedAt)
        XCTAssertEqual(summary.summary, .partialFailure)
        XCTAssertEqual(transaction.skippedCount, 1)
        XCTAssertNil(transaction.availableCapacityDelta)
        XCTAssertEqual(summary.movedItemCount, 1)
        XCTAssertEqual(summary.verifiedFreedBytes, 512)
    }

    func testRecentStorageChangesSummarizeSevenDaysAndSafeItems() throws {
        let now = Date(timeIntervalSince1970: 10 * 24 * 60 * 60)
        let safeItem = StorageChangeEntry(
            url: URL(fileURLWithPath: "/Library/Caches/safe"),
            kind: .added,
            beforeBytes: 0,
            afterBytes: 200,
            startedAt: now.addingTimeInterval(-60),
            observedAt: now.addingTimeInterval(-60),
            risk: .safe
        )
        let sensitiveItem = StorageChangeEntry(
            url: URL(fileURLWithPath: "/Documents/data"),
            kind: .grown,
            beforeBytes: 100,
            afterBytes: 400,
            startedAt: now.addingTimeInterval(-120),
            observedAt: now.addingTimeInterval(-120),
            risk: .sensitive
        )
        let oldItem = StorageChangeEntry(
            url: URL(fileURLWithPath: "/old"),
            kind: .deleted,
            beforeBytes: 900,
            afterBytes: 0,
            startedAt: now.addingTimeInterval(-8 * 24 * 60 * 60),
            observedAt: now.addingTimeInterval(-8 * 24 * 60 * 60),
            risk: .safe
        )
        let dashboard = OverviewDashboardState(
            projection: projection(totalCapacity: 1_000, availableCapacity: 300),
            latestCleanup: nil,
            changeHistory: StorageChangeHistory(
                entries: [safeItem, sensitiveItem, oldItem],
                baselineEstablishedAt: now.addingTimeInterval(-9 * 24 * 60 * 60)
            ),
            now: now
        )

        let summary = try XCTUnwrap(dashboard.recentStorageChanges)
        XCTAssertTrue(summary.hasCoverageGap)
        XCTAssertEqual(ByteCount.string(0), "0 KB")
        XCTAssertEqual(summary.addedBytes, 200)
        XCTAssertEqual(summary.grownBytes, 300)
        XCTAssertEqual(summary.releasedBytes, 0)
        XCTAssertEqual(summary.safeToCleanBytes, 200)
    }

    @MainActor
    func testCategorySizeLabelUsesReadableByteUnits() {
        let label = ByteCount.string(25_000_000_000)

        XCTAssertTrue(label.contains("GB"), label)
        XCTAssertFalse(label.uppercased().contains("E"), label)
    }

    func testWeeklyTrendPreservesDeltaEndpointsEvenOnOneDay() throws {
        let start = Calendar.current.startOfDay(for: .now)
        func sample(_ hours: Int, _ bytes: Int64) -> DiskSpaceObservation {
            DiskSpaceObservation(observedAt: start.addingTimeInterval(Double(hours) * 3600),
                                 totalCapacity: 1000, availableCapacity: bytes)
        }
        let history = StorageChangeHistory(observations: [
            sample(3, 200), sample(1, 300), sample(2, 400), sample(-200, 50), sample(12, 500)
        ])
        let today = try XCTUnwrap(OverviewDashboardState.weeklySummary(history, now: start.addingTimeInterval(4 * 3600)))
        XCTAssertEqual(today.samples.map(\.availableCapacity), [300, 200])
        XCTAssertEqual(today.availableCapacityDelta, -100)
        let tomorrow = try XCTUnwrap(OverviewDashboardState.weeklySummary(
            StorageChangeHistory(observations: history.observations + [sample(28, 700)]),
            now: start.addingTimeInterval(30 * 3600)
        ))
        XCTAssertEqual(tomorrow.samples.map(\.availableCapacity), [300, 500, 700])
        XCTAssertEqual(tomorrow.availableCapacityDelta, 400)
    }

    func testTrendUsesLastSampleOfEachDayInsideWindow() {
        let start = Calendar.current.startOfDay(for: .now)
        let samples = [60, 30, -1, 90_000].map { seconds in
            DiskSpaceObservation(observedAt: start.addingTimeInterval(Double(seconds)),
                                 totalCapacity: 1000, availableCapacity: Int64(seconds))
        }
        XCTAssertEqual(OverviewDashboardState.dailySamples(samples, cutoff: start).map(\.id),
                       [samples[0].id, samples[3].id])
    }

    func testDashboardRanksPhysicalSpaceWithFiveEntries() {
        let applications = (1...6).map { i in
            ApplicationRecord(name: "App \(i)", bundleIdentifier: nil, version: nil,
                url: URL(fileURLWithPath: "/Applications/Example\(i).app"), executableURL: nil,
                allocatedSize: Int64(i))
        }
        let snapshot = ScanSnapshot(completedAt: .now, volume: nil, items: [], applications: applications,
                                    aiApplications: [], plugins: [], skills: [], coverage: .complete)
        XCTAssertEqual(AppSnapshotProjection(snapshot: snapshot).largestApplications.map(\.totalAllocatedSize),
                       [6, 5, 4, 3, 2])
    }

    private func state(
        totalCapacity: Int64,
        availableCapacity: Int64,
        latestCleanup: CleanupTransaction? = nil
    ) -> OverviewDashboardState {
        let projection = OverviewProjection(snapshot: ScanSnapshot(
            completedAt: .now,
            volume: VolumeRecord(
                url: URL(fileURLWithPath: "/"),
                name: "Disk",
                totalCapacity: totalCapacity,
                availableCapacity: availableCapacity
            ),
            items: [],
            applications: [],
            aiApplications: [],
            plugins: [],
            skills: [],
            coverage: .complete
        ))
        return OverviewDashboardState(
            projection: projection,
            latestCleanup: latestCleanup
        )
    }

    private func projection(
        totalCapacity: Int64,
        availableCapacity: Int64
    ) -> OverviewProjection {
        OverviewProjection(snapshot: ScanSnapshot(
            completedAt: .now,
            volume: VolumeRecord(
                url: URL(fileURLWithPath: "/"),
                name: "Disk",
                totalCapacity: totalCapacity,
                availableCapacity: availableCapacity
            ),
            items: [],
            applications: [],
            aiApplications: [],
            plugins: [],
            skills: [],
            coverage: .complete
        ))
    }
}
