import Charts
import SpacePilotCore
import SwiftUI

struct OverviewView: View {
    let snapshot: AppSnapshotProjection?
    let scannedAt: Date?
    let latestCleanup: CleanupTransaction?
    let changeHistory: StorageChangeHistory
    let scanSnapshot: ScanSnapshot?
    let projects: [ApprovedProjectRoot]
    @AppStorage("ignoredGrowthSources") private var ruleData = Data()

    private struct SummaryRequest: Equatable {
        let history: StorageChangeHistory
        let snapshotID: UUID?
        let projects: [ApprovedProjectRoot]
        let rules: Data
    }

    let startScan: () -> Void
    let openCleanupCenter: () -> Void
    let openStorage: () -> Void
    let openGrowth: () -> Void
    let openRecentChanges: () -> Void
    let openInstallers: () -> Void
    let openApplications: () -> Void
    let openApplication: (UUID) -> Void
    let openHistory: () -> Void
    let openDiskAccessSettings: () -> Void
    @State private var weeklySummary: OverviewDashboardState.RecentStorageChanges?
    @State private var showCoverage = false
    @State private var showingFiles = false

    var body: some View {
        Group {
            if let snapshot {
                dashboard(snapshot)
            } else if scannedAt != nil {
                ProgressView(L10n.preparingSummary())
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ContentUnavailableView {
                    Label(L10n.text(.overviewAnalyzeMac), systemImage: "internaldrive")
                } description: {
                    Text(verbatim: L10n.text(.overviewWorksLocally))
                } actions: {
                    Button(L10n.text(.overviewStartScan), action: startScan)
                        .buttonStyle(.borderedProminent)
                }
            }
        }
        .navigationTitle(L10n.overview())
        .task(id: SummaryRequest(history: changeHistory, snapshotID: scanSnapshot?.id,
                                 projects: projects, rules: ruleData)) {
            let history = changeHistory
            let snapshot = scanSnapshot
            let roots = projects
            let rules = ruleData
            let summary = await Task.detached(priority: .userInitiated) {
                let hidden = (try? JSONDecoder().decode(Set<SpaceGrowth.Source>.self, from: rules)) ?? []
                return OverviewDashboardState.weeklySummary(history, snapshot: snapshot, projects: roots, ignored: hidden)
            }.value
            guard !Task.isCancelled else { return }
            weeklySummary = summary
        }
    }

    private func dashboard(_ snapshot: AppSnapshotProjection) -> some View {
        let state = OverviewDashboardState(
            projection: snapshot.overview, latestCleanup: latestCleanup
        )
        return GeometryReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    capacity(snapshot, state: state)
                    cleanupAction(snapshot.safeCleanup)
                    let columns = proxy.size.width >= 820
                        ? AnyLayout(HStackLayout(alignment: .top, spacing: 16))
                        : AnyLayout(VStackLayout(alignment: .leading, spacing: 16))
                    columns {
                        ranking(snapshot)
                        recentChangesSummary(weeklySummary)
                    }
                    if let recentCleanup = state.recentCleanup {
                        ViewThatFits(in: .horizontal) {
                            cleanupStrip(recentCleanup)
                            recentCleanupSummary(recentCleanup)
                        }
                    }
                }
                .padding(.horizontal, 22)
                .padding(.vertical, 12)
                .frame(maxWidth: 1240)
                .frame(maxWidth: .infinity)
            }
        }
    }

    private func capacity(_ snapshot: AppSnapshotProjection, state: OverviewDashboardState) -> some View {
        let projection = snapshot.overview
        let status = state.capacityStatus
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label(L10n.text(.storageInternalDisk), systemImage: "internaldrive.fill")
                    .font(.headline)
                Spacer()
                if let scannedAt {
                    Text("\(L10n.text(.lastScan))  \(scannedAt.formatted(date: .abbreviated, time: .shortened))")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            if projection.hasWholeDiskCapacity {
                let fraction = Double(projection.availableBytes) / Double(projection.totalCapacityBytes)
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(ByteCount.string(projection.availableBytes))
                        .font(.system(size: 32, weight: .semibold, design: .rounded))
                        .monospacedDigit().contentTransition(.numericText())
                    Text("\(L10n.text(.storageAvailable)) · \(fraction.formatted(.percent.precision(.fractionLength(1))))")
                        .foregroundStyle(.secondary)
                    Spacer()
                    Label(status.title, systemImage: status.icon)
                        .font(.callout.weight(.medium)).foregroundStyle(status.tint)
                        .help(L10n.text(.healthyThreshold))
                }
                StorageCapacityHeader(projection: snapshot.storage, dashboard: true, openApplications: openApplications)
                Divider()
                SpaceGoalRow(total: projection.totalCapacityBytes, available: projection.availableBytes,
                             candidates: snapshot.safeCleanup.totalBytes, openStorage: openStorage)
            } else {
                Label(L10n.text(.overviewDiskCapacityUnavailableDescription), systemImage: status.icon)
            }
            if !projection.coverage.isComplete {
                Divider()
                HStack(spacing: 8) {
                    Image(systemName: "lock.trianglebadge.exclamationmark").foregroundStyle(.orange)
                    Text(L10n.text(.overviewLimitedCoverage)).fontWeight(.medium)
                    Button(L10n.inaccessibleFolderCount(projection.coverage.deniedPaths.count)) {
                        showCoverage = true
                    }
                    .buttonStyle(.link)
                    .popover(isPresented: $showCoverage) {
                        VStack(alignment: .leading, spacing: 10) {
                            Text(L10n.text(.coverageDetails)).font(.headline)
                            Text(L10n.text(.overviewLimitedCoverageDescription)).foregroundStyle(.secondary)
                            List(projection.coverage.deniedPaths, id: \.self) { url in
                                Text(verbatim: (url.path as NSString).abbreviatingWithTildeInPath)
                                    .lineLimit(1).truncationMode(.middle).help(url.path)
                            }
                        }
                        .frame(width: 440, height: 310).padding()
                    }
                    Spacer()
                    Button(L10n.text(.settingsOpenDiskAccess), action: openDiskAccessSettings)
                        .controlSize(.small)
                }
                .font(.callout)
            }
        }
        .panel()
    }

    private func cleanupAction(_ cleanup: SafeCleanupProjection) -> some View {
        HStack(spacing: 14) {
            Image(systemName: "sparkles").font(.title).foregroundStyle(.tint)
            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text(L10n.text(.overviewSafeRecommendations)).font(.headline)
                    Text(ByteCount.string(cleanup.totalBytes)).font(.title2.bold()).foregroundStyle(.tint)
                }
                Text("\(L10n.itemCount(cleanup.items.count))  ·  \(L10n.text(.cleanupFootprint))")
                    .font(.callout).foregroundStyle(.secondary)
            }
            Spacer()
            Button(L10n.text(.reviewCount), action: openCleanupCenter)
                .buttonStyle(.borderedProminent).controlSize(.large)
        }
        .padding(.horizontal, 18).padding(.vertical, 14)
        .background(Color.accentColor.opacity(0.08), in: RoundedRectangle(cornerRadius: 14))
    }

    private func ranking(_ snapshot: AppSnapshotProjection) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Picker(L10n.text(.overviewSpaceDetails), selection: $showingFiles) {
                    Text(L10n.text(.topApps)).tag(false)
                    Text(L10n.text(.topFiles)).tag(true)
                }
                .pickerStyle(.segmented).labelsHidden().frame(maxWidth: 260)
                Spacer()
                Button(action: openInstallers) {
                    Label(L10n.text(.overviewViewInstallers), systemImage: "shippingbox.and.arrow.backward.fill")
                }
                .buttonStyle(.link)
            }
            if showingFiles {
                ForEach(snapshot.storage.largestItems.prefix(5)) { item in
                    rankRow(item.url, title: item.url.lastPathComponent, bytes: item.allocatedSize,
                            peak: snapshot.storage.largestItems.first?.allocatedSize) {
                        FinderReveal.reveal(item.url)
                    }
                    .help(L10n.text(.revealFinder))
                }
            } else {
                ForEach(snapshot.largestApplications) { app in
                    rankRow(app.application.url, title: app.application.name, bytes: app.totalAllocatedSize,
                            peak: snapshot.largestApplications.first?.totalAllocatedSize) {
                        openApplication(app.id)
                    }
                }
            }
            if showingFiles ? snapshot.storage.largestItems.isEmpty : snapshot.largestApplications.isEmpty {
                Text(L10n.noData()).foregroundStyle(.secondary)
            }
            Divider()
            Button(showingFiles ? L10n.text(.overviewViewLargestItems) : L10n.text(.overviewViewApplications),
                   action: showingFiles ? openStorage : openApplications).buttonStyle(.link)
        }
        .panel()
    }

    private func rankRow(_ url: URL, title: String, bytes: Int64, peak: Int64?,
                         action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                FileSystemItemIcon(url: url, size: 30)
                VStack(spacing: 4) {
                    HStack {
                        Text(verbatim: title).lineLimit(1).truncationMode(.middle)
                        Spacer()
                        Text(ByteCount.string(bytes)).monospacedDigit().fixedSize()
                    }
                    ProgressView(value: Double(bytes), total: Double(max(peak ?? bytes, 1)))
                        .controlSize(.small).accessibilityHidden(true)
                }
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .interactiveHover(cornerRadius: 7)
        .padding(.horizontal, -6)
        .padding(.vertical, -4)
        .accessibilityLabel("\(title), \(ByteCount.string(bytes))")
    }

    private func recentChangesSummary(_ changes: OverviewDashboardState.RecentStorageChanges?) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label(L10n.text(.overviewRecentChangesSummary), systemImage: "clock.arrow.circlepath")
                    .font(.headline)
                Spacer()
                Button(L10n.text(.growthSources), action: openGrowth)
                Button(L10n.text(.overviewViewRecentChanges), action: openRecentChanges).buttonStyle(.link)
            }
            if let changes {
                if changes.hasCoverageGap {
                    Label(L10n.text(.incomplete), systemImage: "exclamationmark.triangle")
                        .font(.callout).foregroundStyle(.secondary)
                        .help(L10n.text(.storageChangesCoverageGap))
                }
                if let delta = changes.availableCapacityDelta {
                    HStack {
                        Text(L10n.text(.storageChangesDiskDelta)).foregroundStyle(.secondary)
                        Spacer()
                        Text((delta > 0 ? "+" : "") + ByteCount.string(delta))
                            .font(.headline).monospacedDigit()
                    }
                }
                if changes.samples.count > 1 {
                    Chart(changes.samples) { sample in
                        PointMark(x: .value(L10n.text(.storageChangesTime), sample.observedAt),
                                  y: .value(L10n.text(.storageAvailable), sample.availableCapacity))
                            .symbolSize(26)
                            .accessibilityLabel(sample.observedAt.formatted(date: .abbreviated, time: .shortened))
                            .accessibilityValue(ByteCount.string(sample.availableCapacity))
                        if !changes.hasCoverageGap {
                            LineMark(x: .value(L10n.text(.storageChangesTime), sample.observedAt),
                                     y: .value(L10n.text(.storageAvailable), sample.availableCapacity))
                        }
                    }
                    .chartYScale(domain: .automatic(includesZero: false))
                    .chartXScale(range: .plotDimension(startPadding: 6, endPadding: 6))
                    .chartYAxis(.hidden)
                    .chartXAxis(.hidden)
                    .frame(height: 42)
                    .accessibilityLabel(L10n.text(.storageAvailable))
                    if let first = changes.samples.first, let last = changes.samples.last {
                        HStack {
                            sampleCaption(first)
                            Spacer()
                            sampleCaption(last)
                        }
                        .font(.caption).foregroundStyle(.secondary)
                    }
                }
                if !changes.hasCoverageGap || changes.grownBytes > 0 || changes.addedBytes > 0 || changes.releasedBytes > 0 {
                    HStack(spacing: 0) {
                        recentChangeMetric(L10n.text(.overviewRecentAdded), changes.addedBytes, changes.hasCoverageGap)
                        recentChangeMetric(L10n.text(.overviewRecentGrown), changes.grownBytes, changes.hasCoverageGap)
                        recentChangeMetric(L10n.text(.storageChangesDeleted), changes.releasedBytes, changes.hasCoverageGap)
                    }
                }
                if !changes.increases.isEmpty {
                    Text(L10n.text(.growth)).font(.caption).foregroundStyle(.secondary)
                    ForEach(changes.increases) { group in
                        HStack {
                            Text(verbatim: group.title).lineLimit(1).truncationMode(.middle).help(group.id.key)
                            Spacer()
                            Text("+" + ByteCount.string(group.bytes)).monospacedDigit().fixedSize()
                        }
                    }
                }
            } else {
                Text(L10n.text(.storageChangesWaitingBaseline)).foregroundStyle(.secondary)
            }
        }
        .panel()
    }

    private func sampleCaption(_ sample: DiskSpaceObservation) -> some View {
        let date = sample.observedAt.formatted(.dateTime.month(.twoDigits).day(.twoDigits).hour().minute())
        return Text("\(date) · \(ByteCount.string(sample.availableCapacity))")
            .monospacedDigit()
            .help(sample.observedAt.formatted(date: .abbreviated, time: .shortened))
    }

    private func recentChangeMetric(_ title: String, _ bytes: Int64, _ incomplete: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(incomplete && bytes == 0 ? "—" : ByteCount.string(bytes)).monospacedDigit()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func cleanupStrip(_ cleanup: OverviewDashboardState.RecentCleanup) -> some View {
        HStack(spacing: 16) {
            Label(L10n.text(.overviewRecentCleanup), systemImage: "clock.badge.checkmark").font(.headline)
            Text(cleanup.completedAt.formatted(date: .abbreviated, time: .shortened))
                .foregroundStyle(.secondary)
            Spacer(minLength: 0)
            CleanupStatusLabel(summary: cleanup.summary)
            Text(L10n.movedCount(cleanup.movedItemCount))
            if let bytes = cleanup.verifiedFreedBytes {
                Text(L10n.verifiedSpace(ByteCount.string(bytes)))
            }
            if let latestCleanup {
                Text("\(L10n.text(.netChange))  \(latestCleanup.capacityChangeLabel)")
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            Button(L10n.text(.overviewViewHistory), action: openHistory).buttonStyle(.link)
        }
        .monospacedDigit()
        .panel()
    }

    private func recentCleanupSummary(_ cleanup: OverviewDashboardState.RecentCleanup) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label(L10n.text(.overviewRecentCleanup), systemImage: "clock.badge.checkmark").font(.headline)
                Spacer()
                Button(L10n.text(.overviewViewHistory), action: openHistory).buttonStyle(.link)
            }
            HStack {
                CleanupStatusLabel(summary: cleanup.summary)
                Spacer()
                Text(cleanup.completedAt.formatted(date: .abbreviated, time: .shortened))
                    .font(.caption).foregroundStyle(.secondary)
            }
            HStack {
                Text(L10n.movedCount(cleanup.movedItemCount))
                Spacer()
                if let bytes = cleanup.verifiedFreedBytes {
                    Text(L10n.verifiedSpace(ByteCount.string(bytes))).monospacedDigit()
                }
            }
            if let latestCleanup {
                HStack {
                    Text(L10n.text(.netChange))
                    Spacer()
                    Text(latestCleanup.capacityChangeLabel)
                }
                    .font(.callout).foregroundStyle(.secondary)
            }
        }
        .panel()
    }
}

private extension View {
    func panel() -> some View {
        frame(maxWidth: .infinity, alignment: .leading)
            .padding(18)
            .background(.background.secondary, in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(.separator.opacity(0.35)))
    }
}

private extension OverviewDashboardState.CapacityStatus {
    var title: String {
        switch self {
        case .unknown: L10n.text(.overviewStatusUnknown)
        case .healthy: L10n.text(.overviewStatusHealthy)
        case .attention: L10n.text(.overviewStatusAttention)
        case .critical: L10n.text(.overviewStatusCritical)
        }
    }

    var icon: String {
        switch self {
        case .unknown: "questionmark.circle.fill"
        case .healthy: "checkmark.circle.fill"
        case .attention: "exclamationmark.triangle.fill"
        case .critical: "exclamationmark.octagon.fill"
        }
    }

    var tint: Color {
        switch self {
        case .unknown: .secondary
        case .healthy: .green
        case .attention: .orange
        case .critical: .red
        }
    }
}
