import Foundation
import XCTest
@testable import SpacePilotCore

final class ScanCoordinatorTests: XCTestCase {
    func testFullScanKeepsApplicationCachePolicyWhenAssociationFindsSameRoot()
        async throws
    {
        let home = try TemporaryTree(files: [
            "Library/Caches/com.example.focused/cache.bin": 128
        ])
        let applicationsDirectory = home.url.appending(
            path: "Applications",
            directoryHint: .isDirectory
        )
        _ = try TestAppBuilder.make(
            in: applicationsDirectory,
            name: "Focused",
            bundleID: "com.example.focused",
            version: "1.0",
            executableBytes: 16
        )
        let coordinator = ScanCoordinator(
            homeDirectory: home.url,
            store: InMemorySnapshotStore()
        )

        let snapshot = try await coordinator.collectScan(scope: .full)

        let cacheRoot = home.url.appending(
            path: "Library/Caches/com.example.focused",
            directoryHint: .isDirectory
        ).standardizedFileURL
        let item = try XCTUnwrap(snapshot.items.first {
            $0.url.standardizedFileURL == cacheRoot
        })
        XCTAssertEqual(item.cleanupPolicyScope, .applicationCache)
        XCTAssertEqual(item.cleanupOwnerIdentifier, "com.example.focused")
        XCTAssertTrue(snapshot.applications.contains { $0.id == item.ownerID })
        XCTAssertEqual(ApplicationCacheProjection(snapshot: snapshot).groups.count, 1)
    }

    func testApplicationCacheScopePreservesUnrelatedSnapshotItems() async throws {
        let home = try TemporaryTree(files: [
            "Documents/keep.dat": 64,
            "Library/Caches/com.example.focused/cache.bin": 128
        ])
        let applicationsDirectory = home.url.appending(
            path: "Applications",
            directoryHint: .isDirectory
        )
        let applicationFixture = try TestAppBuilder.make(
            in: applicationsDirectory,
            name: "Focused",
            bundleID: "com.example.focused",
            version: "1.0",
            executableBytes: 16
        )
        let applicationID = UUID()
        let application = ApplicationRecord(
            id: applicationID,
            name: "Focused",
            bundleIdentifier: "com.example.focused",
            version: "1.0",
            url: home.url.appending(path: "Legacy/Focused.app"),
            executableURL: nil,
            allocatedSize: 16
        )
        let unrelated = ScannedItem(
            url: home.url.appending(path: "Documents/keep.dat"),
            logicalSize: 64,
            allocatedSize: 64,
            category: .personal,
            risk: .sensitive,
            explanation: "Preserved fixture"
        )
        let previous = ScanSnapshot(
            completedAt: .now,
            volume: nil,
            items: [unrelated],
            applications: [application],
            aiApplications: [],
            plugins: [],
            skills: [],
            coverage: .complete,
            pluginDiagnostics: nil
        )
        let coordinator = ScanCoordinator(
            homeDirectory: home.url,
            store: InMemorySnapshotStore(latest: previous)
        )

        let snapshot = try await coordinator.collectScan(scope: .applicationCaches)

        XCTAssertTrue(snapshot.items.contains { $0.id == unrelated.id })
        let cache = try XCTUnwrap(snapshot.items.first {
            $0.cleanupPolicyScope == .applicationCache
        })
        XCTAssertEqual(cache.ownerID, applicationID)
        let refreshedApplication = try XCTUnwrap(snapshot.applications.first {
            $0.id == applicationID
        })
        XCTAssertEqual(
            refreshedApplication.url.standardizedFileURL,
            applicationFixture.appURL.standardizedFileURL
        )
        XCTAssertEqual(
            ApplicationCacheProjection(snapshot: snapshot).groups.first?.name,
            "Focused"
        )
    }

    func testDeveloperToolsScopeRefreshesOnlyDeveloperInventory() async throws {
        let home = try TemporaryTree(files: [
            "Documents/keep.dat": 64,
            ".npm/_cacache/index": 128
        ])
        let unrelated = ScannedItem(
            url: home.url.appending(path: "Documents/keep.dat"),
            logicalSize: 64,
            allocatedSize: 64,
            category: .personal,
            risk: .sensitive,
            explanation: "Preserved fixture"
        )
        let previous = ScanSnapshot(
            completedAt: .now,
            volume: nil,
            items: [unrelated],
            applications: [],
            aiApplications: [],
            plugins: [],
            skills: [],
            coverage: .complete
        )
        let coordinator = ScanCoordinator(
            homeDirectory: home.url,
            store: InMemorySnapshotStore(latest: previous)
        )

        let snapshot = try await coordinator.collectScan(scope: .developerTools)

        XCTAssertTrue(snapshot.items.contains { $0.id == unrelated.id })
        let developer = try XCTUnwrap(snapshot.items.first {
            $0.developerStorageMetadata?.kind == .toolCache
        })
        XCTAssertEqual(developer.cleanupPolicyScope, .developerStorage)
        XCTAssertEqual(developer.cleanupPolicyRelativePath, ".npm/_cacache")
        XCTAssertEqual(snapshot.aiApplications, previous.aiApplications)
        XCTAssertEqual(snapshot.plugins, previous.plugins)
        XCTAssertEqual(snapshot.skills, previous.skills)
    }

    func testFullScanPublishesStaleDiagnosticAsSafeCleanupItem() async throws {
        let home = try TemporaryTree(files: [
            "Library/Logs/DiagnosticReports/Example.ips": 128
        ])
        let report = home.url.appending(
            path: "Library/Logs/DiagnosticReports/Example.ips"
        )
        try FileManager.default.setAttributes(
            [.modificationDate: Date.now.addingTimeInterval(-31 * 24 * 60 * 60)],
            ofItemAtPath: report.path
        )
        let coordinator = ScanCoordinator(
            homeDirectory: home.url,
            store: InMemorySnapshotStore()
        )

        let snapshot = try await coordinator.collectScan(scope: .full)

        let item = try XCTUnwrap(snapshot.items.first {
            $0.url.standardizedFileURL == report.standardizedFileURL
        })
        XCTAssertEqual(item.category, .log)
        XCTAssertEqual(item.risk, .safe)
        XCTAssertEqual(
            item.explanation,
            StaleDiagnosticScanner<LocalFileSystemAccess>.explanation
        )
        XCTAssertTrue(OverviewProjection(snapshot: snapshot)
            .preselectedRecommendations.contains { $0.id == item.id })
    }

    func testFullScanDoesNotDoubleCountStaleFileInsideAggregatedAILogDirectory()
        async throws
    {
        let home = try TemporaryTree(files: [
            ".codex/logs/old.log": 128
        ])
        let log = home.url.appending(path: ".codex/logs/old.log")
        try FileManager.default.setAttributes(
            [.modificationDate: Date.now.addingTimeInterval(-31 * 24 * 60 * 60)],
            ofItemAtPath: log.path
        )
        let coordinator = ScanCoordinator(
            homeDirectory: home.url,
            store: InMemorySnapshotStore()
        )

        let snapshot = try await coordinator.collectScan(scope: .full)

        XCTAssertFalse(snapshot.items.contains {
            $0.url.standardizedFileURL == log.standardizedFileURL
                && $0.risk == .safe
        })
        XCTAssertEqual(snapshot.items.filter {
            $0.url.standardizedFileURL.path.hasPrefix(
                home.url.appending(path: ".codex/logs").standardizedFileURL.path
            ) && $0.category == .log
        }.count, 1)
    }

    func testApplicationsRefreshPublishesMatchedDownloadedInstallerAsSafeCleanupItem() async throws {
        let home = try TemporaryTree(files: [
            "Downloads/Focused-1.0-arm64.dmg": 128
        ])
        let applicationsDirectory = home.url.appending(
            path: "Applications",
            directoryHint: .isDirectory
        )
        _ = try TestAppBuilder.make(
            in: applicationsDirectory,
            name: "Focused",
            bundleID: "com.example.focused",
            version: "1.0",
            executableBytes: 16
        )
        let coordinator = ScanCoordinator(
            homeDirectory: home.url,
            store: InMemorySnapshotStore()
        )

        let snapshot = try await coordinator.collectScan(scope: .applications)

        let installer = try XCTUnwrap(snapshot.items.first {
            $0.category == .installer
        })
        XCTAssertEqual(installer.url.lastPathComponent, "Focused-1.0-arm64.dmg")
        XCTAssertEqual(installer.risk, .safe)
        XCTAssertTrue(snapshot.applications.contains { $0.id == installer.ownerID })
        XCTAssertEqual(
            snapshot.categoryAggregates?.first { $0.category == .installer }?.itemCount,
            1
        )
    }

    func testFocusedScopeIsForwardedToScopedOperation() async throws {
        let recorder = ScanScopeRecorder()
        let snapshot = ScanSnapshot.fixture()
        let coordinator = ScanCoordinator(scopedOperation: { scope, emit in
            recorder.record(scope)
            emit(ScanEvent(
                stage: .completed,
                progress: 1,
                message: "Done",
                snapshot: snapshot
            ))
            return snapshot
        })

        _ = try await coordinator.collectScan(scope: .applications)

        XCTAssertEqual(recorder.value, .applications)
    }

    func testQuickInventoryArrivesBeforeTargetedCompletion() async throws {
        let coordinator = ScanCoordinator.fixture()
        var stages: [ScanStage] = []

        for try await event in coordinator.scan() {
            stages.append(event.stage)
        }

        XCTAssertEqual(stages.first, .quickInventory)
        XCTAssertEqual(stages.last, .completed)
    }

    func testQuickInventoryCanCarryDisplayablePartialSnapshot() async throws {
        let quick = ScanSnapshot.fixture()
        let coordinator = ScanCoordinator(operation: { emit in
            emit(ScanEvent(stage: .quickInventory, progress: 0.2, message: "Quick", snapshot: quick))
            emit(ScanEvent(stage: .completed, progress: 1, message: "Done", snapshot: quick))
            return quick
        })

        var firstSnapshot: ScanSnapshot?
        for try await event in coordinator.scan() where event.stage == .quickInventory {
            firstSnapshot = event.snapshot
        }

        XCTAssertEqual(firstSnapshot?.id, quick.id)
    }

    func testCancelledScanDoesNotReplaceLatestSnapshot() async throws {
        let previous = ScanSnapshot.fixture()
        let store = InMemorySnapshotStore(latest: previous)
        let coordinator = ScanCoordinator.fixture(store: store, suspendDuring: .targetedAnalysis)
        let task = Task { try await coordinator.collectScan() }
        try await Task.sleep(for: .milliseconds(20))

        task.cancel()
        _ = try? await task.value

        let saveCount = await store.saveCount
        let latestID = await store.latest?.id
        XCTAssertEqual(saveCount, 0)
        XCTAssertEqual(latestID, previous.id)
    }

    func testPermissionStatusNeverClaimsFullWhenPathsWereDenied() {
        let denied = [URL(fileURLWithPath: "/Users/test/Library/Mail")]
        XCTAssertEqual(PermissionService().coverageStatus(deniedPaths: denied), .limited(deniedPaths: denied))
    }

    func testPermissionServiceDetectsWhenAPreviouslyDeniedDirectoryBecomesReadable() throws {
        let tree = try TemporaryTree(files: ["now-readable/item.txt": 8])
        let readableDirectory = tree.url.appending(
            path: "now-readable",
            directoryHint: .isDirectory
        )
        let missingDirectory = tree.url.appending(
            path: "still-unavailable",
            directoryHint: .isDirectory
        )
        let service = PermissionService()

        XCTAssertTrue(service.hasReadableCoverageChange(deniedPaths: [readableDirectory]))
        XCTAssertFalse(service.hasReadableCoverageChange(deniedPaths: [missingDirectory]))
        XCTAssertFalse(service.hasReadableCoverageChange(deniedPaths: []))
    }

    func testApplicationsScopeDoesNotReadEveryApplicationIdentity()
        async throws
    {
        let home = try TemporaryTree(files: [:])
        let applicationsDirectory = home.url.appending(
            path: "Applications",
            directoryHint: .isDirectory
        )
        _ = try TestAppBuilder.make(
            in: applicationsDirectory,
            name: "Focused",
            bundleID: "com.example.focused",
            version: "1.0",
            executableBytes: 16
        )
        let identityReader = SharedGroupIdentityReader(
            bundleIdentifiers: []
        )
        let coordinator = ScanCoordinator(
            homeDirectory: home.url,
            store: InMemorySnapshotStore(),
            identityReader: identityReader
        )

        let snapshot = try await coordinator.collectScan(
            scope: .applications
        )

        XCTAssertTrue(identityReader.readApplicationIDs.isEmpty)
        XCTAssertTrue(snapshot.applications.allSatisfy {
            $0.associations.isEmpty
        })
    }

    func testApplicationsScopeRetainsUnchangedIndexedAssociations()
        async throws
    {
        let home = try TemporaryTree(files: [
            "Library/Caches/com.example.focused/cache.bin": 41
        ])
        let applicationsDirectory = home.url.appending(
            path: "Applications",
            directoryHint: .isDirectory
        )
        _ = try TestAppBuilder.make(
            in: applicationsDirectory,
            name: "Focused",
            bundleID: "com.example.focused",
            version: "1.0",
            executableBytes: 16
        )
        let scannedApplications = try await ApplicationScanner().scan(
            locations: [applicationsDirectory]
        )
        let scanned = try XCTUnwrap(scannedApplications.first)
        let item = ScannedItem(
            url: home.url.appending(
                path: "Library/Caches/com.example.focused",
                directoryHint: .isDirectory
            ),
            logicalSize: 41,
            allocatedSize: 41,
            category: .cache,
            risk: .rebuildable,
            ownerID: scanned.id,
            explanation: "Indexed association"
        )
        let association = ArtifactAssociation(
            itemID: item.id,
            applicationID: scanned.id,
            evidence: .exactBundleIdentifier,
            confidence: .high,
            risk: .rebuildable,
            ownership: .owned
        )
        let previousApplication = ApplicationRecord(
            id: scanned.id,
            name: scanned.name,
            bundleIdentifier: scanned.bundleIdentifier,
            version: scanned.version,
            url: scanned.url,
            executableURL: scanned.executableURL,
            allocatedSize: scanned.allocatedSize,
            lastUsedDate: scanned.lastUsedDate,
            associations: [association]
        )
        let previous = ScanSnapshot(
            completedAt: .now,
            volume: nil,
            items: [item],
            applications: [previousApplication],
            aiApplications: [],
            plugins: [],
            skills: [],
            coverage: .complete
        )
        let coordinator = ScanCoordinator(
            homeDirectory: home.url,
            store: InMemorySnapshotStore(latest: previous)
        )

        let snapshot = try await coordinator.collectScan(
            scope: .applications
        )

        let focused = try XCTUnwrap(snapshot.applications.first {
            $0.bundleIdentifier == "com.example.focused"
        })
        XCTAssertEqual(focused.associations.count, 1)
        XCTAssertEqual(
            focused.associations.first?.applicationID,
            focused.id
        )
        XCTAssertTrue(snapshot.items.contains { $0.id == item.id })
    }

    func testDeveloperAIRefreshSkipsIdentityReadsForRetainedInventory() async throws {
        let home = try TemporaryTree(files: [:])
        _ = try TestAppBuilder.make(
            in: home.url.appending(path: "Applications", directoryHint: .isDirectory),
            name: "Retained", bundleID: "com.example.retained", version: "1", executableBytes: 16
        )
        let reader = SharedGroupIdentityReader(bundleIdentifiers: [])
        let coordinator = ScanCoordinator(homeDirectory: home.url, store: InMemorySnapshotStore(),
                                          identityReader: reader)
        let inventory = try await coordinator.collectScan(scope: .applications)
        XCTAssertFalse(inventory.applications.isEmpty)
        let refreshed = try await coordinator.collectScan(scope: .developerAI)
        XCTAssertTrue(reader.readApplicationIDs.isEmpty)
        XCTAssertEqual(Set(refreshed.applications.map(\.url)), Set(inventory.applications.map(\.url)))
    }

    func testDeveloperAIScopeDoesNotReplaceOnDemandApplicationDetails()
        async throws
    {
        let home = try TemporaryTree(files: [
            "Library/Application Support/DeepOnly/cache.bin": 512
        ])
        let applicationsDirectory = home.url.appending(
            path: "Applications",
            directoryHint: .isDirectory
        )
        _ = try TestAppBuilder.make(
            in: applicationsDirectory,
            name: "Focused",
            bundleID: "com.example.focused",
            version: "1.0",
            executableBytes: 16
        )
        let scannedApplications = try await ApplicationScanner().scan(
            locations: [applicationsDirectory]
        )
        let scanned = try XCTUnwrap(scannedApplications.first)
        let detailItem = ScannedItem(
            url: home.url.appending(
                path: "Library/Application Support/DeepOnly",
                directoryHint: .isDirectory
            ),
            logicalSize: 512,
            allocatedSize: 512,
            category: .application,
            risk: .rebuildable,
            ownerID: scanned.id,
            explanation: "On-demand detail"
        )
        let detailAssociation = ArtifactAssociation(
            itemID: detailItem.id,
            applicationID: scanned.id,
            evidence: .knownRule,
            confidence: .high,
            risk: .rebuildable,
            ownership: .owned
        )
        let previousApplication = ApplicationRecord(
            id: scanned.id,
            name: scanned.name,
            bundleIdentifier: scanned.bundleIdentifier,
            version: scanned.version,
            url: scanned.url,
            executableURL: scanned.executableURL,
            allocatedSize: scanned.allocatedSize,
            lastUsedDate: scanned.lastUsedDate,
            associations: [detailAssociation]
        )
        let previous = ScanSnapshot(
            completedAt: .now,
            volume: nil,
            items: [detailItem],
            applications: [previousApplication],
            aiApplications: [],
            plugins: [],
            skills: [],
            coverage: .complete
        )
        let coordinator = ScanCoordinator(
            homeDirectory: home.url,
            store: InMemorySnapshotStore(latest: previous)
        )

        let snapshot = try await coordinator.collectScan(
            scope: .developerAI
        )

        let focused = try XCTUnwrap(snapshot.applications.first {
            $0.bundleIdentifier == "com.example.focused"
        })
        XCTAssertEqual(focused.associations.count, 1)
        XCTAssertEqual(focused.associations.first?.applicationID, focused.id)
        XCTAssertTrue(snapshot.items.contains {
            $0.url.standardizedFileURL.path
                == detailItem.url.standardizedFileURL.path
        })
    }

    func testSnapshotKeepsOneSharedItemWithAssociationsForBothApplications() async throws {
        let home = try TemporaryTree(files: [
            "Library/Group Containers/TEAM.shared/token.db": 64,
            "Library/Group Containers/TEAM.shared/.hidden-token.db": 17,
            "Library/Application Support/com.openai.chat/state.db": 32,
            "Library/Application Support/com.openai.chat/.hidden-state.db": 19
        ])
        let applicationsDirectory = home.url.appending(
            path: "Applications",
            directoryHint: .isDirectory
        )
        let first = try TestAppBuilder.make(
            in: applicationsDirectory,
            name: "First",
            bundleID: "com.example.first",
            version: "1.0",
            executableBytes: 16
        )
        let second = try TestAppBuilder.make(
            in: applicationsDirectory,
            name: "Second",
            bundleID: "com.example.second",
            version: "1.0",
            executableBytes: 16
        )
        let chatGPT = try TestAppBuilder.make(
            in: applicationsDirectory,
            name: "ChatGPT",
            bundleID: "com.openai.chat",
            version: "1.0",
            executableBytes: 16
        )
        _ = [first, second, chatGPT]
        let identityReader = SharedGroupIdentityReader(
            bundleIdentifiers: ["com.example.first", "com.example.second"]
        )
        let store = InMemorySnapshotStore()
        let coordinator = ScanCoordinator(
            homeDirectory: home.url,
            store: store,
            identityReader: identityReader
        )

        let snapshot = try await coordinator.collectScan()

        let sharedPath = home.url.appending(
            path: "Library/Group Containers/TEAM.shared"
        ).standardizedFileURL.path
        let sharedItems = snapshot.items.filter {
            $0.url.standardizedFileURL.path == sharedPath
        }
        let applications = snapshot.applications.filter {
            ["com.example.first", "com.example.second"].contains(
                $0.bundleIdentifier
            )
        }
        let associations = applications.flatMap(\.associations).filter {
            $0.itemID == sharedItems.first?.id
        }

        XCTAssertEqual(sharedItems.count, 1)
        XCTAssertNil(sharedItems.first?.ownerID)
        XCTAssertEqual(applications.count, 2)
        XCTAssertEqual(associations.count, 2)
        XCTAssertTrue(
            associations.allSatisfy { $0.ownership == .shared }
        )
        XCTAssertEqual(
            identityReader.readApplicationIDs,
            Set(snapshot.applications.map(\.id))
        )
        let snapshotItemIDs = Set(snapshot.items.map(\.id))
        XCTAssertTrue(
            snapshot.applications
                .flatMap(\.associations)
                .allSatisfy { snapshotItemIDs.contains($0.itemID) }
        )
        let chatGPTApplication = try XCTUnwrap(
            snapshot.applications.first {
                $0.bundleIdentifier == "com.openai.chat"
            }
        )
        let chatGPTPath = home.url.appending(
            path: "Library/Application Support/com.openai.chat"
        ).standardizedFileURL.path
        let chatGPTItem = try XCTUnwrap(
            snapshot.items.first {
                $0.url.standardizedFileURL.path == chatGPTPath
            }
        )
        XCTAssertEqual(chatGPTItem.ownerID, chatGPTApplication.id)
        XCTAssertEqual(
            chatGPTApplication.associations.first {
                $0.itemID == chatGPTItem.id
            }?.ownership,
            .owned
        )
        for aggregatePath in [sharedPath, chatGPTPath] {
            XCTAssertEqual(
                snapshot.items.filter {
                    let path = $0.url.standardizedFileURL.path
                    return path == aggregatePath
                        || path.hasPrefix(aggregatePath + "/")
                }.count,
                1
            )
        }

        let aggregateBytes = try XCTUnwrap(sharedItems.first).allocatedSize
            + chatGPTItem.allocatedSize
        let expectedAggregateBytes = try [
            "Library/Group Containers/TEAM.shared/token.db",
            "Library/Group Containers/TEAM.shared/.hidden-token.db",
            "Library/Application Support/com.openai.chat/state.db",
            "Library/Application Support/com.openai.chat/.hidden-state.db"
        ].reduce(Int64(0)) { total, relativePath in
            let values = try home.url.appending(
                path: relativePath
            ).resourceValues(forKeys: [.totalFileAllocatedSizeKey])
            return total + Int64(values.totalFileAllocatedSize ?? 0)
        }
        XCTAssertEqual(
            try XCTUnwrap(sharedItems.first).logicalSize,
            81
        )
        XCTAssertEqual(chatGPTItem.logicalSize, 51)
        XCTAssertEqual(aggregateBytes, expectedAggregateBytes)
        let applicationBytes = snapshot.applications.reduce(Int64(0)) {
            $0 + $1.allocatedSize
        }
        let overview = OverviewProjection(snapshot: snapshot)
        let storage = StorageProjection(snapshot: snapshot)
        XCTAssertEqual(
            overview.analyzedBytes,
            applicationBytes + aggregateBytes
        )
        XCTAssertEqual(
            storage.categories.first {
                $0.category == .application
            }?.allocatedSize,
            aggregateBytes
        )
        XCTAssertNil(
            storage.categories.first { $0.category == .personal }
        )
        XCTAssertTrue(
            snapshot.aiApplications
                .flatMap(\.itemIDs)
                .allSatisfy { snapshotItemIDs.contains($0) }
        )
    }
}

private final class ScanScopeRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var scope: ScanScope?

    var value: ScanScope? {
        lock.withLock { scope }
    }

    func record(_ value: ScanScope) {
        lock.withLock { scope = value }
    }
}

private final class SharedGroupIdentityReader:
    ApplicationIdentityReading,
    @unchecked Sendable
{
    private let bundleIdentifiers: Set<String>
    private let lock = NSLock()
    private var applicationIDs: Set<UUID> = []

    init(bundleIdentifiers: Set<String>) {
        self.bundleIdentifiers = bundleIdentifiers
    }

    var readApplicationIDs: Set<UUID> {
        lock.lock()
        defer { lock.unlock() }
        return applicationIDs
    }

    func read(application: ApplicationRecord) throws -> ApplicationIdentity {
        lock.lock()
        applicationIDs.insert(application.id)
        lock.unlock()

        return ApplicationIdentity(
            applicationID: application.id,
            mainBundleIdentifier: application.bundleIdentifier,
            componentBundleIdentifiers: [],
            teamIdentifier: "TEAM",
            applicationGroups: bundleIdentifiers.contains(
                application.bundleIdentifier ?? ""
            ) ? ["TEAM.shared"] : []
        )
    }
}
