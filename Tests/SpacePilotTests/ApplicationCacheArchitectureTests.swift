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

    @MainActor
    func testCacheIdentitySurvivesInventoryReplacementAndPathFilterDoesNotWidenSelection() throws {
        let bundle = "com.example.Editor"
        let app = ApplicationRecord(name: "Editor", bundleIdentifier: bundle, version: nil,
                                    url: URL(filePath: "/Applications/Editor.app"), executableURL: nil,
                                    allocatedSize: 100)
        func cache(_ path: String, risk: RiskLevel) -> ScannedItem {
            ScannedItem(url: URL(filePath: path), logicalSize: 4, allocatedSize: 4,
                        category: .cache, risk: risk, ownerID: UUID(), explanation: "Fixture",
                        cleanupPolicyScope: .applicationCache, cleanupOwnerIdentifier: bundle)
        }
        let safe = cache("/tmp/CacheA", risk: .safe)
        let other = cache("/tmp/CacheB", risk: .rebuildable)
        let snapshot = ScanSnapshot(completedAt: .now, volume: nil, items: [safe, other],
                                    applications: [app], aiApplications: [], plugins: [], skills: [], coverage: .complete)
        let projection = ApplicationCacheProjection(snapshot: snapshot)
        XCTAssertEqual(projection.ownersByItem[safe.id]?.id, app.id)
        let group = try XCTUnwrap(projection.groups.first)
        XCTAssertEqual(group.name, app.name)
        XCTAssertEqual(group.applicationURL, app.url)
        let visible = CacheRow.matching(group, searchText: "CacheA")
        XCTAssertEqual(visible.map(\.id), [safe.id])
        XCTAssertEqual(Set(CacheRow.matching(group, searchText: "editor").map(\.id)), [safe.id, other.id])
        let review = AppModel.BlockedCacheReview(items: visible.map(\.item), runningIDs: [app.id],
                                                  runningBundles: [bundle], applicationNames: app.name)
        XCTAssertEqual(review.blocked.map(\.id), [safe.id])
        XCTAssertTrue(review.available.isEmpty)
    }

    func testAnalysisOnlyOwnerIsForDisplayAndNeverBroadensCachePolicy() {
        let item = ScannedItem(url: URL(filePath: "/tmp/Example"), logicalSize: 5,
                               allocatedSize: 5, category: .cache, risk: .safe, explanation: "Fixture")
        func owner(_ confidence: AssociationConfidence, _ ownership: AssociationOwnership) -> ApplicationRecord {
            let id = UUID()
            let association = ArtifactAssociation(itemID: item.id, applicationID: id,
                evidence: .exactBundleIdentifier, confidence: confidence, risk: .safe, ownership: ownership)
            return ApplicationRecord(id: id, name: "Example", bundleIdentifier: "com.example.App", version: nil,
                url: URL(filePath: "/Applications/Example.app"), executableURL: nil, allocatedSize: 50,
                associations: [association])
        }
        func project(_ apps: [ApplicationRecord]) -> ApplicationCacheProjection {
            ApplicationCacheProjection(snapshot: ScanSnapshot(completedAt: .now, volume: nil, items: [item],
                applications: apps, aiApplications: [], plugins: [], skills: [], coverage: .complete))
        }
        let verified = owner(.high, .owned)
        let result = project([verified])
        XCTAssertEqual(result.ownersByItem[item.id]?.name, "Example")
        XCTAssertEqual(result.totalBytes, 0)
        XCTAssertTrue(result.groups.isEmpty)
        XCTAssertNil(project([owner(.medium, .owned)]).ownersByItem[item.id])
        XCTAssertNil(project([owner(.high, .shared)]).ownersByItem[item.id])
        XCTAssertNil(project([verified, owner(.high, .owned)]).ownersByItem[item.id])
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

    func testWideCleanupAndStorageUseMiddleTruncationWithFullPathHelp() throws {
        let views = repositoryRoot.appending(path: "Sources/SpacePilot/Views")
        let row = try String(contentsOf: views.appending(path: "Shared/StorageItemRow.swift"), encoding: .utf8)
        let storage = try String(contentsOf: views.appending(path: "Storage/StorageView.swift"), encoding: .utf8)
        XCTAssertTrue(row.contains("if showsPath {"))
        XCTAssertTrue(row.contains("StoragePathLabel(path: item.url.path"))
        XCTAssertTrue(row.contains(".truncationMode(.middle)"))
        XCTAssertTrue(row.contains(".help(path)"))
        XCTAssertTrue(row.contains(".accessibilityLabel(path)"))
        XCTAssertEqual(storage.components(separatedBy: "StoragePathLabel(path:").count - 1, 2)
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
