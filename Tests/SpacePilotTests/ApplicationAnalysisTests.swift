import Foundation
import SpacePilotCore
import XCTest
@testable import SpacePilot

@MainActor
final class ApplicationAnalysisTests: XCTestCase {
    private func app(id: UUID, version: String = "1") -> ApplicationRecord {
        ApplicationRecord(id: id, name: "Test", bundleIdentifier: "com.example.test", version: version,
                          url: URL(filePath: "/Applications/Test.app"), executableURL: nil, allocatedSize: 1)
    }

    private func snapshot(_ application: ApplicationRecord) -> ScanSnapshot {
        ScanSnapshot(completedAt: .now, volume: nil, items: [], applications: [application],
                     aiApplications: [], plugins: [], skills: [], coverage: .complete)
    }

    func testOnlyUnchangedInventoryRetainsAnalysisDate() {
        let id = UUID()
        let dates = [id: Date.now]
        let previous = snapshot(app(id: id))
        XCTAssertEqual(AppModel.retainedAnalysisDates(dates, previous: previous, inventory: snapshot(app(id: id))), dates)
        for changed in [app(id: UUID()), app(id: id, version: "2")] {
            XCTAssertTrue(AppModel.retainedAnalysisDates(dates, previous: previous, inventory: snapshot(changed)).isEmpty)
        }
    }

    func testProtectedContainerKeepsSnapshotUntilExplicitRefreshSucceeds() async throws {
        let home = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: home) }
        let store = try SQLiteIndexStore(url: home.appending(path: "test.sqlite"))
        let application = app(id: UUID())
        let initial = snapshot(application)
        let runtime = SpacePilotRuntime(homeDirectory: home, store: store, coordinator: ScanCoordinator { _ in initial })
        let model = AppModel(runtime: runtime, homeDirectory: home, discoverAITools: { _, _ in [] })
        model.latestSnapshot = initial
        let selection = ApplicationProjection(application: application, totalSize: 1, associations: [])
        model.analyzeDetails = { _, _, _, policy in
            if policy == .cachedOnly { throw ContainerReadIssue.needsRefresh }
            throw ContainerReadIssue.inaccessible
        }
        model.analyzeApplication(selection)
        for _ in 0..<200 where model.analyzingApplicationID != nil { try await Task.sleep(for: .milliseconds(10)) }
        XCTAssertEqual(model.containerIssues[application.id], .needsRefresh)
        model.analyzeApplication(selection)
        XCTAssertNil(model.analyzingApplicationID)
        model.retryAnalysis(selection)
        for _ in 0..<200 where model.analyzingApplicationID != nil { try await Task.sleep(for: .milliseconds(10)) }
        XCTAssertEqual(model.containerIssues[application.id], .inaccessible)
        XCTAssertNil(model.applicationAnalysisDates[application.id])
        XCTAssertEqual(model.latestSnapshot?.id, initial.id)
        let saved = try await store.latestSnapshot()
        XCTAssertNil(saved)
        model.analyzeDetails = { _, app, _, policy in
            XCTAssertEqual(policy, .refresh)
            return ApplicationDetailAnalysis(applicationID: app.id, applicationLogicalSize: 7, items: [], associations: [])
        }
        model.retryAnalysis(selection)
        for _ in 0..<200 where model.analyzingApplicationID != nil { try await Task.sleep(for: .milliseconds(10)) }
        XCTAssertNil(model.containerIssues[application.id])
        XCTAssertEqual(model.latestSnapshot?.applications.first?.logicalSize, 7)
    }

    func testManualTimeoutPreventsDuplicateReadsUntilKernelCallReturns() async throws {
        let home = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: home) }
        let store = try SQLiteIndexStore(url: home.appending(path: "test.sqlite"))
        let application = app(id: UUID())
        let initial = snapshot(application)
        let runtime = SpacePilotRuntime(homeDirectory: home, store: store, coordinator: ScanCoordinator { _ in initial })
        let model = AppModel(runtime: runtime, homeDirectory: home, discoverAITools: { _, _ in [] })
        model.latestSnapshot = initial
        model.manualAnalysisTimeout = .milliseconds(50)
        let gate = AnalysisGate()
        let selection = ApplicationProjection(application: application, totalSize: 1, associations: [])
        model.analyzeDetails = { _, app, _, _ in
            await gate.wait()
            return ApplicationDetailAnalysis(applicationID: app.id, items: [], associations: [])
        }
        model.retryAnalysis(selection)
        for _ in 0..<200 where model.analyzingApplicationID != nil { try await Task.sleep(for: .milliseconds(10)) }
        XCTAssertTrue(model.timedOutApplicationIDs.contains(application.id))
        XCTAssertTrue(model.pendingContainerReads.contains(application.id))
        model.retryAnalysis(selection)
        XCTAssertNil(model.analyzingApplicationID)
        await gate.release()
        for _ in 0..<200 where !model.pendingContainerReads.isEmpty { try await Task.sleep(for: .milliseconds(10)) }
        XCTAssertTrue(model.pendingContainerReads.isEmpty)
        XCTAssertEqual(model.latestSnapshot?.id, initial.id)
        model.manualAnalysisTimeout = .seconds(5)
        model.retryAnalysis(selection)
        for _ in 0..<200 where model.analyzingApplicationID != nil { try await Task.sleep(for: .milliseconds(10)) }
        XCTAssertNotNil(model.applicationAnalysisDates[application.id])
    }

    func testBlockedAnalysisTimesOutWithoutSavingAndLateResultCannotReplaceRetry() async throws {
        let home = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: home) }
        let store = try SQLiteIndexStore(url: home.appending(path: "test.sqlite"))
        let application = app(id: UUID())
        let initial = snapshot(application)
        let runtime = SpacePilotRuntime(homeDirectory: home, store: store, coordinator: ScanCoordinator { _ in initial })
        let model = AppModel(runtime: runtime, homeDirectory: home, discoverAITools: { _, _ in [] })
        model.latestSnapshot = initial
        model.automaticAnalysisTimeout = .milliseconds(50)
        let gate = AnalysisGate()
        model.analyzeDetails = { _, app, _, _ in
            await gate.wait()
            return ApplicationDetailAnalysis(applicationID: app.id, applicationLogicalSize: 5, items: [], associations: [])
        }
        let selection = ApplicationProjection(application: application, totalSize: 1, associations: [])
        model.analyzeApplication(selection)
        for _ in 0..<200 where model.analyzingApplicationID != nil { try await Task.sleep(for: .milliseconds(10)) }
        XCTAssertTrue(model.timedOutApplicationIDs.contains(application.id))
        XCTAssertNil(model.analyzingApplicationID)
        XCTAssertEqual(model.latestSnapshot?.id, initial.id)
        let saved = try await store.latestSnapshot()
        XCTAssertNil(saved)
        model.analyzeApplication(selection)
        XCTAssertNil(model.analyzingApplicationID)
        model.analyzeDetails = { _, app, _, _ in
            ApplicationDetailAnalysis(applicationID: app.id, applicationLogicalSize: 7, items: [], associations: [])
        }
        model.retryAnalysis(selection)
        for _ in 0..<200 where model.analyzingApplicationID != nil { try await Task.sleep(for: .milliseconds(10)) }
        XCTAssertTrue(model.timedOutApplicationIDs.isEmpty)
        XCTAssertNotNil(model.applicationAnalysisDates[application.id])
        await gate.release()
        try await Task.sleep(for: .milliseconds(50))
        let final = try await store.latestSnapshot()
        XCTAssertEqual(final?.applications.first?.logicalSize, 7)
        XCTAssertEqual(model.latestSnapshot?.id, final?.id)
    }
}

private actor AnalysisGate {
    private var continuation: CheckedContinuation<Void, Never>?
    private var released = false
    func wait() async {
        if !released { await withCheckedContinuation { continuation = $0 } }
    }
    func release() {
        released = true
        continuation?.resume()
        continuation = nil
    }
}
