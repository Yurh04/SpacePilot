import AppKit
import Foundation
import Observation
import OSLog
import SpacePilotCore
import UniformTypeIdentifiers

@MainActor
@Observable
final class AppModel {
    private static let logger = Logger(subsystem: "com.yurunhao.SpacePilot", category: "runtime")
    var selection: NavigationDestination? = .overview {
        didSet { refreshAIQueryProjection() }
    }
    var searchText = "" {
        didSet { refreshAIQueryProjection() }
    }
    var selectedAIApplicationID: UUID? {
        didSet { refreshAIQueryProjection() }
    }
    var selectedAIApplicationTab: AIApplicationTab = .overview
    var latestSnapshot: ScanSnapshot?
    var projection: AppSnapshotProjection?
    var storageChangeHistory = StorageChangeHistory()
    var storageItemMode: StorageItemMode = .largest
    var storageCategorySelection: StorageCategorySelection = .all
    var cleanupCenterSection: CleanupCenterSection = .recommended
    var aiQueryProjection: AIApplicationQueryProjection?
    var scanStage: ScanStage?
    var scanProgress = 0.0
    var scanMessage = L10n.scanStatus(for: nil)
    var errorMessage: String?
    var blockedCacheReview: BlockedCacheReview?

    struct BlockedCacheReview {
        let message: String
        let available: [ScannedItem]
        let blocked: [ScannedItem]

        init(items: [ScannedItem], runningIDs: Set<UUID>, runningBundles: Set<String> = [],
             runningItemIDs: Set<UUID> = [], applicationNames: String) {
            let groups = Dictionary(grouping: items) { item in
                item.category == .cache && (
                    runningItemIDs.contains(item.id) || item.ownerID.map(runningIDs.contains) == true ||
                    (item.cleanupPolicyScope == .applicationCache &&
                     item.cleanupOwnerIdentifier.map(runningBundles.contains) == true)
                )
            }
            blocked = groups[true] ?? []
            available = groups[false] ?? []
            func detail(_ items: [ScannedItem]) -> String {
                let bytes = items.reduce(Int64(0)) { $0 + $1.allocatedSize }
                return "\(L10n.itemCount(items.count)) · \(ByteCount.string(bytes))"
            }
            message = [
                L10n.quitBeforeCacheCleanup(applicationNames),
                "\(L10n.text(.requiresQuit))  \(detail(blocked))",
                "\(L10n.text(.canReview))  \(detail(available))"
            ].joined(separator: "\n")
        }
    }

    var isScanning = false
    var isBackgroundRefreshing = false
    var isCleaning = false
    var showingCleanupConfirmation = false
    var cleanupCandidates: [CleanupReviewItem] = []
    var latestCleanupTransaction: CleanupTransaction?
    var cleanupHistory: [CleanupTransaction] = []
    var analyzingApplicationID: UUID?
    private(set) var timedOutApplicationIDs = Set<UUID>()
    private(set) var containerIssues: [UUID: ContainerReadIssue] = [:]
    private(set) var pendingContainerReads = Set<UUID>()
    @ObservationIgnored var manualAnalysisTimeout: Duration = .seconds(60)
    @ObservationIgnored var automaticAnalysisTimeout: Duration = .seconds(5)
    @ObservationIgnored var analyzeDetails: @Sendable (SpacePilotRuntime, ApplicationRecord, ScanSnapshot, ContainerReadPolicy) async throws -> ApplicationDetailAnalysis = {
        [index = AppDirectoryIndex(cacheDirectory: FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?.appending(path: "com.yurunhao.SpacePilot/DirectoryStats"))] runtime, application, snapshot, policy in
        try await ApplicationDetailAnalyzer(directoryStats: runtime.store, cache: runtime.store).analyze(
            application: application, homeDirectory: runtime.homeDirectory,
            indexedItems: snapshot.items, indexedAIApplications: snapshot.aiApplications, containerPolicy: policy, appDataIndex: index
        )
    }
    private(set) var appDataReports: [URL: AppDataBreakdown] = [:]
    var applicationAnalysisDates: [UUID: Date] = [:]
    /// Read-only projection of discovered AI tools/assets for the future
    /// management UI. Never mutated by discovery directly; only replaced whole.
    var aiManagementProjection = AIManagementProjection.empty
    /// Capabilities that live in Agent *config files* rather than on disk as
    /// directories: MCP servers, hooks and global instruction files. Kept
    /// separate from `aiManagementProjection` (which describes directory-backed
    /// records) and, like it, only ever replaced whole.
    var aiCapabilities = AICapabilityScanner.Result()
    /// Standalone AI tools installed via pipx / `uv tool` (for example an
    /// `openviking` memory tool). Surfaced under "Other AI tools".
    var pipxAITools: [PipxToolScanner.Tool] = []
    /// Configuration-manager tools (for example CC Switch), evidenced by their
    /// config directory existing on disk. Surfaced under "Other AI tools".
    var configManagerTools: [ConfigManagerScanner.Tool] = []
    var otherAITools: [OtherAIToolRecord] {
        let supporting = AIAgentCache.shared.projection(for: aiManagementProjection.records).cliTools
        return OtherAIToolProjection.tools(
            hooks: aiCapabilities.hooks, mcpServers: aiCapabilities.mcpServers,
            reclassifiedCLIs: SupportingCLIClassifier.classify(cliRecords: supporting, mcpServers: aiCapabilities.mcpServers).otherTools,
            pipxTools: pipxAITools, configManagers: configManagerTools
        )
    }
    var aiAgentStorage: [String: AIAgentStorageSnapshot] = [:]
    var isDiscoveringAITools = false
    /// A read-only error surface for AI discovery. Deliberately separate from
    /// `errorMessage` so a discovery failure never clobbers the main scan error.
    var aiDiscoveryError: String?
    var approvedProjectRoots: [ApprovedProjectRoot] = []
    var approvedProjectRootIssues: [ApprovedProjectRootIssue] = []
    var projectAIAssetSkills: [SkillRecord] = []
    var projectAIAssetPlugins: [PluginRecord] = []
    var projectAIAssetScanIssues: [ProjectAIAssetScanIssue] = []
    var isScanningProjectAIAssets = false
    var projectAIAssetError: String?
    var aiUpdateResults: [AIUpdateAssetKey: UpdateCheckResult] = [:]
    var isCheckingAIUpdates = false
    var aiUpdateError: String?
    /// The user-confirmable execution plan currently presented in the confirm
    /// sheet. Non-nil drives sheet presentation; building it never touches the
    /// network, disk, or a process — it only classifies the current selection.
    var pendingUpdatePlan: UpdateExecutionPlan?
    /// True while the confirmed plan is executing. The sheet stays open and shows
    /// per-step progress; the user can cancel.
    var isExecutingAIUpdates = false
    /// Per-step results from the last confirmed execution, shown in the sheet.
    var aiUpdateExecutionResults: [UpdateExecutionStepResult] = []
    var aiUpdateExecutionError: String?

    var aiUpdateSummary: UpdateCheckSummary {
        UpdateCheckSummary(results: Array(aiUpdateResults.values))
    }

    /// Full in-memory update inventory (assets + fixed execution capabilities).
    /// Built without package receipts so it stays off-disk/off-network; the CLI
    /// execution capabilities (Codex/Aiden/Aider) are attached from the fixed
    /// definition table and are sufficient for the first execution batch.
    private var aiUpdateInventory: AIUpdateAssetInventory {
        AIUpdateAssetBuilder.inventory(
            snapshot: latestSnapshot,
            managementProjection: aiManagementProjection,
            projectSkills: projectAIAssetSkills,
            projectPlugins: projectAIAssetPlugins,
            otherTools: otherAITools
        )
    }

    /// Read-only, in-memory update-asset inventory used purely to build a
    /// selection plan for the UI. It never touches the network or disk (package
    /// receipts are omitted here); those `.package` assets are checked only by
    /// the live update-check worker.
    var aiUpdateAssets: [AIUpdateAsset] {
        aiUpdateInventory.assets
    }

    var isPreparingAIQuery: Bool {
        guard selection == .developerAI,
              !searchText.isEmpty,
              let selectedAIApplicationID else { return false }
        return aiQueryProjection?.applicationID != selectedAIApplicationID
            || aiQueryProjection?.query != searchText
    }

    var canRefreshCurrentView: Bool {
        selection != .history && !isScanning
    }

    var showsScanStatus: Bool {
        isScanning && !isBackgroundRefreshing
    }

    private var scanTask: Task<Void, Never>?
    private var activeScanScope: ScanScope?
    private var analysisGeneration = 0
    private var cleanupTask: Task<Void, Never>?
    private var applicationAnalysisTask: Task<Void, Never>?
    private var analyzedApplicationIDs: Set<UUID> = []
    private var cleanupOperationID: UUID?
    private var projectionWorker: Task<AppSnapshotProjection, Error>?
    private var projectionPublicationTask: Task<Void, Never>?
    private var aiQueryWorker: Task<AIApplicationQueryProjection, Error>?
    private var aiQueryPublicationTask: Task<Void, Never>?
    private var fileSystemMonitor: FileSystemChangeMonitor?
    private var fileSystemChangeReconciler: FileSystemChangeReconciler?
    private var downloadsDirectoryMonitor: FileSystemChangeMonitor?
    private var downloadsDirectoryChangeReconciler: FileSystemChangeReconciler?
    private var applicationDirectoryMonitor: FileSystemChangeMonitor?
    private var applicationDirectoryChangeReconciler: FileSystemChangeReconciler?
    private var pendingAutomaticRefreshScope: ScanScope?
    private var refreshCoverageAfterDiskAccessSettings = false
    private let runtime: SpacePilotRuntime?
    private let approvedProjectRootStore: any ApprovedProjectRootStoring
    private let approvedProjectRootValidator = ApprovedProjectRootValidator()

    // MARK: - AI discovery

    /// Injected discovery function. It receives an immutable snapshot and the
    /// home directory and returns read-only records. It is executed on a
    /// detached, non-MainActor worker; injecting it (rather than calling
    /// `AIToolRegistry` directly) makes publication races deterministically
    /// testable without spawning real processes.
    private let discoverAITools: @Sendable (ScanSnapshot, URL) async throws -> [AIToolRecord]
    /// Home directory used to anchor discovery. In production this mirrors the
    /// runtime's home directory; in tests it is injected directly so discovery
    /// can run without a live runtime.
    private let aiDiscoveryHomeURL: URL?
    /// The off-MainActor worker computing records, and the MainActor task that
    /// awaits it and publishes. Both are cancelled on a new snapshot or explicit
    /// cancellation, mirroring `projectionWorker`/`projectionPublicationTask`.
    /// Carries both halves of one discovery pass — directory-backed records and
    /// config-file capabilities — so they are cancelled together and published
    /// atomically.
    private struct AIDiscoveryResult: Sendable {
        let records: [AIToolRecord]
        let capabilities: AICapabilityScanner.Result
        let pipxTools: [PipxToolScanner.Tool]
        let configManagers: [ConfigManagerScanner.Tool]
        let storage: [String: AIAgentStorageSnapshot]
    }
    private var aiDiscoveryWorker: Task<AIDiscoveryResult, Error>?
    private var aiDiscoveryPublicationTask: Task<Void, Never>?
    /// Monotonically increasing token; only the newest discovery may publish.
    private var aiDiscoveryGeneration = 0
    /// The fingerprint of the last snapshot whose discovery *successfully
    /// published*. Only a completed, still-current pass sets this, so a failed or
    /// cancelled first pass never suppresses a retry for the same inputs.
    private var lastSuccessfulAIDiscoveryFingerprint: AIDiscoveryFingerprint?
    /// Set when the user explicitly refreshes the Developer & AI view; consumed
    /// by the next `apply(snapshot:)` to force a fresh discovery pass.
    private var pendingForceAIDiscovery = false
    private let scanProjectAIAssets: @Sendable ([ApprovedProjectRoot]) async throws -> ProjectAIAssetScanResult
    private var projectAIAssetWorker: Task<ProjectAIAssetScanResult, Error>?
    private var projectAIAssetPublicationTask: Task<Void, Never>?
    private var projectAIAssetGeneration = 0
    private var lastProjectAIAssetFingerprint: ProjectAIAssetFingerprint?
    private let checkAIUpdates: @Sendable (AIUpdateCheckInput) async throws -> [UpdateCheckResult]
    private var aiUpdateWorker: Task<[UpdateCheckResult], Error>?
    private var aiUpdatePublicationTask: Task<Void, Never>?
    private var aiUpdateGeneration = 0
    /// Injected update executor. Receives a fully-resolved, user-confirmed plan
    /// and runs each fixed manager executable off the MainActor. Injecting it
    /// keeps execution tests free of real processes; production wires the safe
    /// `AIUpdateExecutor`.
    private let executeAIUpdates: @Sendable (UpdateExecutionPlan) async -> [UpdateExecutionStepResult]
    private var aiUpdateExecutionTask: Task<Void, Never>?

    init() {
        do {
            runtime = try .live()
        } catch {
            runtime = nil
            errorMessage = error.localizedDescription
        }
        self.discoverAITools = Self.liveAIToolDiscovery
        self.aiDiscoveryHomeURL = runtime?.homeDirectory
        self.approvedProjectRootStore = UserDefaultsApprovedProjectRootStore()
        self.scanProjectAIAssets = Self.liveProjectAIAssetScan
        self.checkAIUpdates = Self.liveAIUpdateCheck
        self.executeAIUpdates = Self.makeLiveAIUpdateExecutor(homeDirectory: runtime?.homeDirectory)
        Task { await loadSavedState() }
    }

    /// Internal initializer used by tests to inject a deterministic discovery
    /// function and skip the live runtime, so publication-race behavior can be
    /// exercised without touching disk or spawning processes.
    init(
        runtime: SpacePilotRuntime?,
        homeDirectory: URL,
        discoverAITools: @escaping @Sendable (ScanSnapshot, URL) async throws -> [AIToolRecord],
        approvedProjectRootStore: any ApprovedProjectRootStoring = InMemoryApprovedProjectRootStore(),
        scanProjectAIAssets: (@Sendable ([ApprovedProjectRoot]) async throws -> ProjectAIAssetScanResult)? = nil,
        checkAIUpdates: (@Sendable (AIUpdateCheckInput) async throws -> [UpdateCheckResult])? = nil,
        executeAIUpdates: (@Sendable (UpdateExecutionPlan) async -> [UpdateExecutionStepResult])? = nil
    ) {
        self.runtime = runtime
        self.aiDiscoveryHomeURL = homeDirectory
        self.discoverAITools = discoverAITools
        self.approvedProjectRootStore = approvedProjectRootStore
        self.scanProjectAIAssets = scanProjectAIAssets ?? Self.liveProjectAIAssetScan
        self.checkAIUpdates = checkAIUpdates ?? Self.liveAIUpdateCheck
        self.executeAIUpdates = executeAIUpdates ?? Self.makeLiveAIUpdateExecutor(homeDirectory: homeDirectory)
    }

    /// The production discovery function: builds a snapshot-backed locator and a
    /// read-only `AIToolRegistry`, then discovers records off the MainActor.
    private static let liveAIToolDiscovery: @Sendable (ScanSnapshot, URL) async throws -> [AIToolRecord] = { snapshot, homeDirectory in
        let locator = SnapshotAIApplicationLocator(snapshot: snapshot)
        let registry = AIToolRegistry(applicationLocator: locator)
        return try await registry.discover(homeDirectory: homeDirectory)
    }

    private static let liveProjectAIAssetScan: @Sendable ([ApprovedProjectRoot]) async throws -> ProjectAIAssetScanResult = { roots in
        try await ProjectAIAssetScanner(skillScanner: SkillScanner()).scan(approvedRoots: roots)
    }

    private static let liveAIUpdateCheck: @Sendable (AIUpdateCheckInput) async throws -> [UpdateCheckResult] = { input in
        guard let snapshot = input.snapshot else { return [] }
        // Re-probe current versions on explicit checks; discovery may predate an
        // update performed in a terminal.
        let registry = AIToolRegistry(
            applicationLocator: SnapshotAIApplicationLocator(snapshot: snapshot)
        )
        let records = try await registry.discover(homeDirectory: input.homeDirectory)
        let packageFacts = try AIToolPackageInventory().installedPackages(homeDirectory: input.homeDirectory)
        let inventory = AIUpdateAssetBuilder.inventory(
            snapshot: input.snapshot,
            managementProjection: AIManagementProjection(records: records),
            projectSkills: input.projectSkills,
            projectPlugins: input.projectPlugins,
            packageFacts: packageFacts,
            otherTools: input.otherTools
        )
        // When the user checks a specific multi-selection, only request the
        // selected supported keys; unsupported keys never produce a request.
        let checkable: [AIUpdateAsset]
        if let selectedKeys = input.selectedKeys {
            checkable = inventory.assets.filter { $0.capability != nil && selectedKeys.contains($0.key) }
        } else {
            checkable = inventory.assets.filter { $0.capability != nil }
        }
        let checked = await AIUpdateChecker().check(checkable)
        let unsupported = inventory.unsupportedResults.filter {
            input.selectedKeys?.contains($0.assetKey) ?? true
        }
        return unsupported + checked
    }

    /// Builds the production update executor bound to a home directory. Uses the
    /// safe `AIUpdateExecutor` with fixed manager locator + installed-version
    /// re-probe. When no home directory is available it degrades to a no-op that
    /// reports every step as `managerUnavailable`, never running anything.
    private static func makeLiveAIUpdateExecutor(
        homeDirectory: URL?
    ) -> @Sendable (UpdateExecutionPlan) async -> [UpdateExecutionStepResult] {
        guard let homeDirectory else {
            return { plan in
                plan.executable.map {
                    UpdateExecutionStepResult(
                        key: $0.key,
                        displayName: $0.displayName,
                        targetVersion: $0.targetVersion,
                        outcome: .managerUnavailable,
                        logSummary: "manager unavailable"
                    )
                }
            }
        }
        return { plan in
            let runner = DefaultCLIProcessRunner()
            let locator = LocalUpdateManagerLocator(homeDirectory: homeDirectory)
            let probe = LocalInstalledVersionProbe(
                runner: runner,
                managerLocator: locator,
                homeDirectory: homeDirectory
            )
            let executor = AIUpdateExecutor(
                runner: runner,
                managerLocator: locator,
                versionProbe: probe,
                homeDirectory: homeDirectory
            )
            return await executor.execute(plan)
        }
    }

    func startScan(
        scope: ScanScope = .applications,
        background: Bool = false
    ) {
        guard let coordinator = runtime?.coordinator else { return }
        if isScanning {
            if isBackgroundRefreshing && !background {
                pendingAutomaticRefreshScope = scope
                scanTask?.cancel()
            }
            return
        }
        if !background {
            errorMessage = nil
        }
        isScanning = true
        isBackgroundRefreshing = background
        activeScanScope = scope
        scanTask = Task(priority: background ? .utility : .userInitiated) {
            do {
                for try await event in coordinator.scan(scope: scope) {
                    guard !Task.isCancelled else { break }
                    if event.stage == .completed, let snapshot = event.snapshot {
                        await updateStorageChangeHistory(
                            for: snapshot,
                            resolvesCoverageGaps: scope == .full
                        )
                    }
                    guard !Task.isCancelled else { break }
                    if event.stage == .completed, scope == .applications, let snapshot = event.snapshot {
                        if background {
                            applicationAnalysisDates = Self.retainedAnalysisDates(
                                applicationAnalysisDates, previous: latestSnapshot, inventory: snapshot
                            )
                        } else {
                            applicationAnalysisTask?.cancel()
                            applicationAnalysisTask = nil
                            analyzingApplicationID = nil
                            timedOutApplicationIDs.removeAll()
                            containerIssues.removeAll()
                            applicationAnalysisDates.removeAll(keepingCapacity: true)
                        }
                        analyzedApplicationIDs.removeAll(keepingCapacity: true)
                    }
                    if background {
                        if event.stage == .completed,
                           let snapshot = event.snapshot {
                            apply(snapshot: snapshot)
                        }
                    } else {
                        scanStage = event.stage
                        scanProgress = event.progress
                        scanMessage = event.message
                        if let snapshot = event.snapshot {
                            apply(snapshot: snapshot)
                        }
                    }
                    Self.logger.info("Scan stage: \(event.stage.rawValue, privacy: .public)")
                }
            } catch is CancellationError {
                if !background {
                    scanMessage = L10n.text(.scanCancelled)
                }
            } catch {
                if !background {
                    errorMessage = error.localizedDescription
                }
                Self.logger.error("Scan failed: \(error.localizedDescription, privacy: .public)")
            }
            isScanning = false
            isBackgroundRefreshing = false
            activeScanScope = nil
            scanTask = nil
            startPendingAutomaticRefreshIfNeeded()
        }
    }

    func cancelScan() {
        scanTask?.cancel()
        // A cancelled scan should not leave an in-flight discovery running; the
        // generation bump ensures a mid-flight worker can never publish.
        cancelAIManagementDiscovery()
    }

    func refreshCurrentView() {
        guard canRefreshCurrentView else { return }
        let scope: ScanScope = switch selection ?? .overview {
        case .overview, .storage:
            .full
        case .applicationCaches:
            switch cleanupCenterSection {
            case .recommended: .full
            case .applicationCaches: .applicationCaches
            case .developerTools: .developerTools
            }
        case .applications:
            .applications
        case .developerAI:
            .developerAI
        case .history:
            .applications
        }
        if scope == .developerAI {
            // An explicit Developer & AI refresh should re-run discovery even if
            // the AI-relevant snapshot inputs look unchanged.
            pendingForceAIDiscovery = true
        }
        startScan(scope: scope)
    }

    func openFullDiskAccessSettings() {
        refreshCoverageAfterDiskAccessSettings = true
        PermissionService().openFullDiskAccessSettings()
    }

    func applicationDidBecomeActive() {
        guard refreshCoverageAfterDiskAccessSettings else { return }
        refreshCoverageAfterDiskAccessSettings = false
        requestAutomaticRefresh(scope: .full)
    }

    func prepareCleanup(items: [ScannedItem]) {
        let eligible = items
            .filter { $0.risk != .managed }
            .map {
                CleanupReviewItem(item: $0, ownership: .owned, evidence: nil)
            }
        prepareCleanup(reviewItems: eligible)
    }

    func prepareApplicationCacheCleanup(items: [ScannedItem]) {
        let running = runningCacheOwners(for: items)
        guard !running.names.isEmpty else { prepareCleanup(items: items); return }
        blockedCacheReview = BlockedCacheReview(
            items: items, runningIDs: running.ids, runningBundles: running.bundles,
            runningItemIDs: running.items, applicationNames: running.names.joined(separator: ", ")
        )
    }

    private func prepareCleanup(reviewItems: [CleanupReviewItem]) {
        let eligible = reviewItems.filter { $0.effectiveRisk != .managed }
        guard !eligible.isEmpty else { return }
        cleanupCandidates = eligible
        latestCleanupTransaction = nil
        showingCleanupConfirmation = true
    }

    func prepareUninstall(application: ApplicationProjection) {
        let record = application.application
        if let bundleID = record.bundleIdentifier,
           !NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).isEmpty {
            errorMessage = L10n.quitBeforeUninstall(record.name)
            return
        }
        prepareCleanup(
            reviewItems: ApplicationUninstallPlanner().cleanupItems(for: application)
        )
    }

    func prepareReset(application: ApplicationProjection) {
        let items = ApplicationUninstallPlanner().resetItems(for: application)
        guard !items.isEmpty else {
            errorMessage = L10n.resetUnavailable(application.application.name)
            return
        }
        prepareCleanup(items: items)
    }

    // Inventory refreshes are frequent and do not refresh on-demand details.
    // Preserve their actual timestamp only for an unchanged app and item set.
    nonisolated static func retainedAnalysisDates(
        _ dates: [UUID: Date], previous: ScanSnapshot?, inventory: ScanSnapshot
    ) -> [UUID: Date] {
        guard !dates.isEmpty, let previous else { return [:] }
        let originals = Dictionary(uniqueKeysWithValues: previous.applications.compactMap { app in
            dates[app.id] == nil ? nil : (app.id, app)
        })
        var retained: [UUID: Date] = [:]
        for app in inventory.applications {
            guard let old = originals[app.id], old.url == app.url,
                  old.bundleIdentifier == app.bundleIdentifier, old.version == app.version,
                  old.allocatedSize == app.allocatedSize,
                  old.associations.map(\.itemID) == app.associations.map(\.itemID) else { continue }
            retained[app.id] = dates[app.id]
        }
        return retained
    }

    func analyzeApplication(_ projection: ApplicationProjection) {
        // Browsing another row must not cancel a user-requested refresh.
        // The view resubmits only its current selection when this read ends.
        if let active = analyzingApplicationID, pendingContainerReads.contains(active) { return }
        guard !timedOutApplicationIDs.contains(projection.id), containerIssues[projection.id] == nil else { return }
        // Coalesce quick re-entry after automatic inventory churn. A manual
        // refresh explicitly clears the timestamp, bypassing this grace period.
        if let date = applicationAnalysisDates[projection.id], (0..<30).contains(-date.timeIntervalSinceNow) {
            return
        }
        guard !analyzedApplicationIDs.contains(projection.id) else { return }
        startDetailAnalysis(projection, policy: .cachedOnly)
    }

    func rebuildContainer(_ projection: ApplicationProjection) {
        startDetailAnalysis(projection, policy: .rebuild)
    }

    func retryAnalysis(_ projection: ApplicationProjection) {
        startDetailAnalysis(projection, policy: .refresh)
    }

    private func startDetailAnalysis(_ projection: ApplicationProjection, policy: ContainerReadPolicy) {
        guard analyzingApplicationID != projection.id, !pendingContainerReads.contains(projection.id),
              let runtime,
              let currentSnapshot = latestSnapshot else {
            return
        }
        if isBackgroundRefreshing {
            // Favor the user's explicit detail analysis over an older automatic
            // refresh already in flight. Re-run that refresh afterwards, when
            // it can preserve the newly saved associations.
            pendingAutomaticRefreshScope = Self.mergedRefreshScope(
                pendingAutomaticRefreshScope,
                activeScanScope ?? .applications
            )
            scanTask?.cancel()
        }
        applicationAnalysisTask?.cancel()
        analysisGeneration += 1
        let generation = analysisGeneration
        let timeout = policy.isManual ? manualAnalysisTimeout : automaticAnalysisTimeout
        if policy.isManual { pendingContainerReads.insert(projection.id) }
        containerIssues.removeValue(forKey: projection.id)
        timedOutApplicationIDs.remove(projection.id)
        analyzingApplicationID = projection.id
        let snapshotID = currentSnapshot.id
        let application = projection.application
        // A synchronous filesystem open can outlive cancellation. Release the UI
        // and pending refreshes without waiting for the kernel call to return.
        let deadline = Task { [weak self] in
            do { try await Task.sleep(for: timeout) } catch { return }
            guard let self, !Task.isCancelled, self.analysisGeneration == generation,
                  self.analyzingApplicationID == application.id else { return }
            self.analysisGeneration += 1
            self.applicationAnalysisTask?.cancel()
            self.applicationAnalysisTask = nil
            self.analyzingApplicationID = nil
            self.timedOutApplicationIDs.insert(application.id)
            self.startPendingAutomaticRefreshIfNeeded()
        }
        applicationAnalysisTask = Task {
            // The deadline releases the UI, but the kernel can still be waiting.
            // Allow a new manual read only once the previous one has unwound.
            defer {
                deadline.cancel()
                if policy.isManual { pendingContainerReads.remove(application.id) }
            }
            do {
                let analysis = try await analyzeDetails(runtime, application, currentSnapshot, policy)
                try Task.checkCancellation()
                let merged = await Self.snapshot(currentSnapshot, applying: analysis)
                guard !Task.isCancelled, analysisGeneration == generation,
                      latestSnapshot?.id == snapshotID,
                      analyzingApplicationID == application.id,
                      let updated = merged else {
                    throw CancellationError()
                }
                deadline.cancel()
                try await runtime.store.save(snapshot: updated)
                guard !Task.isCancelled, analysisGeneration == generation,
                      latestSnapshot?.id == snapshotID else { throw CancellationError() }
                if AppDataProfile(bundleID: application.bundleIdentifier) != nil, policy.isManual {
                    appDataReports[application.url.standardizedFileURL] = analysis.appDataBreakdown
                }
                analyzedApplicationIDs.insert(application.id)
                applicationAnalysisDates[application.id] = .now
                apply(snapshot: updated)
            } catch let issue as ContainerReadIssue {
                if !Task.isCancelled, analysisGeneration == generation, analyzingApplicationID == application.id {
                    containerIssues[application.id] = issue
                }
            } catch is CancellationError {
                Self.logger.info("Application detail analysis cancelled")
            } catch {
                if analysisGeneration == generation, analyzingApplicationID == application.id {
                    errorMessage = error.localizedDescription
                }
                Self.logger.error(
                    "Application detail analysis failed: \(error.localizedDescription, privacy: .public)"
                )
            }
            if analysisGeneration == generation, analyzingApplicationID == application.id {
                analyzingApplicationID = nil
                applicationAnalysisTask = nil
                startPendingAutomaticRefreshIfNeeded()
            }
        }
    }

    func cleanAnalyzedFiles(_ review: FileCleanupReview) async -> String {
        guard let runtime, let snapshot = latestSnapshot, !isCleaning else { return L10n.text(.fileRefused) }
        isCleaning = true
        defer {
            isCleaning = false
            startPendingAutomaticRefreshIfNeeded()
        }
        do {
            let (plan, transaction) = try await review.execute(
                snapshot: snapshot, explanation: L10n.text(review.entries.first?.keeper == nil ? .fileBig : .fileTwins)
            )
            latestCleanupTransaction = transaction
            let moved = transaction.outcomes.filter { $0.status == .movedToTrash }.count
            var message = L10n.movedCount(moved) + " · " + L10n.text(
                transaction.summary == .success ? .fileMovedNote : .filePartialMove
            )
            do {
                try await runtime.store.save(transaction: transaction)
                cleanupHistory = try await runtime.store.cleanupHistory()
                if latestSnapshot?.id == snapshot.id,
                   let updated = await Task.detached(operation: {
                       Self.snapshotAfterCleanup(snapshot, plan: plan, transaction: transaction)
                   }).value, latestSnapshot?.id == snapshot.id {
                    try await runtime.store.save(snapshot: updated)
                    if latestSnapshot?.id == snapshot.id { apply(snapshot: updated) }
                }
            } catch {
                message = L10n.movedCount(moved) + " · " + L10n.text(.fileHistoryError)
            }
            return message
        } catch {
            return L10n.text(.fileRefused)
        }
    }

    func executePreparedCleanup(selectedIDs: Set<UUID>, confirmSensitive: Bool) {
        guard let runtime, let snapshot = latestSnapshot, !isCleaning else { return }
        let candidateItems = cleanupCandidates.map(\.item)
        let candidateIDs = Set(candidateItems.map(\.id))
        let eligibleSelectedIDs = selectedIDs.intersection(candidateIDs)
        let selectedItems = candidateItems.filter {
            eligibleSelectedIDs.contains($0.id)
        }
        let running = runningCacheOwners(for: selectedItems).names
        guard running.isEmpty else {
            errorMessage = L10n.quitBeforeCacheCleanup(running.joined(separator: ", "))
            return
        }
        let sensitiveCandidateIDs = Set(cleanupCandidates.filter {
            $0.effectiveRisk == .sensitive
        }.map(\.id))
        guard !eligibleSelectedIDs.isEmpty else { return }
        let operationID = UUID()
        cleanupOperationID = operationID
        isCleaning = true
        errorMessage = nil
        cleanupTask = Task {
            do {
                let sensitiveIDs = confirmSensitive
                    ? eligibleSelectedIDs.intersection(sensitiveCandidateIDs)
                    : []
                let policy = PathSafetyPolicy(
                    homeDirectory: runtime.homeDirectory,
                    allowedVolumeRoot: URL(fileURLWithPath: "/", isDirectory: true)
                )
                let planningWorker = Task.detached(priority: .userInitiated) {
                    try CleanupPlanner(policy: policy).makePlan(
                        snapshotID: snapshot.id,
                        items: candidateItems,
                        selectedIDs: eligibleSelectedIDs,
                        separatelyConfirmedSensitiveIDs: sensitiveIDs
                    )
                }
                let plan = try await withTaskCancellationHandler {
                    try await planningWorker.value
                } onCancel: {
                    planningWorker.cancel()
                }
                planningWorker.cancel()
                guard !Task.isCancelled,
                      cleanupOperationID == operationID,
                      latestSnapshot?.id == snapshot.id else {
                    throw CancellationError()
                }
                let transaction = try await CleanupExecutor(
                    policy: policy,
                    mover: FileManagerTrashMover(),
                    store: runtime.store
                ).execute(plan: plan)
                guard !Task.isCancelled,
                      cleanupOperationID == operationID else {
                    throw CancellationError()
                }
                latestCleanupTransaction = transaction
                cleanupHistory = try await runtime.store.cleanupHistory()
                Self.logger.info("Cleanup finished: \(transaction.summary.rawValue, privacy: .public)")
                showingCleanupConfirmation = false
                if let updated = Self.snapshotAfterCleanup(
                    snapshot,
                    plan: plan,
                    transaction: transaction
                ) {
                    try await runtime.store.save(snapshot: updated)
                    apply(snapshot: updated)
                }
            } catch is CancellationError {
                Self.logger.info("Cleanup cancelled")
            } catch {
                if cleanupOperationID == operationID {
                    errorMessage = error.localizedDescription
                    Self.logger.error("Cleanup failed: \(error.localizedDescription, privacy: .public)")
                }
            }
            if cleanupOperationID == operationID {
                isCleaning = false
                cleanupTask = nil
                cleanupOperationID = nil
                startPendingAutomaticRefreshIfNeeded()
            }
        }
    }

    private func runningCacheOwners(for items: [ScannedItem]) -> (ids: Set<UUID>, bundles: Set<String>, items: Set<UUID>, names: [String]) {
        let caches = items.filter { $0.category == .cache }
        let ownerIDs = Set(caches.compactMap(\.ownerID))
        let apps = latestSnapshot?.applications ?? []
        var identifiers = Set(caches.compactMap {
            $0.cleanupPolicyScope == .applicationCache ? $0.cleanupOwnerIdentifier : nil
        })
        let owners = projection?.applicationCaches.ownersByItem ?? [:]
        identifiers.formUnion(caches.compactMap { owners[$0.id]?.bundleIdentifier })
        for app in apps where ownerIDs.contains(app.id) {
            if let bundle = app.bundleIdentifier { identifiers.insert(bundle) }
        }
        // Check the recorded cache identity even when the current inventory
        // no longer contains the application or has assigned a new UUID.
        var running = Set<String>()
        var names = Set<String>()
        for bundle in identifiers where !bundle.isEmpty {
            if let process = NSRunningApplication.runningApplications(withBundleIdentifier: bundle).first {
                running.insert(bundle)
                names.insert(process.localizedName ?? bundle)
            }
        }
        let ids = Set(apps.compactMap { app in
            app.bundleIdentifier.map(running.contains) == true ? app.id : nil
        })
        let blocked = Set(caches.compactMap { item in
            owners[item.id]?.bundleIdentifier.map(running.contains) == true ? item.id : nil
        })
        return (ids, running, blocked, names.sorted())
    }

    private func loadSavedState() async {
        guard let runtime else { return }
        loadApprovedProjectRoots()
        do {
            if let snapshot = try await runtime.store.latestSnapshot() {
                apply(snapshot: snapshot)
                try await runtime.store.ensureStorageIndex(snapshot: snapshot)
                _ = try await runtime.store.establishStorageChangeBaselineIfNeeded(
                    snapshot: snapshot
                )
                await refreshCoverageIfPermissionsChanged(snapshot.coverage)
            }
            cleanupHistory = try await runtime.store.cleanupHistory()
            storageChangeHistory = try await runtime.store.storageChangeHistory()
        } catch {
            errorMessage = error.localizedDescription
        }
        let tracker = StorageChangeTracker(root: runtime.homeDirectory, store: runtime.store)
        Task { [weak self] in
            while self != nil && !Task.isCancelled {
                do {
                    let history = try await tracker.sampleCapacity()
                    guard !Task.isCancelled else { return }
                    self?.publishStorageChangeHistory(history)
                } catch {
                    Self.logger.error("Could not record disk capacity")
                }
                do { try await Task.sleep(for: .seconds(900)) } catch { return }
            }
        }
        do {
            try await startStorageMonitoring(runtime: runtime, tracker: tracker)
        } catch {
            Self.logger.error(
                "Could not start storage monitoring: \(error.localizedDescription, privacy: .public)"
            )
        }
    }

    private func refreshCoverageIfPermissionsChanged(_ coverage: ScanCoverage) async {
        guard !coverage.deniedPaths.isEmpty else { return }
        let deniedPaths = coverage.deniedPaths
        let becameReadable = await Task.detached(priority: .utility) {
            PermissionService().hasReadableCoverageChange(deniedPaths: deniedPaths)
        }.value
        guard becameReadable else { return }
        requestAutomaticRefresh(scope: .full)
    }

    private func loadApprovedProjectRoots() {
        do {
            let result = try approvedProjectRootStore.load()
            approvedProjectRoots = result.roots
            approvedProjectRootIssues = result.issues
            startProjectAIAssetScan(force: true)
        } catch {
            approvedProjectRootIssues = [.invalidPayload]
        }
    }

    func addApprovedProjectRoot(_ url: URL) {
        do {
            let roots = try approvedProjectRootValidator.adding(
                url,
                to: approvedProjectRoots,
                homeDirectory: aiDiscoveryHomeURL
            )
            try approvedProjectRootStore.replace(roots)
            approvedProjectRoots = roots
            approvedProjectRootIssues = []
            startProjectAIAssetScan(force: true)
        } catch let error as ApprovedProjectRootMutationError {
            approvedProjectRootIssues = [Self.issue(for: error)]
        } catch {
            approvedProjectRootIssues = [.invalidPayload]
        }
    }

    func removeApprovedProjectRoot(id: String) {
        do {
            let roots = approvedProjectRootValidator.removing(id: id, from: approvedProjectRoots)
            try approvedProjectRootStore.replace(roots)
            approvedProjectRoots = roots
            approvedProjectRootIssues = []
            startProjectAIAssetScan(force: true)
        } catch {
            approvedProjectRootIssues = [.invalidPayload]
        }
    }

    private static func issue(for error: ApprovedProjectRootMutationError) -> ApprovedProjectRootIssue {
        switch error {
        case .filesystemRootRejected: .filesystemRootRejected
        case .homeDirectoryRejected: .homeDirectoryRejected
        case .notDirectory: .notDirectory
        case .unreadableDirectory: .unreadableDirectory
        case .duplicateRoot: .duplicateRoot
        case .overlappingRoot: .overlappingRoot
        }
    }

    private func startStorageMonitoring(
        runtime: SpacePilotRuntime, tracker: StorageChangeTracker
    ) async throws {
        guard fileSystemMonitor == nil else { return }
        let volumeID = FileSystemChangeMonitor.volumeID(
            for: runtime.homeDirectory
        )
        let cursor = try await runtime.store.fileSystemEventCursor(
            volumeID: volumeID
        )
        if cursor == nil {
            try await runtime.store.markAllDirectoryStatsDirty()
        }

        let indexDirectory = runtime.homeDirectory.appending(
            path: "Library/Application Support/SpacePilot",
            directoryHint: .isDirectory
        )
        let monitor = FileSystemChangeMonitor(
            root: runtime.homeDirectory,
            ignoredRoots: [indexDirectory]
        )
        let store = runtime.store
        let logger = Self.logger
        let homeDirectory = runtime.homeDirectory
        let reconciler = FileSystemChangeReconciler(
            root: homeDirectory
        ) { [weak self] batch in
            do {
                if batch.requiresFullInvalidation {
                    try await store.markAllDirectoryStatsDirty()
                } else if !batch.changedPaths.isEmpty {
                    try await store.markDirectoryStatsDirty(
                        changedPaths: batch.changedPaths
                    )
                }
                let history = try await tracker.track(batch)
                if let scope = IncrementalRefreshPlanner.scope(
                    for: batch,
                    homeDirectory: homeDirectory
                ) {
                    await self?.requestAutomaticRefresh(scope: scope)
                }
                await self?.publishStorageChangeHistory(history)
            } catch {
                logger.error(
                    "FSEvents reconciliation failed: \(error.localizedDescription, privacy: .public)"
                )
            }
        }
        let startingEventID = try monitor.start(
            sinceEventID: cursor?.lastEventID
        ) { batch in
            Task {
                await reconciler.submit(batch)
            }
        }
        fileSystemMonitor = monitor
        fileSystemChangeReconciler = reconciler
        startDownloadedInstallerMonitoring(homeDirectory: runtime.homeDirectory)
        startSystemApplicationsMonitoring()
        if cursor == nil {
            let now = Date.now
            let initialCursor = FileSystemEventCursor(
                volumeID: volumeID,
                lastEventID: startingEventID,
                lastReconciledAt: now
            )
            if let snapshot = latestSnapshot,
               now.timeIntervalSince(snapshot.completedAt) > 60 {
                try await store.recordStorageChangeUpdate(
                    entries: [],
                    states: [],
                    removedPaths: [],
                    gap: .init(
                        startedAt: snapshot.completedAt,
                        endedAt: now,
                        reason: "Change tracking began after the saved snapshot"
                    ),
                    cursor: initialCursor
                )
                storageChangeHistory = try await store.storageChangeHistory()
            } else {
                try await store.save(fileSystemEventCursor: initialCursor)
            }
        }
    }

    private func startDownloadedInstallerMonitoring(homeDirectory: URL) {
        guard downloadsDirectoryMonitor == nil else { return }
        let downloadsDirectory = homeDirectory.appending(
            path: "Downloads",
            directoryHint: .isDirectory
        )
        guard FileManager.default.fileExists(atPath: downloadsDirectory.path) else {
            return
        }

        let reconciler = FileSystemChangeReconciler(
            root: downloadsDirectory
        ) { [weak self] batch in
            guard DownloadedInstallerRefreshPlanner.shouldRefresh(
                for: batch,
                downloadsDirectory: downloadsDirectory
            ) else { return }
            await self?.requestAutomaticRefresh(scope: .applications)
        }
        let monitor = FileSystemChangeMonitor(root: downloadsDirectory)
        do {
            try monitor.start(sinceEventID: nil) { batch in
                Task {
                    await reconciler.submit(batch)
                }
            }
            downloadsDirectoryMonitor = monitor
            downloadsDirectoryChangeReconciler = reconciler
        } catch {
            Self.logger.error(
                "Could not monitor Downloads: \(error.localizedDescription, privacy: .public)"
            )
        }
    }

    private func startSystemApplicationsMonitoring() {
        guard applicationDirectoryMonitor == nil else { return }
        let applicationsDirectory = URL(
            fileURLWithPath: "/Applications",
            isDirectory: true
        )
        guard FileManager.default.fileExists(atPath: applicationsDirectory.path) else {
            return
        }

        let reconciler = FileSystemChangeReconciler(
            root: applicationsDirectory
        ) { [weak self] _ in
            await self?.requestAutomaticRefresh(scope: .applications)
        }
        let monitor = FileSystemChangeMonitor(root: applicationsDirectory)
        do {
            try monitor.start(sinceEventID: nil) { batch in
                Task {
                    await reconciler.submit(batch)
                }
            }
            applicationDirectoryMonitor = monitor
            applicationDirectoryChangeReconciler = reconciler
        } catch {
            Self.logger.error(
                "Could not monitor /Applications: \(error.localizedDescription, privacy: .public)"
            )
        }
    }

    private func publishStorageChangeHistory(_ history: StorageChangeHistory) {
        storageChangeHistory = history
    }

    private func updateStorageChangeHistory(
        for snapshot: ScanSnapshot,
        resolvesCoverageGaps: Bool
    ) async {
        guard let runtime else { return }
        do {
            let established = try await runtime.store.establishStorageChangeBaselineIfNeeded(
                snapshot: snapshot
            )
            if !established, resolvesCoverageGaps {
                try await runtime.store.calibrateStorageChangeBaseline(
                    snapshot: snapshot
                )
                try await runtime.store.resolveOpenStorageChangeGaps(
                    at: snapshot.completedAt
                )
            }
            if !established, let volume = snapshot.volume {
                try await runtime.store.recordDiskSpaceObservation(.init(
                    observedAt: snapshot.completedAt,
                    totalCapacity: volume.totalCapacity,
                    availableCapacity: volume.availableCapacity
                ))
            }
            storageChangeHistory = try await runtime.store.storageChangeHistory()
        } catch {
            Self.logger.error(
                "Could not update storage change history: \(error.localizedDescription, privacy: .public)"
            )
        }
    }

    private func requestAutomaticRefresh(scope: ScanScope) {
        guard latestSnapshot != nil else { return }
        if isScanning || isCleaning || applicationAnalysisTask != nil {
            pendingAutomaticRefreshScope = Self.mergedRefreshScope(
                pendingAutomaticRefreshScope,
                scope
            )
            return
        }
        startScan(scope: scope, background: true)
    }

    private func startPendingAutomaticRefreshIfNeeded() {
        guard !isScanning, !isCleaning, applicationAnalysisTask == nil,
              let scope = pendingAutomaticRefreshScope else { return }
        pendingAutomaticRefreshScope = nil
        startScan(scope: scope, background: true)
    }

    private static func mergedRefreshScope(
        _ current: ScanScope?,
        _ incoming: ScanScope
    ) -> ScanScope {
        guard let current else { return incoming }
        if current == .full || incoming == .full {
            return .full
        }
        if current == .applicationCaches || incoming == .applicationCaches {
            return current == incoming ? .applicationCaches : .full
        }
        if current == .developerTools || incoming == .developerTools {
            return current == incoming ? .developerTools : .full
        }
        if current == .developerAI || incoming == .developerAI {
            return .developerAI
        }
        return .applications
    }

    private nonisolated static func snapshotAfterCleanup(
        _ snapshot: ScanSnapshot,
        plan: CleanupPlan,
        transaction: CleanupTransaction
    ) -> ScanSnapshot? {
        let movedCandidateIDs = Set(transaction.outcomes.compactMap {
            $0.status == .movedToTrash ? $0.candidateID : nil
        })
        let movedCandidates = plan.candidates.filter {
            movedCandidateIDs.contains($0.id)
        }
        guard !movedCandidates.isEmpty else { return nil }

        let movedRoots = movedCandidates.map {
            $0.url.standardizedFileURL.resolvingSymlinksInPath().path
        }
        func wasMoved(_ url: URL) -> Bool {
            let path = url.standardizedFileURL.resolvingSymlinksInPath().path
            return movedRoots.contains {
                path == $0 || path.hasPrefix($0 + "/")
            }
        }

        let remainingItems = snapshot.items.filter { !wasMoved($0.url) }
        let remainingItemIDs = Set(remainingItems.map(\.id))
        let applications: [ApplicationRecord] = snapshot.applications.compactMap { application in
            guard !wasMoved(application.url) else { return nil }
            return ApplicationRecord(
                id: application.id,
                name: application.name,
                bundleIdentifier: application.bundleIdentifier,
                version: application.version,
                url: application.url,
                executableURL: application.executableURL,
                allocatedSize: application.allocatedSize,
                logicalSize: application.logicalSize,
                lastUsedDate: application.lastUsedDate,
                associations: application.associations.filter {
                    remainingItemIDs.contains($0.itemID)
                }
            )
        }
        let aiApplications: [AIApplicationRecord] = snapshot.aiApplications.compactMap { application in
            if let applicationURL = application.applicationURL,
               wasMoved(applicationURL) {
                return nil
            }
            return AIApplicationRecord(
                id: application.id,
                name: application.name,
                bundleIdentifier: application.bundleIdentifier,
                applicationURL: application.applicationURL,
                rootURLs: application.rootURLs.filter { !wasMoved($0) },
                itemIDs: application.itemIDs.intersection(remainingItemIDs),
                pluginIDs: application.pluginIDs,
                skillIDs: application.skillIDs,
                applicationAllocatedSize: application.applicationAllocatedSize,
                supportLevel: application.supportLevel
            )
        }
        let categoryByItemID = Dictionary(
            uniqueKeysWithValues: snapshot.items.map { ($0.id, $0.category) }
        )
        var aggregates = Dictionary(
            uniqueKeysWithValues: (snapshot.categoryAggregates ?? []).map {
                ($0.category, $0)
            }
        )
        for candidate in movedCandidates {
            guard let category = categoryByItemID[candidate.itemID],
                  let aggregate = aggregates[category] else { continue }
            aggregates[category] = CategoryAggregate(
                category: category,
                allocatedSize: max(0, aggregate.allocatedSize - candidate.allocatedSize),
                itemCount: max(0, aggregate.itemCount - 1)
            )
        }
        return ScanSnapshot(
            completedAt: .now,
            volume: (try? VolumeScanner().scan()) ?? snapshot.volume,
            items: remainingItems,
            applications: applications,
            aiApplications: aiApplications,
            plugins: snapshot.plugins,
            skills: snapshot.skills,
            coverage: snapshot.coverage,
            pluginDiagnostics: snapshot.pluginDiagnostics,
            categoryAggregates: aggregates.isEmpty
                ? snapshot.categoryAggregates
                : Array(aggregates.values)
        )
    }

    nonisolated private static func snapshot(
        _ snapshot: ScanSnapshot,
        applying analysis: ApplicationDetailAnalysis
    ) async -> ScanSnapshot? {
        guard let target = snapshot.applications.first(where: {
            $0.id == analysis.applicationID
        }) else {
            return nil
        }
        let oldTargetItemIDs = Set(target.associations.map(\.itemID))
        let otherApplicationItemIDs = Set(
            snapshot.applications
                .filter { $0.id != target.id }
                .flatMap(\.associations)
                .map(\.itemID)
        )
        let aiItemIDs = Set(snapshot.aiApplications.flatMap(\.itemIDs))
        let protectedItemIDs = otherApplicationItemIDs.union(aiItemIDs)
        var items = snapshot.items.filter {
            !oldTargetItemIDs.contains($0.id)
                || protectedItemIDs.contains($0.id)
        }
        var itemIndexByPath = Dictionary(
            items.enumerated().map {
                ($0.element.url.standardizedFileURL.path, $0.offset)
            },
            uniquingKeysWith: { first, _ in first }
        )
        var itemIDByAnalysisItemID = Dictionary(
            uniqueKeysWithValues: items.map { ($0.id, $0.id) }
        )

        for item in analysis.items {
            let path = item.url.standardizedFileURL.path
            if let existingIndex = itemIndexByPath[path] {
                let existing = items[existingIndex]
                itemIDByAnalysisItemID[item.id] = existing.id
                if otherApplicationItemIDs.contains(existing.id) {
                    items[existingIndex] = ScannedItem(
                        id: existing.id,
                        url: existing.url,
                        logicalSize: max(
                            existing.logicalSize,
                            item.logicalSize
                        ),
                        allocatedSize: max(
                            existing.allocatedSize,
                            item.allocatedSize
                        ),
                        creationDate: existing.creationDate,
                        modificationDate: item.modificationDate
                            ?? existing.modificationDate,
                        resourceIdentifier: item.resourceIdentifier
                            ?? existing.resourceIdentifier,
                        category: existing.category,
                        risk: max(existing.risk, item.risk),
                        ownerID: nil,
                        explanation: existing.explanation
                    )
                }
                continue
            }
            itemIndexByPath[path] = items.count
            itemIDByAnalysisItemID[item.id] = item.id
            items.append(item)
        }

        let associations = analysis.associations.compactMap {
            association -> ArtifactAssociation? in
            guard let itemID = itemIDByAnalysisItemID[
                association.itemID
            ] else {
                return nil
            }
            let isShared = otherApplicationItemIDs.contains(itemID)
            return ArtifactAssociation(
                itemID: itemID,
                applicationID: target.id,
                evidence: association.evidence,
                confidence: association.confidence,
                risk: association.risk,
                ownership: isShared ? .shared : association.ownership
            )
        }
        let applications = snapshot.applications.map { application in
            guard application.id == target.id else { return application }
            return ApplicationRecord(
                id: application.id,
                name: application.name,
                bundleIdentifier: application.bundleIdentifier,
                version: application.version,
                url: application.url,
                executableURL: application.executableURL,
                allocatedSize: application.allocatedSize,
                logicalSize: analysis.applicationLogicalSize ?? application.logicalSize,
                lastUsedDate: application.lastUsedDate,
                associations: associations
            )
        }
        return ScanSnapshot(
            completedAt: .now,
            volume: snapshot.volume,
            items: items,
            applications: applications,
            aiApplications: snapshot.aiApplications,
            plugins: snapshot.plugins,
            skills: snapshot.skills,
            coverage: snapshot.coverage,
            pluginDiagnostics: snapshot.pluginDiagnostics,
            categoryAggregates: updatedCategoryAggregates(
                previous: snapshot,
                items: items
            )
        ).compacted()
    }

    nonisolated private static func updatedCategoryAggregates(
        previous snapshot: ScanSnapshot,
        items: [ScannedItem]
    ) -> [CategoryAggregate]? {
        guard let previous = snapshot.categoryAggregates else {
            return nil
        }
        let oldItems = Dictionary(
            uniqueKeysWithValues: snapshot.items.map { ($0.id, $0) }
        )
        let newItems = Dictionary(
            uniqueKeysWithValues: items.map { ($0.id, $0) }
        )
        var aggregates = Dictionary(
            uniqueKeysWithValues: previous.map { ($0.category, $0) }
        )
        for item in oldItems.values where newItems[item.id] == nil {
            let current = aggregates[item.category]
                ?? CategoryAggregate(
                    category: item.category,
                    allocatedSize: 0,
                    itemCount: 0
                )
            aggregates[item.category] = CategoryAggregate(
                category: item.category,
                allocatedSize: max(
                    0,
                    current.allocatedSize - item.allocatedSize
                ),
                itemCount: max(0, current.itemCount - 1)
            )
        }
        for item in newItems.values where oldItems[item.id] == nil {
            let current = aggregates[item.category]
                ?? CategoryAggregate(
                    category: item.category,
                    allocatedSize: 0,
                    itemCount: 0
                )
            aggregates[item.category] = CategoryAggregate(
                category: item.category,
                allocatedSize: current.allocatedSize + item.allocatedSize,
                itemCount: current.itemCount + 1
            )
        }
        return Array(aggregates.values)
    }

    private func apply(snapshot: ScanSnapshot) {
        latestSnapshot = snapshot
        cancelAIQueryProjection()
        projectionPublicationTask?.cancel()
        projectionWorker?.cancel()

        startAIManagementDiscovery(for: snapshot, force: consumePendingForceAIDiscovery())

        let worker = Task.detached(priority: .userInitiated) { [snapshot] in
            try AppSnapshotProjection.build(snapshot: snapshot)
        }
        projectionWorker = worker
        projectionPublicationTask = Task { [weak self] in
            do {
                let result = try await worker.value
                guard let self,
                      !Task.isCancelled,
                      self.latestSnapshot?.id == result.snapshotID else { return }
                self.projection = result
                self.refreshAIQueryProjection()
            } catch is CancellationError {
                return
            } catch {
                guard let self, self.latestSnapshot?.id == snapshot.id else { return }
                self.errorMessage = error.localizedDescription
            }
        }
    }

    private func refreshAIQueryProjection() {
        cancelAIQueryProjection()
        guard selection == .developerAI,
              let projection,
              let selectedAIApplicationID,
              let application = projection.developerAI.applications.first(where: {
                  $0.id == selectedAIApplicationID
              }) else { return }

        let query = searchText
        if query.isEmpty {
            aiQueryProjection = try? AIApplicationQueryProjection.build(
                application: application,
                query: query
            )
            return
        }

        let snapshotID = projection.snapshotID
        let worker = Task.detached(priority: .userInitiated) { [application, query] in
            try AIApplicationQueryProjection.build(application: application, query: query)
        }
        aiQueryWorker = worker
        aiQueryPublicationTask = Task { [weak self] in
            do {
                let result = try await worker.value
                guard let self,
                      !Task.isCancelled,
                      self.projection?.snapshotID == snapshotID,
                      self.selectedAIApplicationID == result.applicationID,
                      self.searchText == result.query else { return }
                self.aiQueryProjection = result
            } catch is CancellationError {
                return
            } catch {
                return
            }
        }
    }

    private func cancelAIQueryProjection() {
        aiQueryProjection = nil
        aiQueryPublicationTask?.cancel()
        aiQueryWorker?.cancel()
    }

    // MARK: - AI management discovery

    /// Reads and clears the one-shot "force discovery" request.
    private func consumePendingForceAIDiscovery() -> Bool {
        defer { pendingForceAIDiscovery = false }
        return pendingForceAIDiscovery
    }

    /// Launches read-only AI-tool discovery for a snapshot. The old pass (worker
    /// and its publication task) is always cancelled first. When `force` is false
    /// and the AI-relevant inputs are unchanged from the last launched pass,
    /// discovery is skipped so routine (for example, storage) refreshes don't
    /// re-run CLI probes.
    ///
    /// Work runs on a detached, non-MainActor worker so directory probes and the
    /// definition loop never block the UI; the detached closure captures only
    /// `Sendable` values (snapshot, home, the discover function), never `self`.
    /// Publication stays on the MainActor and is guarded three ways: the task
    /// must not be cancelled, the generation must still be current, and
    /// `latestSnapshot.id` must still match the captured snapshot. That guarantees
    /// a stale pass can never overwrite results from a newer snapshot.
    private func startAIManagementDiscovery(for snapshot: ScanSnapshot, force: Bool) {
        guard let homeDirectory = aiDiscoveryHomeURL else { return }
        let fingerprint = AIDiscoveryFingerprint(snapshot: snapshot)
        if !force,
           isDiscoveringAITools == false,
           lastSuccessfulAIDiscoveryFingerprint == fingerprint {
            // Inputs unchanged since a successful pass and none in flight: keep
            // existing results.
            return
        }

        aiDiscoveryPublicationTask?.cancel()
        aiDiscoveryWorker?.cancel()
        aiDiscoveryGeneration &+= 1
        let generation = aiDiscoveryGeneration
        let snapshotID = snapshot.id
        isDiscoveringAITools = true
        aiDiscoveryError = nil

        let discover = discoverAITools
        let worker = Task.detached(priority: .utility) { [snapshot, homeDirectory, discover] in
            // Config-file capabilities are scanned on the same background pass as
            // directory discovery so both land in one atomic publication; a
            // partially-updated pane would otherwise be visible between passes.
            async let records = try await discover(snapshot, homeDirectory)
            let capabilities = AICapabilityScanner().scan(homeDirectory: homeDirectory)
            let pipxTools = PipxToolScanner().scan(homeDirectory: homeDirectory)
            let configManagers = ConfigManagerScanner().scan(homeDirectory: homeDirectory)
            let discovered = try await records
            let agents = AIAgentProjection(records: discovered)
            let storage = try AIAgentStorageScanner(access: LocalFileSystemAccess()).scan(
                agents: agents.localAgents + agents.remoteAgents
            )
            return AIDiscoveryResult(
                records: discovered, capabilities: capabilities, pipxTools: pipxTools,
                configManagers: configManagers, storage: storage
            )
        }
        aiDiscoveryWorker = worker
        aiDiscoveryPublicationTask = Task { [weak self] in
            do {
                let result = try await worker.value
                guard let self,
                      !Task.isCancelled,
                      self.aiDiscoveryGeneration == generation,
                      self.latestSnapshot?.id == snapshotID else { return }
                self.aiManagementProjection = AIManagementProjection(records: result.records)
                self.aiCapabilities = result.capabilities
                self.pipxAITools = result.pipxTools
                self.configManagerTools = result.configManagers
                self.aiAgentStorage = result.storage
                // Record success only now, so a failed/cancelled pass never marks
                // these inputs as covered and a retry stays possible.
                self.lastSuccessfulAIDiscoveryFingerprint = fingerprint
                self.isDiscoveringAITools = false
                self.aiDiscoveryWorker = nil
                self.aiDiscoveryPublicationTask = nil
            } catch is CancellationError {
                // Superseded or cancelled: leave state (including fingerprint) for
                // the newer pass to own; the same inputs may retry later.
                return
            } catch {
                guard let self,
                      self.aiDiscoveryGeneration == generation,
                      self.latestSnapshot?.id == snapshotID else { return }
                // Surface as a discovery-only error; never clobber the main scan
                // error, never clear a still-valid prior projection, and do not
                // mark the fingerprint successful so the same inputs can retry.
                self.aiDiscoveryError = error.localizedDescription
                self.isDiscoveringAITools = false
                self.aiDiscoveryWorker = nil
                self.aiDiscoveryPublicationTask = nil
                Self.logger.error(
                    "AI tool discovery failed: \(error.localizedDescription, privacy: .public)"
                )
            }
        }
    }

    /// Cancels any in-flight discovery and invalidates its generation, so a
    /// worker that is mid-flight can never publish after cancellation.
    private func cancelAIManagementDiscovery() {
        aiDiscoveryPublicationTask?.cancel()
        aiDiscoveryWorker?.cancel()
        aiDiscoveryPublicationTask = nil
        aiDiscoveryWorker = nil
        aiDiscoveryGeneration &+= 1
        isDiscoveringAITools = false
    }

    func checkAIUpdatesNow() {
        startAIUpdateCheck(selectedKeys: nil)
    }

    /// Checks updates for a specific multi-selection of stable asset keys. Only
    /// the selected supported keys produce network requests; results are merged
    /// into any existing results rather than replacing the whole table.
    func checkAIUpdatesForSelection(_ keys: Set<AIUpdateAssetKey>) {
        guard !keys.isEmpty else { return }
        startAIUpdateCheck(selectedKeys: keys)
    }

    private func startAIUpdateCheck(selectedKeys: Set<AIUpdateAssetKey>?) {
        guard !isCheckingAIUpdates,
              let homeDirectory = aiDiscoveryHomeURL else { return }
        let input = AIUpdateCheckInput(
            snapshot: latestSnapshot,
            managementProjection: aiManagementProjection,
            projectSkills: projectAIAssetSkills,
            projectPlugins: projectAIAssetPlugins,
            homeDirectory: homeDirectory,
            otherTools: otherAITools,
            selectedKeys: selectedKeys
        )
        let fingerprint = AIUpdateCheckFingerprint(input: input)
        aiUpdatePublicationTask?.cancel()
        aiUpdateWorker?.cancel()
        aiUpdateGeneration &+= 1
        let generation = aiUpdateGeneration
        isCheckingAIUpdates = true
        aiUpdateError = nil

        let check = checkAIUpdates
        let worker = Task.detached(priority: .utility) { [input, check] in
            try await check(input)
        }
        aiUpdateWorker = worker
        aiUpdatePublicationTask = Task { [weak self] in
            do {
                let results = try await worker.value
                guard let self,
                      !Task.isCancelled,
                      self.aiUpdateGeneration == generation,
                      AIUpdateCheckFingerprint(input: self.currentAIUpdateCheckInput(homeDirectory: homeDirectory, selectedKeys: selectedKeys)) == fingerprint else { return }
                if selectedKeys == nil {
                    self.aiUpdateResults = Dictionary(uniqueKeysWithValues: results.map { ($0.assetKey, $0) })
                } else {
                    // Merge a selective check into existing results so previously
                    // checked keys are preserved.
                    var merged = self.aiUpdateResults
                    for result in results { merged[result.assetKey] = result }
                    self.aiUpdateResults = merged
                }
                self.isCheckingAIUpdates = false
                self.aiUpdateWorker = nil
                self.aiUpdatePublicationTask = nil
            } catch is CancellationError {
                return
            } catch {
                guard let self,
                      self.aiUpdateGeneration == generation,
                      AIUpdateCheckFingerprint(input: self.currentAIUpdateCheckInput(homeDirectory: homeDirectory, selectedKeys: selectedKeys)) == fingerprint else { return }
                self.aiUpdateError = error.localizedDescription
                self.isCheckingAIUpdates = false
                self.aiUpdateWorker = nil
                self.aiUpdatePublicationTask = nil
            }
        }
    }

    func cancelAIUpdateCheck() {
        aiUpdatePublicationTask?.cancel()
        aiUpdateWorker?.cancel()
        aiUpdatePublicationTask = nil
        aiUpdateWorker = nil
        aiUpdateGeneration &+= 1
        isCheckingAIUpdates = false
    }

    /// Builds a user-confirmable execution plan for a multi-selection and opens
    /// the confirmation sheet. This is pure classification: it never starts a
    /// process, contacts the network, or writes anything. Even a selection that
    /// resolves to zero executable steps still presents the sheet so the user
    /// sees per-item "cannot update" reasons instead of a dead button.
    func prepareAIUpdateExecution(_ keys: Set<AIUpdateAssetKey>) {
        guard !keys.isEmpty else { return }
        let inventory = aiUpdateInventory
        pendingUpdatePlan = UpdateExecutionPlan(
            selectedKeys: keys,
            assets: inventory.assets,
            executionCapabilities: inventory.executionCapabilities,
            results: aiUpdateResults
        )
        aiUpdateExecutionResults = []
        aiUpdateExecutionError = nil
    }

    /// Dismisses the confirmation sheet with zero side effects when no execution
    /// is in flight; cancels an in-flight execution otherwise.
    func cancelAIUpdateExecution() {
        aiUpdateExecutionTask?.cancel()
        aiUpdateExecutionTask = nil
        isExecutingAIUpdates = false
        pendingUpdatePlan = nil
    }

    /// Runs the currently-pending plan after the user confirms. Only the
    /// `executable` items run; skipped items were already surfaced in the sheet.
    /// Execution happens off the MainActor via the injected executor; results are
    /// published back for display. Nothing runs if there is no executable step.
    func confirmAIUpdateExecution() {
        guard let plan = pendingUpdatePlan, plan.hasExecutable, !isExecutingAIUpdates else { return }
        isExecutingAIUpdates = true
        aiUpdateExecutionError = nil
        aiUpdateExecutionResults = []
        let execute = executeAIUpdates
        aiUpdateExecutionTask = Task { [weak self] in
            let results = await execute(plan)
            guard let self, !Task.isCancelled else { return }
            self.aiUpdateExecutionResults = results
            self.isExecutingAIUpdates = false
            self.aiUpdateExecutionTask = nil
            // Reflect confirmed successes into the check results so the status
            // columns update without requiring a fresh network check.
            for result in results {
                if case .succeeded(let installed) = result.outcome,
                   let previous = self.aiUpdateResults[result.key] {
                    self.aiUpdateResults[result.key] = UpdateCheckResult(
                        assetKey: previous.assetKey,
                        displayName: previous.displayName,
                        localVersion: VersionEvidenceResolver.resolve([
                            VersionEvidence(version: installed, source: .cliProbe, confidence: .high)
                        ]),
                        latestVersion: installed,
                        status: .upToDate,
                        checkedAt: Date(),
                        failure: nil
                    )
                }
            }
            if let snapshot = self.latestSnapshot {
                self.startAIManagementDiscovery(for: snapshot, force: true)
            }
        }
    }

    private func currentAIUpdateCheckInput(homeDirectory: URL, selectedKeys: Set<AIUpdateAssetKey>? = nil) -> AIUpdateCheckInput {
        AIUpdateCheckInput(
            snapshot: latestSnapshot,
            managementProjection: aiManagementProjection,
            projectSkills: projectAIAssetSkills,
            projectPlugins: projectAIAssetPlugins,
            homeDirectory: homeDirectory,
            otherTools: otherAITools,
            selectedKeys: selectedKeys
        )
    }

    private func startProjectAIAssetScan(force: Bool) {
        let roots = approvedProjectRoots
        let fingerprint = ProjectAIAssetFingerprint(roots: roots)
        if !force,
           isScanningProjectAIAssets == false,
           lastProjectAIAssetFingerprint == fingerprint {
            return
        }
        projectAIAssetPublicationTask?.cancel()
        projectAIAssetWorker?.cancel()
        projectAIAssetGeneration &+= 1
        let generation = projectAIAssetGeneration
        if roots.isEmpty {
            projectAIAssetSkills = []
            projectAIAssetPlugins = []
            projectAIAssetScanIssues = []
            projectAIAssetError = nil
            isScanningProjectAIAssets = false
            lastProjectAIAssetFingerprint = fingerprint
            return
        }
        isScanningProjectAIAssets = true
        projectAIAssetError = nil
        let scanner = scanProjectAIAssets
        let worker = Task.detached(priority: .utility) { [roots, scanner] in
            try await scanner(roots)
        }
        projectAIAssetWorker = worker
        projectAIAssetPublicationTask = Task { [weak self] in
            do {
                let result = try await worker.value
                guard let self,
                      !Task.isCancelled,
                      self.projectAIAssetGeneration == generation,
                      ProjectAIAssetFingerprint(roots: self.approvedProjectRoots) == fingerprint else { return }
                self.projectAIAssetSkills = result.skills
                self.projectAIAssetPlugins = result.plugins
                self.projectAIAssetScanIssues = result.issues
                self.projectAIAssetError = nil
                self.isScanningProjectAIAssets = false
                self.lastProjectAIAssetFingerprint = fingerprint
                self.projectAIAssetWorker = nil
                self.projectAIAssetPublicationTask = nil
            } catch is CancellationError {
                return
            } catch {
                guard let self,
                      self.projectAIAssetGeneration == generation,
                      ProjectAIAssetFingerprint(roots: self.approvedProjectRoots) == fingerprint else { return }
                self.projectAIAssetError = error.localizedDescription
                self.isScanningProjectAIAssets = false
                self.projectAIAssetWorker = nil
                self.projectAIAssetPublicationTask = nil
            }
        }
    }

    #if DEBUG
    /// Test-only seam: drives a snapshot through the same `apply(snapshot:)`
    /// entry point production uses, optionally forcing a fresh discovery pass,
    /// then awaits the current discovery pass (worker + publication) so races can
    /// be asserted deterministically. Never used in production.
    func applySnapshotForTesting(_ snapshot: ScanSnapshot, force: Bool = false) async {
        pendingForceAIDiscovery = force
        apply(snapshot: snapshot)
        await aiDiscoveryPublicationTask?.value
    }

    /// Test-only seam: applies a snapshot without awaiting discovery, so a slow
    /// or gated pass can be left in flight while a newer snapshot is applied. It
    /// returns the publication task for the pass it started (if any) so a test
    /// can deterministically await that specific pass finishing.
    @discardableResult
    func startForTesting(_ snapshot: ScanSnapshot, force: Bool = false) -> Task<Void, Never>? {
        pendingForceAIDiscovery = force
        apply(snapshot: snapshot)
        return aiDiscoveryPublicationTask
    }

    func addApprovedProjectRootForTesting(_ url: URL) async {
        addApprovedProjectRoot(url)
        await projectAIAssetPublicationTask?.value
    }

    func checkAIUpdatesForTesting() async {
        checkAIUpdatesNow()
        await aiUpdatePublicationTask?.value
    }

    @discardableResult
    func startAIUpdateCheckForTesting() -> Task<Void, Never>? {
        checkAIUpdatesNow()
        return aiUpdatePublicationTask
    }
    #endif

    func exportDiagnostics() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "SpacePilot-Diagnostics.json"
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try DiagnosticReport(
                snapshot: latestSnapshot,
                cleanupTransactionCount: cleanupHistory.count
            ).encoded().write(to: url, options: .atomic)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

/// A structured, stable fingerprint of the AI-relevant inputs of a snapshot: the
/// bundle identifiers and application URLs that feed the snapshot-backed locator.
/// Entries are standardized and sorted, so equality is order-independent and
/// robust to paths containing separators or newlines (no string concatenation).
///
/// Home-directory-relative filesystem presence is deliberately not captured, so
/// an explicit `force` is required to pick up on-disk changes that don't alter
/// the snapshot itself.
private struct AIDiscoveryFingerprint: Equatable, Sendable {
    private struct Entry: Equatable, Sendable, Comparable {
        let kind: String
        let bundleIdentifier: String?
        let path: String?

        static func < (lhs: Entry, rhs: Entry) -> Bool {
            if lhs.kind != rhs.kind { return lhs.kind < rhs.kind }
            if lhs.bundleIdentifier != rhs.bundleIdentifier {
                return (lhs.bundleIdentifier ?? "") < (rhs.bundleIdentifier ?? "")
            }
            return (lhs.path ?? "") < (rhs.path ?? "")
        }
    }

    private let entries: [Entry]

    init(snapshot: ScanSnapshot) {
        var entries: [Entry] = []
        for application in snapshot.aiApplications {
            entries.append(Entry(
                kind: "ai",
                bundleIdentifier: application.bundleIdentifier,
                path: application.applicationURL?.standardizedFileURL.path
            ))
        }
        for application in snapshot.applications {
            guard let bundle = application.bundleIdentifier else { continue }
            entries.append(Entry(
                kind: "app",
                bundleIdentifier: bundle,
                path: application.url.standardizedFileURL.path
            ))
        }
        self.entries = entries.sorted()
    }
}

private struct ProjectAIAssetFingerprint: Equatable, Sendable {
    private let entries: [String]

    init(roots: [ApprovedProjectRoot]) {
        entries = roots.map { $0.id + "|" + $0.canonicalRootURL.path }.sorted()
    }
}

struct AIUpdateCheckInput: Sendable {
    let snapshot: ScanSnapshot?
    let managementProjection: AIManagementProjection
    let projectSkills: [SkillRecord]
    let projectPlugins: [PluginRecord]
    let homeDirectory: URL
    var otherTools: [OtherAIToolRecord] = []
    /// When non-nil, only these stable asset keys are checked (a user's
    /// multi-selection). Nil means the Overview "check all" behavior.
    var selectedKeys: Set<AIUpdateAssetKey>? = nil
}

private struct AIUpdateCheckFingerprint: Equatable, Sendable {
    private let entries: [String]

    init(input: AIUpdateCheckInput) {
        var values: [String] = []
        values.append("home:\(input.homeDirectory.standardizedFileURL.path)")
        values.append(contentsOf: input.otherTools.map { "other:\($0.id):\($0.cliUpdateKey?.canonicalLocation ?? "")" })
        if let snapshot = input.snapshot {
            values.append("snapshot:\(snapshot.id.uuidString)")
            values.append(contentsOf: snapshot.applications.map {
                "app:\($0.id.uuidString):\($0.version ?? ""):\($0.url.standardizedFileURL.path)"
            })
            values.append(contentsOf: snapshot.plugins.map {
                "plugin:\($0.id.uuidString):\($0.version ?? ""):\($0.url.standardizedFileURL.path)"
            })
            values.append(contentsOf: snapshot.skills.map {
                "skill:\($0.id.uuidString):\($0.url.standardizedFileURL.path)"
            })
        }
        values.append(contentsOf: input.managementProjection.clis.map {
            "cli:\($0.id):\($0.evidence.detectedVersion ?? ""):\($0.evidence.executableURL?.standardizedFileURL.path ?? "")"
        })
        values.append(contentsOf: input.projectSkills.map {
            "project-skill:\($0.id.uuidString):\($0.url.standardizedFileURL.path)"
        })
        values.append(contentsOf: input.projectPlugins.map {
            "project-plugin:\($0.id.uuidString):\($0.version ?? ""):\($0.url.standardizedFileURL.path)"
        })
        entries = values.sorted()
    }
}

struct InMemoryApprovedProjectRootStore: ApprovedProjectRootStoring {
    private final class Box: @unchecked Sendable {
        var roots: [ApprovedProjectRoot]

        init(roots: [ApprovedProjectRoot]) {
            self.roots = roots
        }
    }

    private let box: Box

    init(roots: [ApprovedProjectRoot] = []) {
        self.box = Box(roots: roots)
    }

    func load() throws -> ApprovedProjectRootValidationResult {
        ApprovedProjectRootValidator().validateStored(box.roots)
    }

    func replace(_ roots: [ApprovedProjectRoot]) throws {
        box.roots = roots
    }
}
