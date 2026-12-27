import Foundation
import XCTest

final class OverviewChartArchitectureTests: XCTestCase {
    func testOverviewSharesCapacityBarWithStorageAndHasOneActionForCleanup() throws {
        let source = try source(at: "Sources/SpacePilot/Views/Overview/OverviewView.swift")
        XCTAssertTrue(source.contains("if projection.hasWholeDiskCapacity"))
        XCTAssertTrue(source.contains("overviewDiskCapacityUnavailableDescription"))
        XCTAssertTrue(source.contains("StorageCapacityHeader(projection: snapshot.storage, dashboard: true, openApplications: openApplications)"))
        XCTAssertFalse(source.contains("DiskCapacityChart("))
        XCTAssertTrue(source.contains("cleanupAction(snapshot.safeCleanup)"))
        XCTAssertTrue(source.contains("action: openCleanupCenter"))
        XCTAssertFalse(source.contains("selectedItemIDs"))
    }

    func testCoverageWarningKeepsDetailsAndRecoveryTogether() throws {
        let source = try source(at: "Sources/SpacePilot/Views/Overview/OverviewView.swift")
        XCTAssertTrue(source.contains("if !projection.coverage.isComplete"))
        XCTAssertTrue(source.contains("List(projection.coverage.deniedPaths"))
        XCTAssertTrue(source.contains("action: openDiskAccessSettings"))
    }

    func testDashboardUsesNaturalHeightColumnsAndAccessibleRanking() throws {
        let source = try source(at: "Sources/SpacePilot/Views/Overview/OverviewView.swift")
        XCTAssertTrue(source.contains("HStackLayout(alignment: .top"))
        XCTAssertTrue(source.contains("VStackLayout(alignment: .leading"))
        XCTAssertTrue(source.contains("showingFiles"))
        XCTAssertTrue(source.contains("openApplication(app.id)"))
        XCTAssertTrue(source.contains("FinderReveal.reveal(item.url)"))
        XCTAssertTrue(source.contains(".accessibilityLabel("))
        XCTAssertFalse(source.contains("recentCleanupSummary(recentCleanup)\n                .frame(maxHeight:"))
    }

    func testMissingSamplesDoNotBecomeAContinuousTrend() throws {
        let source = try source(at: "Sources/SpacePilot/Views/Overview/OverviewView.swift")
        XCTAssertTrue(source.contains("changes.samples.count > 1"))
        XCTAssertTrue(source.contains("sampleCaption(first)"))
        XCTAssertTrue(source.contains("sampleCaption(last)"))
        XCTAssertTrue(source.contains(".hour().minute()"))
        XCTAssertTrue(source.contains("if !changes.hasCoverageGap {\n                            LineMark"))
        XCTAssertTrue(source.contains("incomplete && bytes == 0"))
    }

    func testRecentChangesRemainAHorizontalSummary() throws {
        let source = try source(at: "Sources/SpacePilot/Views/Overview/OverviewView.swift")
        let start = try XCTUnwrap(source.range(of: "private func recentChangesSummary"))
        let end = try XCTUnwrap(
            source.range(of: "private func recentChangeMetric", range: start.upperBound..<source.endIndex)
        )
        let summary = String(source[start.lowerBound..<end.lowerBound])

        XCTAssertTrue(summary.contains("HStack(spacing: 0)"))
        XCTAssertEqual(summary.components(separatedBy: "recentChangeMetric(").count - 1, 3)
        XCTAssertTrue(summary.contains("changes.hasCoverageGap"))
    }

    func testOverviewIncludesARecentChangesQuickAction() throws {
        let overview = try source(at: "Sources/SpacePilot/Views/Overview/OverviewView.swift")
        let root = try source(at: "Sources/SpacePilot/Views/AppRootView.swift")

        XCTAssertTrue(overview.contains("overviewViewRecentChanges"))
        XCTAssertTrue(overview.contains("clock.arrow.circlepath"))
        XCTAssertTrue(overview.contains("action: openRecentChanges"))
        XCTAssertTrue(root.contains("model.storageItemMode = .recent"))
        XCTAssertTrue(root.contains("mode: $model.storageItemMode"))
    }

    func testOverviewIncludesAnInstallerQuickAction() throws {
        let overview = try source(at: "Sources/SpacePilot/Views/Overview/OverviewView.swift")
        let root = try source(at: "Sources/SpacePilot/Views/AppRootView.swift")

        XCTAssertTrue(overview.contains("overviewViewInstallers"))
        XCTAssertTrue(overview.contains("shippingbox.and.arrow.backward.fill"))
        XCTAssertTrue(overview.contains("action: openInstallers"))
        XCTAssertTrue(root.contains("model.storageItemMode = .largest"))
        XCTAssertTrue(root.contains("model.storageCategorySelection = .category(.installer)"))
        XCTAssertTrue(root.contains("categorySelection: $model.storageCategorySelection"))
    }

    private func source(at relativePath: String) throws -> String {
        try String(
            contentsOf: repositoryRoot.appending(path: relativePath),
            encoding: .utf8
        )
    }

    private var repositoryRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }
}
