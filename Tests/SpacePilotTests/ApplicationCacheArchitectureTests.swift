import Foundation
import XCTest
import SpacePilotCore
@testable import SpacePilot

final class ApplicationCacheArchitectureTests: XCTestCase {
    @MainActor
    func testRunningOwnerBlocksOnlyItsOwnCache() {
        let owner = UUID()
        func item(_ category: ItemCategory, _ bytes: Int64, _ id: UUID) -> ScannedItem {
            ScannedItem(url: URL(fileURLWithPath: "/tmp/fixture-\(bytes)"), logicalSize: bytes,
                        allocatedSize: bytes, category: category, risk: .safe, ownerID: id, explanation: "Fixture")
        }
        let blocked = item(.cache, 5000, owner)
        let other = item(.cache, 8000, UUID())
        let installer = item(.installer, 4000, owner)
        let review = AppModel.BlockedCacheReview(items: [blocked, other, installer],
                                                 runningIDs: [owner], applicationNames: "Example")
        XCTAssertEqual(review.blocked.map(\.id), [blocked.id])
        XCTAssertEqual(review.available.map(\.id), [other.id, installer.id])
        XCTAssertTrue(review.message.contains(ByteCount.string(5000)))
        XCTAssertTrue(review.message.contains(ByteCount.string(12000)))
    }

    func testOnlyVisibleSelectedItemsAreReviewed() {
        func item(_ name: String, _ risk: RiskLevel = .safe) -> ScannedItem {
            ScannedItem(url: URL(fileURLWithPath: "/tmp/").appendingPathComponent(name),
                        logicalSize: 1, allocatedSize: 1, category: .cache, risk: risk, explanation: "Fixture")
        }
        let visible = item("Chrome"), hidden = item("Other"), protected = item("Plugin", .managed)
        let ids: Set<UUID> = [visible.id, hidden.id, protected.id]
        XCTAssertEqual(CleanupScope.selected(in: [visible, protected, item("Unchecked")], ids: ids).map(\.id), [visible.id])
        XCTAssertTrue(CleanupScope.selected(in: [], ids: ids).isEmpty)
        XCTAssertEqual(CleanupScope.selected(in: [visible, hidden], ids: ids).count, 2)
    }

    func testCachePageUsesNativeListFiltersAndExistingCleanupReview() throws {
        let source = try String(
            contentsOf: repositoryRoot.appending(
                path: "Sources/SpacePilot/Views/Cleanup/ApplicationCacheView.swift"
            ),
            encoding: .utf8
        )

        XCTAssertTrue(source.contains(".listStyle(.inset)"))
        XCTAssertTrue(source.contains("CacheSafetyFilter"))
        XCTAssertTrue(source.contains("selectedItemIDs"))
        XCTAssertTrue(source.contains("reviewCleanup(selected)"))
        XCTAssertTrue(source.contains("FileSystemItemIcon("))
        XCTAssertTrue(source.contains("ViewThatFits(in: .horizontal)"))
        XCTAssertFalse(source.contains(".listStyle(.sidebar)"))
    }

    func testCachePageIsConnectedToTheRootAndFocusedRefreshScope() throws {
        let root = try String(
            contentsOf: repositoryRoot.appending(
                path: "Sources/SpacePilot/Views/AppRootView.swift"
            ),
            encoding: .utf8
        )
        let model = try String(
            contentsOf: repositoryRoot.appending(
                path: "Sources/SpacePilot/App/AppModel.swift"
            ),
            encoding: .utf8
        )

        XCTAssertTrue(root.contains("case .applicationCaches:"))
        XCTAssertTrue(root.contains("CleanupCenterView("))
        XCTAssertTrue(root.contains("scanApplicationCaches:"))
        XCTAssertTrue(root.contains("model.startScan(scope: .applicationCaches)"))
        XCTAssertTrue(model.contains("case .applicationCaches:"))
    }

    func testCleanupCenterOwnsRecommendedApplicationAndDeveloperSections() throws {
        let source = try String(
            contentsOf: repositoryRoot.appending(
                path: "Sources/SpacePilot/Views/Cleanup/CleanupCenterView.swift"
            ),
            encoding: .utf8
        )
        let navigation = try String(
            contentsOf: repositoryRoot.appending(
                path: "Sources/SpacePilotCore/Models/NavigationDestination.swift"
            ),
            encoding: .utf8
        )

        XCTAssertTrue(source.contains("case recommended"))
        XCTAssertTrue(source.contains("case applicationCaches"))
        XCTAssertTrue(source.contains("case developerTools"))
        XCTAssertTrue(source.contains("ApplicationCacheView("))
        XCTAssertTrue(source.contains("DeveloperStorageView("))
        XCTAssertTrue(source.contains("RecommendedCleanupView("))
        XCTAssertFalse(navigation.contains("case developerTools"))
    }

    func testRecommendedCleanupKeepsItsActionBarVisibleAboveGlobalStatus() throws {
        let source = try String(
            contentsOf: repositoryRoot.appending(
                path: "Sources/SpacePilot/Views/Cleanup/CleanupCenterView.swift"
            ),
            encoding: .utf8
        )

        XCTAssertTrue(source.contains("sectionContent\n                .frame(minHeight: 0, maxHeight: .infinity)"))
        XCTAssertTrue(source.contains(".frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)"))
        XCTAssertTrue(source.contains(".frame(minHeight: 0, maxHeight: .infinity)\n                .layoutPriority(1)"))
        XCTAssertTrue(source.contains("actionBar(projection)\n                .fixedSize(horizontal: false, vertical: true)"))
    }

    private var repositoryRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }
}
