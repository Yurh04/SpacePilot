import Foundation

public typealias ScanEventEmitter = @Sendable (ScanEvent) -> Void
public typealias ScanOperation = @Sendable (ScanEventEmitter) async throws -> ScanSnapshot
public typealias ScopedScanOperation = @Sendable (ScanScope, ScanEventEmitter) async throws -> ScanSnapshot

public enum ScanScope: String, Codable, Sendable {
    case applications
    case applicationCaches
    case developerTools
    case developerAI
    case full
}

public protocol ScanCoordinating: Sendable {
    func scan(scope: ScanScope) -> AsyncThrowingStream<ScanEvent, Error>
}

public struct ScanCoordinator: ScanCoordinating, Sendable {
    private let operation: ScopedScanOperation

    public init(operation: @escaping ScanOperation) {
        self.operation = { _, emit in
            try await operation(emit)
        }
    }

    public init(scopedOperation: @escaping ScopedScanOperation) {
        self.operation = scopedOperation
    }

    public static func live() throws -> ScanCoordinator {
        try SpacePilotRuntime.live().coordinator
    }

    public init(
        homeDirectory: URL,
        store: any SnapshotStoring,
        identityReader: any ApplicationIdentityReading = ApplicationIdentityReader()
    ) {
        self.operation = { scope, emit in
            let directoryStats = store as? any DirectoryStatProviding
            let scanCache = store as? any ScanResultCaching
            let previousSnapshot = scope == .full
                ? nil
                : try await store.latestSnapshot()
            let volume = try VolumeScanner().scan()
            let appLocations = [
                URL(fileURLWithPath: "/Applications", isDirectory: true),
                homeDirectory.appending(path: "Applications", directoryHint: .isDirectory)
            ].filter { FileManager.default.fileExists(atPath: $0.path) }
            let registeredApplicationDiscovery = RegisteredApplicationDiscovery(
                homeDirectory: homeDirectory
            )
            let applicationScanner = ApplicationScanner(
                cache: scanCache,
                supplementaryApplicationURLs: {
                    registeredApplicationDiscovery.applicationURLs()
                }
            )
            let baseApplications = try await applicationScanner.scan(locations: appLocations)
            let downloadsDirectory = homeDirectory.appending(
                path: "Downloads",
                directoryHint: .isDirectory
            )
            let downloadedInstallers: DirectoryScanResult
            if scope == .developerAI || scope == .developerTools
                || scope == .applicationCaches {
                downloadedInstallers = DirectoryScanResult(
                    root: downloadsDirectory,
                    items: previousSnapshot?.items.filter {
                        $0.category == .installer
                    } ?? [],
                    coverage: .complete
                )
            } else {
                downloadedInstallers = try await DownloadedInstallerScanner(
                    access: LocalFileSystemAccess()
                ).scan(
                    downloadsDirectory: downloadsDirectory,
                    applications: baseApplications
                )
            }
            let quickSnapshot = previousSnapshot ?? ScanSnapshot(
                    completedAt: .now,
                    volume: volume,
                    items: downloadedInstallers.items,
                    applications: baseApplications,
                    aiApplications: [],
                    plugins: [],
                    skills: [],
                    coverage: downloadedInstallers.coverage,
                    pluginDiagnostics: nil
                )
            emit(ScanEvent(
                stage: .quickInventory,
                progress: 0.18,
                message: "Found \(baseApplications.count) applications",
                snapshot: quickSnapshot
            ))

            try Task.checkCancellation()
            if scope == .applicationCaches {
                let previousApplicationsByPath = Dictionary(
                    (previousSnapshot?.applications ?? []).map {
                        ($0.url.standardizedFileURL.path, $0)
                    },
                    uniquingKeysWith: { first, _ in first }
                )
                let previousApplicationsByBundleID = Dictionary(
                    (previousSnapshot?.applications ?? []).compactMap {
                        application -> (String, ApplicationRecord)? in
                        guard let identifier = application.bundleIdentifier else {
                            return nil
                        }
                        return (identifier, application)
                    },
                    uniquingKeysWith: { first, _ in first }
                )
                let applications = baseApplications.map { application in
                    let previous = previousApplicationsByPath[
                        application.url.standardizedFileURL.path
                    ] ?? application.bundleIdentifier.flatMap {
                        previousApplicationsByBundleID[$0]
                    }
                    guard let previous,
                          previous.bundleIdentifier == application.bundleIdentifier else {
                        return application
                    }
                    return ApplicationRecord(
                        id: previous.id,
                        name: application.name,
                        bundleIdentifier: application.bundleIdentifier,
                        version: application.version,
                        url: application.url,
                        executableURL: application.executableURL,
                        allocatedSize: application.allocatedSize,
                        logicalSize: application.logicalSize,
                        lastUsedDate: application.lastUsedDate,
                        associations: previous.associations
                    )
                }
                emit(ScanEvent(
                    stage: .targetedAnalysis,
                    progress: 0.5,
                    message: "Scanning application caches"
                ))
                let applicationCaches = try await ApplicationCacheScanner(
                    access: LocalFileSystemAccess(),
                    directoryStats: directoryStats
                ).scan(
                    homeDirectory: homeDirectory,
                    applications: applications
                )
                let preservedItems = previousSnapshot?.items.filter {
                    $0.cleanupPolicyScope != .applicationCache
                } ?? []
                let canonicalOwnership = try Self.canonicalOwnership(
                    sourceItems: preservedItems + applicationCaches.items,
                    aggregateItems: applicationCaches.items
                )
                let remappedApplications = applications.map { application in
                    ApplicationRecord(
                        id: application.id,
                        name: application.name,
                        bundleIdentifier: application.bundleIdentifier,
                        version: application.version,
                        url: application.url,
                        executableURL: application.executableURL,
                        allocatedSize: application.allocatedSize,
                        logicalSize: application.logicalSize,
                        lastUsedDate: application.lastUsedDate,
                        associations: application.associations.map {
                            Self.remap(
                                association: $0,
                                itemIDs: canonicalOwnership.itemIDBySourceItemID
                            )
                        }
                    )
                }
                let snapshot = ScanSnapshot(
                    completedAt: .now,
                    volume: volume,
                    items: canonicalOwnership.items,
                    applications: remappedApplications,
                    aiApplications: previousSnapshot?.aiApplications ?? [],
                    plugins: previousSnapshot?.plugins ?? [],
                    skills: previousSnapshot?.skills ?? [],
                    coverage: Self.mergedCoverage(
                        previousSnapshot?.coverage ?? .complete,
                        applicationCaches.coverage
                    ),
                    pluginDiagnostics: previousSnapshot?.pluginDiagnostics,
                    categoryAggregates: Self.categoryAggregates(
                        items: canonicalOwnership.items,
                        homeResult: nil,
                        previous: previousSnapshot
                    )
                ).compacted()
                emit(ScanEvent(
                    stage: .indexing,
                    progress: 0.9,
                    message: "Saving application cache metadata"
                ))
                try await store.save(snapshot: snapshot)
                emit(ScanEvent(
                    stage: .completed,
                    progress: 1,
                    message: "Application cache refresh complete",
                    snapshot: snapshot
                ))
                return snapshot
            }

            if scope == .developerTools {
                emit(ScanEvent(
                    stage: .targetedAnalysis,
                    progress: 0.5,
                    message: "Scanning developer storage"
                ))
                let developer = try await DeveloperStorageScanner(
                    directoryStats: directoryStats
                ).scan(homeDirectory: homeDirectory)
                let previousItems = previousSnapshot?.items.filter {
                    let oldAggregate = $0.category == .developer
                        && $0.explanation == "Simulator runtimes and device data"
                    return !oldAggregate
                } ?? []
                let canonicalOwnership = try Self.canonicalOwnership(
                    sourceItems: previousItems + developer.items,
                    aggregateItems: developer.items
                )
                let applications = (previousSnapshot?.applications ?? baseApplications).map {
                    application in
                    ApplicationRecord(
                        id: application.id,
                        name: application.name,
                        bundleIdentifier: application.bundleIdentifier,
                        version: application.version,
                        url: application.url,
                        executableURL: application.executableURL,
                        allocatedSize: application.allocatedSize,
                        logicalSize: application.logicalSize,
                        lastUsedDate: application.lastUsedDate,
                        associations: application.associations.map {
                            Self.remap(
                                association: $0,
                                itemIDs: canonicalOwnership.itemIDBySourceItemID
                            )
                        }
                    )
                }
                let aiApplications = (previousSnapshot?.aiApplications ?? []).map {
                    Self.remap(
                        application: $0,
                        itemIDs: canonicalOwnership.itemIDBySourceItemID
                    )
                }
                let snapshot = ScanSnapshot(
                    completedAt: .now,
                    volume: volume,
                    items: canonicalOwnership.items,
                    applications: applications,
                    aiApplications: aiApplications,
                    plugins: previousSnapshot?.plugins ?? [],
                    skills: previousSnapshot?.skills ?? [],
                    coverage: previousSnapshot?.coverage ?? .complete,
                    pluginDiagnostics: previousSnapshot?.pluginDiagnostics,
                    categoryAggregates: Self.categoryAggregates(
                        items: canonicalOwnership.items,
                        homeResult: nil,
                        previous: previousSnapshot
                    )
                ).compacted()
                emit(ScanEvent(
                    stage: .indexing,
                    progress: 0.9,
                    message: "Saving developer storage metadata"
                ))
                try await store.save(snapshot: snapshot)
                emit(ScanEvent(
                    stage: .completed,
                    progress: 1,
                    message: "Developer storage refresh complete",
                    snapshot: snapshot
                ))
                return snapshot
            }

            if scope == .applications {
                let previousApplicationsByPath = Dictionary(
                    (previousSnapshot?.applications ?? []).map {
                        ($0.url.standardizedFileURL.path, $0)
                    },
                    uniquingKeysWith: { first, _ in first }
                )
                let retainedAssociationsByApplicationID = Dictionary(
                    uniqueKeysWithValues: baseApplications.map { application in
                        let previous = previousApplicationsByPath[
                            application.url.standardizedFileURL.path
                        ]
                        let associations: [ArtifactAssociation]
                        if let previous,
                           previous.bundleIdentifier
                               == application.bundleIdentifier,
                           previous.version == application.version,
                           previous.allocatedSize == application.allocatedSize {
                            associations = previous.associations.map {
                                ArtifactAssociation(
                                    itemID: $0.itemID,
                                    applicationID: application.id,
                                    evidence: $0.evidence,
                                    confidence: $0.confidence,
                                    risk: $0.risk,
                                    ownership: $0.ownership
                                )
                            }
                        } else {
                            associations = []
                        }
                        return (application.id, associations)
                    }
                )
                let previousAssociationItemIDs = Set(
                    previousSnapshot?.applications
                        .flatMap(\.associations)
                        .map(\.itemID) ?? []
                )
                let retainedApplicationItemIDs = Set(
                    retainedAssociationsByApplicationID.values
                        .flatMap { $0 }
                        .map(\.itemID)
                )
                let retainedAIItemIDs = Set(
                    previousSnapshot?.aiApplications
                        .flatMap(\.itemIDs) ?? []
                )
                let retainedAssociationItemIDs =
                    retainedApplicationItemIDs.union(retainedAIItemIDs)
                let preservedItems = (previousSnapshot?.items.filter {
                    $0.category != .installer
                        && (!previousAssociationItemIDs.contains($0.id)
                            || retainedAssociationItemIDs.contains($0.id))
                } ?? []) + downloadedInstallers.items
                let canonicalOwnership = try Self.canonicalOwnership(
                    sourceItems: preservedItems,
                    aggregateItems: []
                )
                let applications = baseApplications.map { application in
                    let associations = retainedAssociationsByApplicationID[
                        application.id,
                        default: []
                    ].map {
                        Self.remap(
                            association: $0,
                            itemIDs: canonicalOwnership.itemIDBySourceItemID
                        )
                    }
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
                        associations: associations
                    )
                }
                let snapshot = ScanSnapshot(
                    completedAt: .now,
                    volume: volume,
                    items: canonicalOwnership.items,
                    applications: applications,
                    aiApplications: previousSnapshot?.aiApplications ?? [],
                    plugins: previousSnapshot?.plugins ?? [],
                    skills: previousSnapshot?.skills ?? [],
                    coverage: Self.mergedCoverage(
                        previousSnapshot?.coverage ?? .complete,
                        downloadedInstallers.coverage
                    ),
                    pluginDiagnostics: previousSnapshot?.pluginDiagnostics,
                    categoryAggregates: Self.categoryAggregates(
                        items: canonicalOwnership.items,
                        homeResult: nil,
                        previous: previousSnapshot
                    )
                ).compacted()
                try await store.save(snapshot: snapshot)
                emit(ScanEvent(
                    stage: .completed,
                    progress: 1,
                    message: "Application inventory refresh complete",
                    snapshot: snapshot
                ))
                return snapshot
            }

            async let codexScan = CodexAdapter(
                cache: scanCache
            ).scan(homeDirectory: homeDirectory)
            async let claudeScan = ClaudeAdapter(
                cache: scanCache
            ).scan(homeDirectory: homeDirectory)
            async let standaloneSkillScan = SkillScanner().scan(roots: SkillRoot.production(homeDirectory: homeDirectory))

            let homeResult: DirectoryScanResult
            if scope == .full {
                homeResult = try await DirectoryScanner(access: LocalFileSystemAccess()).scan(
                    root: homeDirectory,
                    options: DirectoryScanOptions(
                        category: .personal,
                        risk: .sensitive,
                        skipPackages: true,
                        retainedItemLimit: 2_000
                    )
                )
            } else {
                homeResult = DirectoryScanResult(
                    root: homeDirectory,
                    items: previousSnapshot?.items.filter {
                        $0.category == .personal
                            || $0.category == .system
                            || $0.category == .unclassified
                    } ?? [],
                    coverage: previousSnapshot?.coverage ?? .complete
                )
            }
            let staleDiagnostics: StaleDiagnosticScanResult
            if scope == .full {
                staleDiagnostics = try await StaleDiagnosticScanner(
                    access: LocalFileSystemAccess()
                ).scan(homeDirectory: homeDirectory)
            } else {
                staleDiagnostics = StaleDiagnosticScanResult(
                    items: previousSnapshot?.items.filter {
                        $0.category == .log
                            && $0.risk == .safe
                            && $0.explanation
                                == StaleDiagnosticScanner<LocalFileSystemAccess>
                                    .explanation
                    } ?? [],
                    coverage: .complete
                )
            }
            let applicationCaches: ApplicationCacheScanResult
            if scope == .full {
                applicationCaches = try await ApplicationCacheScanner(
                    access: LocalFileSystemAccess(),
                    directoryStats: directoryStats
                ).scan(
                    homeDirectory: homeDirectory,
                    applications: baseApplications
                )
            } else {
                applicationCaches = ApplicationCacheScanResult(
                    items: previousSnapshot?.items.filter {
                        $0.cleanupPolicyScope == .applicationCache
                    } ?? [],
                    coverage: .complete
                )
            }
            let (codex, claude, standaloneSkills) = try await (
                codexScan, claudeScan, standaloneSkillScan
            )
            let developer: DeveloperStorageScanResult
            if scope == .developerAI {
                developer = DeveloperStorageScanResult(
                    items: previousSnapshot?.items.filter(
                        DeveloperStorageScanner.ownershipCheck(homeDirectory: homeDirectory)
                    ) ?? []
                )
            } else {
                developer = try await DeveloperStorageScanner(
                    directoryStats: directoryStats
                ).scan(homeDirectory: homeDirectory)
            }
            var basicAIScans: [AIApplicationScanResult] = []
            for definition in BasicAIApplicationDefinition.standard {
                let matchedApplication = baseApplications.first {
                    definition.bundleIdentifiers.contains($0.bundleIdentifier ?? "")
                        || $0.name.localizedCaseInsensitiveContains(definition.name)
                }
                let result = try await BasicAIApplicationScanner(
                    directoryStats: directoryStats
                ).scan(
                    name: definition.name,
                    bundleIdentifier: matchedApplication?.bundleIdentifier ?? definition.bundleIdentifiers.first,
                    homeDirectory: homeDirectory,
                    relativeRoots: definition.relativeRoots
                )
                guard matchedApplication != nil || !result.application.rootURLs.isEmpty else { continue }
                let application = AIApplicationRecord(
                    id: result.application.id,
                    name: result.application.name,
                    bundleIdentifier: result.application.bundleIdentifier,
                    applicationURL: matchedApplication?.url,
                    rootURLs: result.application.rootURLs,
                    itemIDs: result.application.itemIDs,
                    pluginIDs: [],
                    skillIDs: [],
                    applicationAllocatedSize: matchedApplication?.allocatedSize ?? 0,
                    supportLevel: .basic
                )
                basicAIScans.append(AIApplicationScanResult(application: application, items: result.items))
            }
            emit(ScanEvent(stage: .targetedAnalysis, progress: 0.62, message: "Analyzed storage and AI data"))
            try Task.checkCancellation()

            let pluginDiscovery = PluginRootDiscovery(access: LocalFileSystemAccess())
                .discover(homeDirectory: homeDirectory)
            let pluginResult = try await PluginScanner(skillScanner: SkillScanner()).scan(
                roots: PluginRoot.production(
                    homeDirectory: homeDirectory,
                    discoveredRoots: pluginDiscovery.roots
                )
            )
            let indexedSkills = SkillConflictDetector().detect(in: standaloneSkills + pluginResult.skills)

            // Read after AI discovery so an intervening on-demand analysis wins.
            // Unchanged apps keep even an empty association list. Avoid measuring
            // entire trees only to discard them during ownership reconciliation.
            var retainedApplicationDetails = RetainedApplicationDetails.empty
            if scope == .developerAI {
                let latest = try await store.latestSnapshot() ?? previousSnapshot
                retainedApplicationDetails = Self.retainedApplicationDetails(from: latest, for: baseApplications)
            }
            let retainedIDs = Set(retainedApplicationDetails.associationsByApplicationID.keys)
            let applicationResolution: ApplicationArtifactBatchResolution
            if scope == .developerAI && retainedIDs.count == baseApplications.count {
                applicationResolution = ApplicationArtifactBatchResolution(items: [], resolutions: [])
            } else {
                var identities: [ApplicationIdentity] = []
                identities.reserveCapacity(baseApplications.count)
                for application in baseApplications {
                    try Task.checkCancellation()
                    let cachedIdentity: ApplicationIdentity?
                    if let scanCache {
                        cachedIdentity = try? await scanCache
                            .cachedApplicationIdentity(for: application)
                    } else {
                        cachedIdentity = nil
                    }
                    if let cachedIdentity {
                        identities.append(cachedIdentity)
                        continue
                    }
                    do {
                        let identity = try identityReader.read(
                            application: application
                        )
                        identities.append(identity)
                        if let scanCache {
                            try? await scanCache.save(
                                applicationIdentity: identity,
                                for: application
                            )
                        }
                    } catch {
                        identities.append(ApplicationIdentity(
                            applicationID: application.id,
                            mainBundleIdentifier: application.bundleIdentifier,
                            componentBundleIdentifiers: [],
                            teamIdentifier: nil,
                            applicationGroups: []
                        ))
                    }
                }

                applicationResolution = try await ApplicationArtifactResolver(directoryStats: directoryStats)
                    .resolve(applications: baseApplications, identities: identities,
                             homeDirectory: homeDirectory, retaining: retainedIDs)
                if scope == .developerAI, let latest = try await store.latestSnapshot() {
                    retainedApplicationDetails = Self.retainedApplicationDetails(from: latest, for: baseApplications)
                    // A concurrent inventory change invalidates the skip decision.
                    guard retainedIDs.isSubset(of: retainedApplicationDetails.associationsByApplicationID.keys)
                    else { throw CancellationError() }
                }
            }
            try Task.checkCancellation()

            let freshAssociationsByApplicationID = Dictionary(
                applicationResolution.resolutions.map {
                    ($0.applicationID, $0.associations)
                },
                uniquingKeysWith: { first, _ in first }
            )
            let selectedAssociationsByApplicationID = Dictionary(
                uniqueKeysWithValues: baseApplications.map { application in
                    let associations = retainedApplicationDetails
                        .associationsByApplicationID[application.id]
                        ?? freshAssociationsByApplicationID[
                            application.id,
                            default: []
                        ]
                    return (application.id, associations)
                }
            )
            let selectedFreshItemIDs = Set(
                baseApplications
                    .filter {
                        retainedApplicationDetails
                            .associationsByApplicationID[$0.id] == nil
                    }
                    .flatMap {
                        freshAssociationsByApplicationID[
                            $0.id,
                            default: []
                        ]
                    }
                    .map(\.itemID)
            )
            let selectedApplicationItems = applicationResolution.items.filter {
                selectedFreshItemIDs.contains($0.id)
            } + retainedApplicationDetails.items
            let staleDiagnosticItems = Self.unshadowedDiagnostics(
                staleDiagnostics.items,
                claimedBy: developer.items
                    + codex.items
                    + claude.items
                    + basicAIScans.flatMap(\.items)
                    + selectedApplicationItems
            )

            let sourceItems = homeResult.items
                + developer.items
                + codex.items
                + claude.items
                + basicAIScans.flatMap(\.items)
                + selectedApplicationItems
                + downloadedInstallers.items
                + applicationCaches.items
                + staleDiagnosticItems
            let canonicalOwnership = try Self.canonicalOwnership(
                sourceItems: sourceItems,
                aggregateItems: selectedApplicationItems + applicationCaches.items
            )
            let items = canonicalOwnership.items
            let canonicalItemIDBySourceItemID =
                canonicalOwnership.itemIDBySourceItemID
            let associationsByApplicationID = Dictionary(
                selectedAssociationsByApplicationID.map { applicationID, associations in
                    (
                        applicationID,
                        associations.map {
                            Self.remap(
                                association: $0,
                                itemIDs: canonicalItemIDBySourceItemID
                            )
                        }
                    )
                },
                uniquingKeysWith: { first, _ in first }
            )
            let applications = baseApplications.map { application in
                ApplicationRecord(
                    id: application.id,
                    name: application.name,
                    bundleIdentifier: application.bundleIdentifier,
                    version: application.version,
                    url: application.url,
                    executableURL: application.executableURL,
                    allocatedSize: application.allocatedSize,
                    logicalSize: application.logicalSize,
                    lastUsedDate: application.lastUsedDate,
                    associations: associationsByApplicationID[
                        application.id,
                        default: []
                    ]
                )
            }
            let codexSkills = Set(indexedSkills.filter { $0.visibleAgents.contains("Codex") }.map(\.id))
            let claudeSkills = Set(indexedSkills.filter { $0.visibleAgents.contains("Claude") }.map(\.id))
            let codexBundle = baseApplications.first {
                $0.bundleIdentifier == codex.application.bundleIdentifier
                    || $0.name.localizedCaseInsensitiveContains("Codex")
            }
            let claudeBundle = baseApplications.first {
                $0.bundleIdentifier == claude.application.bundleIdentifier
                    || $0.name.localizedCaseInsensitiveContains("Claude")
            }
            let codexApplication = AIApplicationRecord(
                id: codex.application.id,
                name: codex.application.name,
                bundleIdentifier: codex.application.bundleIdentifier,
                applicationURL: codexBundle?.url,
                rootURLs: codex.application.rootURLs,
                itemIDs: Self.remap(
                    itemIDs: codex.application.itemIDs,
                    using: canonicalItemIDBySourceItemID
                ),
                pluginIDs: Set(pluginResult.plugins.map(\.id)),
                skillIDs: codexSkills,
                applicationAllocatedSize: codexBundle?.allocatedSize ?? codex.application.applicationAllocatedSize,
                supportLevel: codex.application.supportLevel
            )
            let claudeApplication = AIApplicationRecord(
                id: claude.application.id,
                name: claude.application.name,
                bundleIdentifier: claude.application.bundleIdentifier,
                applicationURL: claudeBundle?.url,
                rootURLs: claude.application.rootURLs,
                itemIDs: Self.remap(
                    itemIDs: claude.application.itemIDs,
                    using: canonicalItemIDBySourceItemID
                ),
                pluginIDs: [],
                skillIDs: claudeSkills,
                applicationAllocatedSize: claudeBundle?.allocatedSize ?? claude.application.applicationAllocatedSize,
                supportLevel: claude.application.supportLevel
            )
            let basicAIApplications = basicAIScans.map {
                Self.remap(
                    application: $0.application,
                    itemIDs: canonicalItemIDBySourceItemID
                )
            }
            let aiApplications = AIApplicationProductFamilyMerger()
                .mergeChatGPTAndCodex(
                    in: [codexApplication, claudeApplication]
                        + basicAIApplications
                )
            emit(ScanEvent(stage: .indexing, progress: 0.88, message: "Saving local metadata index"))
            try Task.checkCancellation()

            let snapshot = ScanSnapshot(
                completedAt: .now,
                volume: volume,
                items: items,
                applications: applications,
                aiApplications: aiApplications,
                plugins: pluginResult.plugins,
                skills: indexedSkills,
                coverage: Self.mergedCoverage(
                    Self.mergedCoverage(
                        Self.mergedCoverage(
                            homeResult.coverage,
                            downloadedInstallers.coverage
                        ),
                        staleDiagnostics.coverage
                    ),
                    applicationCaches.coverage
                ),
                pluginDiagnostics: pluginDiscovery.diagnostics.map(\.message) + pluginResult.diagnostics,
                categoryAggregates: Self.categoryAggregates(
                    items: items,
                    homeResult: scope == .full ? homeResult : nil,
                    previous: previousSnapshot
                )
            ).compacted()
            try Task.checkCancellation()
            try await store.save(snapshot: snapshot)
            emit(ScanEvent(stage: .completed, progress: 1, message: "Scan complete", snapshot: snapshot))
            return snapshot
        }
    }

    public func scan(scope: ScanScope = .full) -> AsyncThrowingStream<ScanEvent, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    _ = try await operation(scope) { continuation.yield($0) }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    public func collectScan(scope: ScanScope = .full) async throws -> ScanSnapshot {
        var completed: ScanSnapshot?
        for try await event in scan(scope: scope) {
            if let snapshot = event.snapshot { completed = snapshot }
        }
        guard let completed else { throw CancellationError() }
        return completed
    }

    private static func canonicalPath(for url: URL) -> String {
        url.standardizedFileURL.resolvingSymlinksInPath().path
    }

    private static func unshadowedDiagnostics(
        _ diagnostics: [ScannedItem],
        claimedBy items: [ScannedItem]
    ) -> [ScannedItem] {
        let claimedDirectories = Dictionary(
            items.compactMap { item -> (String, ScannedItem)? in
                guard let values = try? item.url.resourceValues(
                    forKeys: [.isDirectoryKey]
                ), values.isDirectory == true else {
                    return nil
                }
                return (canonicalPath(for: item.url), item)
            },
            uniquingKeysWith: { first, _ in first }
        )
        guard !claimedDirectories.isEmpty else { return diagnostics }
        return diagnostics.filter { diagnostic in
            nearestAncestorItem(
                of: canonicalPath(for: diagnostic.url),
                in: claimedDirectories
            ) == nil
        }
    }

    private static func mergedCoverage(
        _ lhs: ScanCoverage,
        _ rhs: ScanCoverage
    ) -> ScanCoverage {
        let deniedPaths = Dictionary(
            (lhs.deniedPaths + rhs.deniedPaths).map {
                ($0.standardizedFileURL.path, $0.standardizedFileURL)
            },
            uniquingKeysWith: { first, _ in first }
        ).values.sorted { $0.path < $1.path }
        return ScanCoverage(
            deniedPaths: deniedPaths,
            notes: Array(Set(lhs.notes + rhs.notes)).sorted()
        )
    }

    private static func retainedApplicationDetails(
        from snapshot: ScanSnapshot?,
        for applications: [ApplicationRecord]
    ) -> RetainedApplicationDetails {
        guard let snapshot else { return .empty }
        let previousApplicationsByPath = Dictionary(
            snapshot.applications.map {
                (canonicalPath(for: $0.url), $0)
            },
            uniquingKeysWith: { first, _ in first }
        )
        let previousItemsByID = Dictionary(
            uniqueKeysWithValues: snapshot.items.map { ($0.id, $0) }
        )
        let retainedPairs: [(current: ApplicationRecord, previous: ApplicationRecord)] =
            applications.compactMap { application in
                guard let previous = previousApplicationsByPath[
                    canonicalPath(for: application.url)
                ], previous.bundleIdentifier == application.bundleIdentifier,
                   previous.version == application.version,
                   previous.allocatedSize == application.allocatedSize else {
                    return nil
                }
                return (application, previous)
            }
        let currentApplicationIDByPreviousID = Dictionary(
            uniqueKeysWithValues: retainedPairs.map {
                ($0.previous.id, $0.current.id)
            }
        )
        var itemsByID: [UUID: ScannedItem] = [:]
        var associationsByApplicationID: [UUID: [ArtifactAssociation]] = [:]

        for (application, previous) in retainedPairs {
            let associations = previous.associations.compactMap {
                association -> ArtifactAssociation? in
                guard let previousItem = previousItemsByID[
                    association.itemID
                ] else { return nil }
                let item = ScannedItem(
                    id: previousItem.id,
                    url: previousItem.url,
                    logicalSize: previousItem.logicalSize,
                    allocatedSize: previousItem.allocatedSize,
                    creationDate: previousItem.creationDate,
                    modificationDate: previousItem.modificationDate,
                    resourceIdentifier: previousItem.resourceIdentifier,
                    category: previousItem.category,
                    risk: previousItem.risk,
                    ownerID: previousItem.ownerID.map {
                        currentApplicationIDByPreviousID[$0] ?? $0
                    },
                    explanation: previousItem.explanation,
                    cleanupPolicyScope: previousItem.cleanupPolicyScope,
                    cleanupOwnerIdentifier: previousItem.cleanupOwnerIdentifier,
                    cleanupPolicyRelativePath: previousItem.cleanupPolicyRelativePath,
                    developerStorageMetadata: previousItem.developerStorageMetadata
                )
                itemsByID[item.id] = item
                return ArtifactAssociation(
                    id: association.id,
                    itemID: item.id,
                    applicationID: application.id,
                    evidence: association.evidence,
                    confidence: association.confidence,
                    risk: association.risk,
                    ownership: association.ownership
                )
            }
            // Preserve the empty set too. Developer & AI refreshes do not own
            // application-detail discovery, so they must not silently change
            // an existing application's association state in either direction.
            associationsByApplicationID[application.id] = associations
        }

        return RetainedApplicationDetails(
            items: Array(itemsByID.values),
            associationsByApplicationID: associationsByApplicationID
        )
    }

    private static func categoryAggregates(
        items: [ScannedItem],
        homeResult: DirectoryScanResult?,
        previous: ScanSnapshot?
    ) -> [CategoryAggregate] {
        var totals: [ItemCategory: (bytes: Int64, count: Int)] = [:]
        for item in items where item.category != .personal {
            totals[item.category, default: (0, 0)].bytes += item.allocatedSize
            totals[item.category, default: (0, 0)].count += 1
        }

        if let homeResult {
            let canonicalHome = canonicalPath(for: homeResult.root)
            let reassignedBytes = items.lazy.filter {
                guard $0.category != .personal else { return false }
                let path = canonicalPath(for: $0.url)
                return path == canonicalHome || path.hasPrefix(canonicalHome + "/")
            }.reduce(Int64(0)) { $0 + $1.allocatedSize }
            totals[.personal] = (
                max(0, homeResult.totalAllocatedSize - reassignedBytes),
                homeResult.fileCount
            )
        } else if let previousPersonal = previous?.categoryAggregates?.first(where: {
            $0.category == .personal
        }) {
            totals[.personal] = (
                previousPersonal.allocatedSize,
                previousPersonal.itemCount
            )
        } else {
            let personalItems = items.filter { $0.category == .personal }
            totals[.personal] = (
                personalItems.reduce(Int64(0)) { $0 + $1.allocatedSize },
                personalItems.count
            )
        }

        return totals.map {
            CategoryAggregate(
                category: $0.key,
                allocatedSize: $0.value.bytes,
                itemCount: $0.value.count
            )
        }.sorted { $0.category.rawValue < $1.category.rawValue }
    }

    private static func canonicalOwnership(
        sourceItems: [ScannedItem],
        aggregateItems: [ScannedItem]
    ) throws -> CanonicalItemOwnership {
        var checkpoint = ProjectionCancellationCheckpoint {
            try Task.checkCancellation()
        }
        var exactItemByPath: [String: ScannedItem] = [:]
        exactItemByPath.reserveCapacity(sourceItems.count)
        for item in sourceItems {
            try checkpoint.checkPeriodically()
            exactItemByPath[canonicalPath(for: item.url)] = item
        }

        var aggregateItemByPath: [String: ScannedItem] = [:]
        aggregateItemByPath.reserveCapacity(aggregateItems.count)
        for aggregateItem in aggregateItems {
            try checkpoint.checkPeriodically()
            guard let values = try? aggregateItem.url.resourceValues(
                forKeys: [.isDirectoryKey]
            ), values.isDirectory == true
            else {
                continue
            }
            let path = canonicalPath(for: aggregateItem.url)
            guard exactItemByPath[path] != nil else {
                continue
            }
            aggregateItemByPath[path] = aggregateItem
        }

        let orderedAggregates = aggregateItemByPath.sorted {
            let lhsDepth = URL(fileURLWithPath: $0.key).pathComponents.count
            let rhsDepth = URL(fileURLWithPath: $1.key).pathComponents.count
            if lhsDepth != rhsDepth {
                return lhsDepth < rhsDepth
            }
            return $0.key < $1.key
        }
        var survivingAggregateByPath: [String: ScannedItem] = [:]
        survivingAggregateByPath.reserveCapacity(orderedAggregates.count)
        for (path, item) in orderedAggregates {
            try checkpoint.checkPeriodically()
            guard nearestAncestorItem(
                of: path,
                in: survivingAggregateByPath
            ) == nil else {
                continue
            }
            survivingAggregateByPath[path] = item
        }

        var items: [ScannedItem] = []
        items.reserveCapacity(exactItemByPath.count)
        var survivorItemIDByPath: [String: UUID] = [:]
        survivorItemIDByPath.reserveCapacity(exactItemByPath.count)
        for (path, item) in exactItemByPath {
            try checkpoint.checkPeriodically()
            if let aggregateItem = survivingAggregateByPath[path] {
                items.append(aggregateItem)
                survivorItemIDByPath[path] = aggregateItem.id
            } else if let aggregateItem = nearestAncestorItem(
                of: path,
                in: survivingAggregateByPath
            ) {
                survivorItemIDByPath[path] = aggregateItem.id
            } else {
                items.append(item)
                survivorItemIDByPath[path] = item.id
            }
        }

        var itemIDBySourceItemID: [UUID: UUID] = [:]
        itemIDBySourceItemID.reserveCapacity(sourceItems.count)
        for item in sourceItems {
            try checkpoint.checkPeriodically()
            let path = canonicalPath(for: item.url)
            guard let survivorID = survivorItemIDByPath[path] else {
                continue
            }
            itemIDBySourceItemID[item.id] = survivorID
        }
        try Task.checkCancellation()
        return CanonicalItemOwnership(
            items: items.sorted { $0.url.path < $1.url.path },
            itemIDBySourceItemID: itemIDBySourceItemID
        )
    }

    private static func nearestAncestorItem(
        of path: String,
        in itemsByPath: [String: ScannedItem]
    ) -> ScannedItem? {
        var ancestor = URL(fileURLWithPath: path).deletingLastPathComponent()
        while true {
            let ancestorPath = ancestor.path
            if let item = itemsByPath[ancestorPath] {
                return item
            }
            let parent = ancestor.deletingLastPathComponent()
            guard parent.path != ancestorPath else {
                return nil
            }
            ancestor = parent
        }
    }

    private static func remap(
        association: ArtifactAssociation,
        itemIDs: [UUID: UUID]
    ) -> ArtifactAssociation {
        ArtifactAssociation(
            id: association.id,
            itemID: itemIDs[association.itemID] ?? association.itemID,
            applicationID: association.applicationID,
            evidence: association.evidence,
            confidence: association.confidence,
            risk: association.risk,
            ownership: association.ownership
        )
    }

    private static func remap(
        itemIDs: Set<UUID>,
        using replacements: [UUID: UUID]
    ) -> Set<UUID> {
        Set(itemIDs.map { replacements[$0] ?? $0 })
    }

    private static func remap(
        application: AIApplicationRecord,
        itemIDs: [UUID: UUID]
    ) -> AIApplicationRecord {
        AIApplicationRecord(
            id: application.id,
            name: application.name,
            bundleIdentifier: application.bundleIdentifier,
            applicationURL: application.applicationURL,
            rootURLs: application.rootURLs,
            itemIDs: remap(
                itemIDs: application.itemIDs,
                using: itemIDs
            ),
            pluginIDs: application.pluginIDs,
            skillIDs: application.skillIDs,
            applicationAllocatedSize: application.applicationAllocatedSize,
            supportLevel: application.supportLevel
        )
    }

    private struct CanonicalItemOwnership {
        let items: [ScannedItem]
        let itemIDBySourceItemID: [UUID: UUID]
    }

    private struct RetainedApplicationDetails {
        let items: [ScannedItem]
        let associationsByApplicationID: [UUID: [ArtifactAssociation]]

        static let empty = Self(
            items: [],
            associationsByApplicationID: [:]
        )
    }
}

private struct BasicAIApplicationDefinition: Sendable {
    let name: String
    let bundleIdentifiers: [String]
    let relativeRoots: [String]

    static let standard: [Self] = [
        .init(
            name: "ChatGPT",
            bundleIdentifiers: ["com.openai.chat"],
            relativeRoots: [
                "Library/Application Support/com.openai.chat",
                "Library/Application Support/ChatGPT",
                "Library/Caches/com.openai.chat"
            ]
        ),
        .init(
            name: "Ollama",
            bundleIdentifiers: ["com.electron.ollama"],
            relativeRoots: [".ollama", "Library/Application Support/Ollama"]
        ),
        .init(
            name: "OpenCode",
            bundleIdentifiers: [],
            relativeRoots: [".local/share/opencode", ".config/opencode", ".cache/opencode"]
        )
    ]
}
