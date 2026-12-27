import AppKit
import Foundation
import SpacePilotCore
import SwiftUI
import XCTest
@testable import SpacePilot

@MainActor
final class SidebarRuntimeLayoutTests: XCTestCase {
    func testAppRootKeepsNavigationSplitViewInsideANarrowRestoredWindow() throws {
        let model = AppModel(
            runtime: nil,
            homeDirectory: URL(fileURLWithPath: "/Users/test")
        ) { _, _ in [] }
        model.selection = .applications

        let controller = NSHostingController(rootView: AppWindowContent(model: model))
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 806, height: 607),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.contentViewController = controller
        window.setContentSize(NSSize(width: 806, height: 607))
        controller.view.frame = NSRect(x: 0, y: 0, width: 806, height: 607)
        window.layoutIfNeeded()
        controller.view.layoutSubtreeIfNeeded()

        XCTAssertEqual(
            controller.view.bounds.width,
            806,
            accuracy: 0.5,
            "The regression fixture must remain at the width visible in the report"
        )

        let rootSplitView = try XCTUnwrap(
            firstSubview(in: controller.view) { $0 is NSSplitView }
        )
        let splitFrame = rootSplitView.convert(rootSplitView.bounds, to: controller.view)
        XCTAssertGreaterThanOrEqual(
            splitFrame.minX,
            0,
            "The root split view must not overflow the window's leading edge"
        )
        XCTAssertLessThanOrEqual(
            splitFrame.maxX,
            controller.view.bounds.maxX,
            "The root split view must not overflow the window's trailing edge"
        )

        let sidebarCells = allSubviews(in: controller.view).filter {
            String(describing: type(of: $0)).hasPrefix("CellHostingView")
        }
        XCTAssertFalse(sidebarCells.isEmpty)
        for cell in sidebarCells {
            let frame = cell.convert(cell.bounds, to: controller.view)
            XCTAssertGreaterThanOrEqual(
                frame.minX,
                controller.view.bounds.minX,
                "Sidebar icons and labels must stay visible at the leading edge"
            )
            XCTAssertLessThanOrEqual(
                frame.maxX,
                controller.view.bounds.maxX,
                "Sidebar rows must stay visible at the trailing edge"
            )
        }
    }

    func testApplicationSplitViewsStayInsideANarrowWindow() async throws {
        let model = AppModel(
            runtime: nil,
            homeDirectory: URL(fileURLWithPath: "/Users/test")
        ) { _, _ in [] }
        let snapshot = ScanSnapshot(
            completedAt: .now,
            volume: nil,
            items: [],
            applications: [
                ApplicationRecord(
                    name: "Example",
                    bundleIdentifier: "com.example.Example",
                    version: "1",
                    url: URL(fileURLWithPath: "/Applications/Example.app"),
                    executableURL: nil,
                    allocatedSize: 1
                )
            ],
            aiApplications: [],
            plugins: [],
            skills: [],
            coverage: .complete
        )
        await model.applySnapshotForTesting(snapshot)
        try await waitForProjection(snapshot.id, in: model)
        model.selection = .applications

        let hostingView = NSHostingView(rootView: AppRootView(model: model))
        hostingView.frame = NSRect(x: 0, y: 0, width: 806, height: 607)
        hostingView.layoutSubtreeIfNeeded()

        let splitViews = allSubviews(in: hostingView).compactMap { $0 as? NSSplitView }
        XCTAssertGreaterThanOrEqual(splitViews.count, 2)
        for splitView in splitViews {
            let frame = splitView.convert(splitView.bounds, to: hostingView)
            XCTAssertGreaterThanOrEqual(
                frame.minX,
                hostingView.bounds.minX,
                "Every application split view must stay inside the leading edge"
            )
            XCTAssertLessThanOrEqual(
                frame.maxX,
                hostingView.bounds.maxX,
                "Every application split view must stay inside the trailing edge"
            )
        }
    }

    func testStorageSplitViewsStayInsideANarrowWindow() async throws {
        let model = AppModel(
            runtime: nil,
            homeDirectory: URL(fileURLWithPath: "/Users/test")
        ) { _, _ in [] }
        let snapshot = ScanSnapshot(
            completedAt: .now,
            volume: VolumeRecord(
                url: URL(fileURLWithPath: "/"),
                name: "Disk",
                totalCapacity: 1_000,
                availableCapacity: 500
            ),
            items: [
                ScannedItem(
                    url: URL(fileURLWithPath: "/Users/test/Library/Caches/example"),
                    logicalSize: 100,
                    allocatedSize: 100,
                    category: .cache,
                    risk: .safe,
                    explanation: "Fixture"
                )
            ],
            applications: [],
            aiApplications: [],
            plugins: [],
            skills: [],
            coverage: .complete
        )
        await model.applySnapshotForTesting(snapshot)
        try await waitForProjection(snapshot.id, in: model)
        model.selection = .storage

        let hostingView = NSHostingView(rootView: AppRootView(model: model))
        hostingView.frame = NSRect(x: 0, y: 0, width: 806, height: 607)
        hostingView.layoutSubtreeIfNeeded()

        let splitViews = allSubviews(in: hostingView).compactMap { $0 as? NSSplitView }
        XCTAssertGreaterThanOrEqual(splitViews.count, 1)
        for splitView in splitViews {
            let frame = splitView.convert(splitView.bounds, to: hostingView)
            XCTAssertGreaterThanOrEqual(
                frame.minX,
                hostingView.bounds.minX,
                "Every storage split view must stay inside the leading edge"
            )
            XCTAssertLessThanOrEqual(
                frame.maxX,
                hostingView.bounds.maxX,
                "Every storage split view must stay inside the trailing edge"
            )
        }
    }

    func testApplicationCachePageStaysInsideDefaultAndNarrowWidths() {
        let application = ApplicationRecord(
            name: "Example Editor",
            bundleIdentifier: "com.example.Editor",
            version: "1",
            url: URL(fileURLWithPath: "/Applications/Example Editor.app"),
            executableURL: nil,
            allocatedSize: 10
        )
        let cache = ScannedItem(
            url: URL(fileURLWithPath: "/Users/test/Library/Caches/com.example.Editor"),
            logicalSize: 100,
            allocatedSize: 100,
            category: .cache,
            risk: .safe,
            ownerID: application.id,
            explanation: "Fixture",
            cleanupPolicyScope: .applicationCache,
            cleanupOwnerIdentifier: "com.example.Editor"
        )
        let snapshot = ScanSnapshot(
            completedAt: .now,
            volume: nil,
            items: [cache],
            applications: [application],
            aiApplications: [],
            plugins: [],
            skills: [],
            coverage: .complete
        )

        for width in [CGFloat(806), CGFloat(1_200)] {
            let hostingView = NSHostingView(rootView: ApplicationCacheView(
                projection: ApplicationCacheProjection(snapshot: snapshot),
                hasSnapshot: true,
                searchText: "",
                scan: {},
                reviewCleanup: { _ in }
            ))
            hostingView.frame = NSRect(x: 0, y: 0, width: width, height: 760)
            hostingView.layoutSubtreeIfNeeded()

            let scrollViews = allSubviews(in: hostingView).compactMap { $0 as? NSScrollView }
            XCTAssertFalse(scrollViews.isEmpty)
            for scrollView in scrollViews {
                let frame = scrollView.convert(scrollView.bounds, to: hostingView)
                XCTAssertGreaterThanOrEqual(frame.minX, hostingView.bounds.minX - 1)
                XCTAssertLessThanOrEqual(frame.maxX, hostingView.bounds.maxX + 1)
            }
        }
    }

    func testDeveloperStoragePageStaysInsideDefaultAndNarrowWidths() {
        let item = ScannedItem(
            url: URL(fileURLWithPath: "/Users/test/.m2/repository"),
            logicalSize: 100,
            allocatedSize: 100,
            category: .developer,
            risk: .rebuildable,
            explanation: "Maven dependency cache",
            cleanupPolicyScope: .developerStorage,
            cleanupPolicyRelativePath: ".m2/repository",
            developerStorageMetadata: DeveloperStorageMetadata(
                kind: .toolCache,
                name: "Maven dependency cache"
            )
        )
        let snapshot = ScanSnapshot(
            completedAt: .now,
            volume: nil,
            items: [item],
            applications: [],
            aiApplications: [],
            plugins: [],
            skills: [],
            coverage: .complete
        )

        for width in [CGFloat(806), CGFloat(1_200)] {
            let hostingView = NSHostingView(rootView: DeveloperStorageView(
                projection: DeveloperStorageProjection(snapshot: snapshot),
                searchText: "",
                scan: {},
                reviewCleanup: { _ in }
            ))
            hostingView.frame = NSRect(x: 0, y: 0, width: width, height: 760)
            hostingView.layoutSubtreeIfNeeded()

            let scrollViews = allSubviews(in: hostingView).compactMap { $0 as? NSScrollView }
            XCTAssertFalse(scrollViews.isEmpty)
            for scrollView in scrollViews {
                let frame = scrollView.convert(scrollView.bounds, to: hostingView)
                XCTAssertGreaterThanOrEqual(frame.minX, hostingView.bounds.minX - 1)
                XCTAssertLessThanOrEqual(frame.maxX, hostingView.bounds.maxX + 1)
            }
        }
    }

    func testStorageCategoryColumnUsesStableWidth() throws {
        let snapshot = ScanSnapshot(
            completedAt: .now,
            volume: VolumeRecord(
                url: URL(fileURLWithPath: "/"),
                name: "Disk",
                totalCapacity: 2_000,
                availableCapacity: 500
            ),
            items: [
                ScannedItem(
                    url: URL(fileURLWithPath: "/Users/test/Library/Caches/example"),
                    logicalSize: 500,
                    allocatedSize: 500,
                    category: .cache,
                    risk: .safe,
                    explanation: "Fixture"
                )
            ],
            applications: [],
            aiApplications: [],
            plugins: [],
            skills: [],
            coverage: .complete
        )
        let hostingView = NSHostingView(rootView: StorageView(
            projection: StorageProjection(snapshot: snapshot),
            changeHistory: StorageChangeHistory(baselineEstablishedAt: .now),
            hasSnapshot: true,
            searchText: "",
            mode: .constant(.largest),
            categorySelection: .constant(.all),
            reviewCleanup: { _ in }
        ))
        hostingView.frame = NSRect(x: 0, y: 0, width: 1_200, height: 760)
        hostingView.layoutSubtreeIfNeeded()

        let lists = allSubviews(in: hostingView).compactMap { $0 as? NSScrollView }
        let categoryWidth = try XCTUnwrap(lists.first { abs($0.frame.width - 260) < 1 }).frame.width
        XCTAssertEqual(
            categoryWidth,
            260,
            accuracy: 1,
            "The analyzed-category column must use the mode-independent stable width"
        )
    }

    func testStorageModePickerKeepsItsPositionAcrossItemModes() throws {
        let snapshot = ScanSnapshot(
            completedAt: .now,
            volume: VolumeRecord(
                url: URL(fileURLWithPath: "/"),
                name: "Disk",
                totalCapacity: 2_000,
                availableCapacity: 500
            ),
            items: [
                ScannedItem(
                    url: URL(fileURLWithPath: "/Users/test/Library/Caches/example"),
                    logicalSize: 500,
                    allocatedSize: 500,
                    category: .cache,
                    risk: .safe,
                    explanation: "Fixture"
                )
            ],
            applications: [],
            aiApplications: [],
            plugins: [],
            skills: [],
            coverage: .complete
        )
        let projection = StorageProjection(snapshot: snapshot)

        func modePickerFrame(for mode: StorageItemMode) throws -> NSRect {
            let hostingView = NSHostingView(rootView: StorageView(
                projection: projection,
                changeHistory: StorageChangeHistory(baselineEstablishedAt: .now),
                hasSnapshot: true,
                searchText: "",
                mode: .constant(mode),
                categorySelection: .constant(.all),
                reviewCleanup: { _ in }
            ))
            hostingView.frame = NSRect(x: 0, y: 0, width: 1_200, height: 760)
            hostingView.layoutSubtreeIfNeeded()

            let picker = try XCTUnwrap(
                allSubviews(in: hostingView)
                    .compactMap { $0 as? NSSegmentedControl }
                    .first { $0.segmentCount == StorageItemMode.allCases.count }
            )
            return picker.convert(picker.bounds, to: hostingView)
        }

        let oldItemsFrame = try modePickerFrame(for: .old)
        let recentChangesFrame = try modePickerFrame(for: .recent)

        XCTAssertEqual(oldItemsFrame.minX, recentChangesFrame.minX, accuracy: 1)
        XCTAssertEqual(oldItemsFrame.minY, recentChangesFrame.minY, accuracy: 1)
        XCTAssertEqual(oldItemsFrame.width, recentChangesFrame.width, accuracy: 1)
    }

    func testRecentChangeSizeColumnRemainsVisibleAcrossWindowResizes() async throws {
        let snapshot = ScanSnapshot(
            completedAt: .now,
            volume: VolumeRecord(url: URL(fileURLWithPath: "/"), name: "Disk", totalCapacity: 2000, availableCapacity: 500),
            items: [], applications: [], aiApplications: [], plugins: [], skills: [], coverage: .complete
        )
        let history = StorageChangeHistory(entries: [
            StorageChangeEntry(url: URL(fileURLWithPath: "/tmp/fixture"), kind: .grown,
                               beforeBytes: 100, afterBytes: 800, startedAt: .now, observedAt: .now)
        ], baselineEstablishedAt: .now)
        let host = NSHostingController(rootView: StorageView(
            projection: StorageProjection(snapshot: snapshot), changeHistory: history,
            hasSnapshot: true, searchText: "", mode: .constant(.recent),
            categorySelection: .constant(.all), reviewCleanup: { _ in }
        ))
        let window = NSWindow(contentViewController: host)
        defer { window.orderOut(nil) }
        for (width, columns) in [(578, 2), (887, 4), (1062, 5), (1108, 5), (1242, 5), (1062, 5), (887, 4), (578, 2)] {
            window.setContentSize(NSSize(width: width, height: 700))
            window.layoutIfNeeded()
            try await Task.sleep(for: .milliseconds(100))
            window.layoutIfNeeded()
            let tables = allSubviews(in: host.view).compactMap { $0 as? NSTableView }
            let table = try XCTUnwrap(tables.first { $0.numberOfColumns == columns && $0.numberOfRows == 1 },
                                      "Expected \(columns) columns at \(width) pt")
            if width == 1242 {
                let pathWidth = table.rect(ofColumn: 1).width
                XCTAssertGreaterThan(pathWidth, table.rect(ofColumn: 3).width * 2)
            }
            let last = table.rect(ofColumn: columns - 1)
            XCTAssertLessThanOrEqual(last.maxX, table.visibleRect.maxX + 2, "Size column clipped at \(width) pt")
        }
    }

    func testStorageSwitchesRepeatedlyInOneWindow() async throws {
        let model = AppModel(runtime: nil, homeDirectory: URL(fileURLWithPath: "/Users/test")) { _, _ in [] }
        let snapshot = ScanSnapshot(
            completedAt: .now,
            volume: VolumeRecord(url: URL(fileURLWithPath: "/"), name: "Disk", totalCapacity: 2000, availableCapacity: 500),
            items: [ScannedItem(url: URL(fileURLWithPath: "/tmp/example"), logicalSize: 100,
                                allocatedSize: 100, category: .cache, risk: .safe, explanation: "Fixture")],
            applications: [], aiApplications: [], plugins: [], skills: [], coverage: .complete
        )
        await model.applySnapshotForTesting(snapshot)
        try await waitForProjection(snapshot.id, in: model)
        model.selection = .storage
        let host = NSHostingController(rootView: AppRootView(model: model))
        let window = NSWindow(contentViewController: host)
        defer { window.orderOut(nil) }
        for width in [1200, 806] {
            window.setContentSize(NSSize(width: width, height: 700))
            model.errorMessage = width == 806 ? "Test warning" : nil
            for _ in 0..<20 {
                for mode in [StorageItemMode.recent, .old, .largest] {
                    model.storageItemMode = mode
                    try await Task.sleep(for: .milliseconds(15))
                    window.layoutIfNeeded()
                    let controls = allSubviews(in: host.view).compactMap { $0 as? NSSegmentedControl }
                        .filter { $0.segmentCount == StorageItemMode.allCases.count }
                    XCTAssertEqual(controls.count, 1)
                    XCTAssertEqual(controls.first?.selectedSegment, StorageItemMode.allCases.firstIndex(of: mode))
                }
            }
        }
    }

    func testOverviewDashboardStaysInsideDefaultAndNarrowWidths() async throws {
        let model = AppModel(
            runtime: nil,
            homeDirectory: URL(fileURLWithPath: "/Users/test")
        ) { _, _ in [] }
        let item = ScannedItem(
            url: URL(fileURLWithPath: "/Users/test/Library/Caches/example"),
            logicalSize: 200,
            allocatedSize: 200,
            category: .cache,
            risk: .safe,
            explanation: "Fixture"
        )
        let snapshot = ScanSnapshot(
            completedAt: .now,
            volume: VolumeRecord(
                url: URL(fileURLWithPath: "/"),
                name: "Disk",
                totalCapacity: 1_000,
                availableCapacity: 300
            ),
            items: [item],
            applications: [],
            aiApplications: [],
            plugins: [],
            skills: [],
            coverage: ScanCoverage(
                deniedPaths: [URL(fileURLWithPath: "/Users/test/Library/Mail")]
            )
        )
        model.storageChangeHistory = StorageChangeHistory(
            entries: [
                StorageChangeEntry(
                    url: item.url,
                    kind: .added,
                    beforeBytes: 0,
                    afterBytes: item.allocatedSize,
                    startedAt: .now,
                    observedAt: .now,
                    category: item.category,
                    risk: item.risk
                )
            ],
            baselineEstablishedAt: .now
        )
        await model.applySnapshotForTesting(snapshot)
        try await waitForProjection(snapshot.id, in: model)
        model.selection = .overview

        for width in [CGFloat(806), CGFloat(1_200)] {
            let hostingView = NSHostingView(rootView: AppRootView(model: model))
            hostingView.frame = NSRect(x: 0, y: 0, width: width, height: 760)
            hostingView.layoutSubtreeIfNeeded()

            for scrollView in allSubviews(in: hostingView).compactMap({ $0 as? NSScrollView }) {
                let frame = scrollView.convert(scrollView.bounds, to: hostingView)
                XCTAssertGreaterThanOrEqual(frame.minX, hostingView.bounds.minX - 1)
                XCTAssertLessThanOrEqual(frame.maxX, hostingView.bounds.maxX + 1)
            }
        }
    }

    private func waitForProjection(
        _ snapshotID: UUID,
        in model: AppModel
    ) async throws {
        let deadline = ContinuousClock.now + .seconds(1)
        while ContinuousClock.now < deadline {
            if model.projection?.snapshotID == snapshotID {
                return
            }
            try await Task.sleep(for: .milliseconds(1))
        }
        XCTFail("Timed out waiting for the projection")
    }

    private func allSubviews(in view: NSView) -> [NSView] {
        [view] + view.subviews.flatMap(allSubviews(in:))
    }

    private func firstSubview(
        in view: NSView,
        matching predicate: (NSView) -> Bool
    ) -> NSView? {
        if predicate(view) {
            return view
        }
        for subview in view.subviews {
            if let match = firstSubview(in: subview, matching: predicate) {
                return match
            }
        }
        return nil
    }
}
