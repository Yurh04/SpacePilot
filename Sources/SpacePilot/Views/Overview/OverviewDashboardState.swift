import Foundation
import SpacePilotCore

struct OverviewDashboardState: Equatable, Sendable {
    enum CapacityStatus: Equatable {
        case unknown
        case healthy
        case attention
        case critical
    }

    struct RecentCleanup: Equatable {
        let completedAt: Date
        let summary: CleanupSummary
        let movedItemCount: Int
        let verifiedFreedBytes: Int64?
    }

    struct RecentStorageChanges: Equatable {
        let increases: [SpaceGrowth.Group]
        let samples: [DiskSpaceObservation]
        let addedBytes: Int64
        let grownBytes: Int64
        let releasedBytes: Int64
        let safeToCleanBytes: Int64
        let availableCapacityDelta: Int64?
        let hasCoverageGap: Bool
    }

    static func dailySamples(_ observations: [DiskSpaceObservation], cutoff: Date) -> [DiskSpaceObservation] {
        let calendar = Calendar.current
        var latest: [Date: DiskSpaceObservation] = [:]
        for sample in observations where sample.observedAt >= cutoff {
            let day = calendar.startOfDay(for: sample.observedAt)
            if let current = latest[day], current.observedAt >= sample.observedAt { continue }
            latest[day] = sample
        }
        return latest.values.sorted { $0.observedAt < $1.observedAt }
    }

    // The delta is measured from the first observation, not the end of day one.
    private static func trendSamples(_ samples: [DiskSpaceObservation]) -> [DiskSpaceObservation] {
        guard let first = samples.first else { return [] }
        var daily = dailySamples(samples, cutoff: first.observedAt)
        if daily.first?.id != first.id { daily.insert(first, at: 0) }
        return daily
    }

    let capacityStatus: CapacityStatus
    let recentCleanup: RecentCleanup?
    let recentStorageChanges: RecentStorageChanges?

    init(
        projection: OverviewProjection,
        latestCleanup: CleanupTransaction?,
        changeHistory: StorageChangeHistory = StorageChangeHistory(),
        now: Date = .now
    ) {
        if projection.hasWholeDiskCapacity,
           projection.totalCapacityBytes > 0 {
            let availableFraction = Double(projection.availableBytes)
                / Double(projection.totalCapacityBytes)
            if availableFraction <= 0.1 {
                capacityStatus = .critical
            } else if availableFraction <= 0.2 {
                capacityStatus = .attention
            } else {
                capacityStatus = .healthy
            }
        } else {
            capacityStatus = .unknown
        }

        recentCleanup = latestCleanup.map { transaction in
            RecentCleanup(
                completedAt: transaction.completedAt,
                summary: transaction.summary,
                movedItemCount: transaction.outcomes.filter {
                    $0.status == .movedToTrash
                }.count,
                verifiedFreedBytes: transaction.verifiedFreedBytes
            )
        }

        recentStorageChanges = Self.weeklySummary(changeHistory, now: now)
    }

    static func weeklySummary(
        _ changeHistory: StorageChangeHistory, snapshot: ScanSnapshot? = nil,
        projects: [ApprovedProjectRoot] = [], ignored: Set<SpaceGrowth.Source> = [], now: Date = .now
    ) -> RecentStorageChanges? {
        if changeHistory.baselineEstablishedAt != nil || !changeHistory.entries.isEmpty || !changeHistory.observations.isEmpty {
            let allChanges = StorageChangeProjection(
                history: changeHistory,
                timeRange: .week,
                kindFilter: .all,
                now: now
            )
            let cutoff = StorageChangeTimeRange.week.cutoff(relativeTo: now)
            let safeToCleanBytes = changeHistory.entries.lazy
                .filter { $0.observedAt >= cutoff && $0.observedAt <= now && $0.isSafeToClean }
                .reduce(Int64(0)) { $0 + $1.afterBytes }
            let growth = SpaceGrowth(history: changeHistory, range: .week, projects: projects,
                                     applications: snapshot?.applications ?? [], items: snapshot?.items ?? [], now: now)
            return RecentStorageChanges(
                increases: Array(growth.groups.lazy.filter { !ignored.contains($0.id) }.prefix(3)),
                samples: Self.trendSamples(allChanges.capacitySamples),
                addedBytes: allChanges.addedBytes,
                grownBytes: allChanges.grownBytes,
                releasedBytes: allChanges.releasedBytes,
                safeToCleanBytes: safeToCleanBytes,
                availableCapacityDelta: allChanges.availableCapacityDelta,
                hasCoverageGap: allChanges.hasIncompleteRecords
            )
        } else {
            return nil
        }
    }
}
