import Foundation

public struct ApplicationDetailAnalysis: Sendable {
    public let appDataBreakdown: AppDataBreakdown?
    public let applicationID: UUID
    public let applicationLogicalSize: Int64?
    public let items: [ScannedItem]
    public let associations: [ArtifactAssociation]

    public init(
        applicationID: UUID,
        applicationLogicalSize: Int64? = nil,
        items: [ScannedItem],
        associations: [ArtifactAssociation],
        appDataBreakdown: AppDataBreakdown? = nil
    ) {
        self.appDataBreakdown = appDataBreakdown
        self.applicationID = applicationID
        self.applicationLogicalSize = applicationLogicalSize
        self.items = items
        self.associations = associations
    }
}

public struct ApplicationDetailAnalyzer: Sendable {
    private struct Candidate: Sendable {
        let url: URL
        let category: ItemCategory
        let risk: RiskLevel
        let evidence: AssociationEvidence
        let confidence: AssociationConfidence
        let ownership: AssociationOwnership
        let explanation: String
    }

    private struct ResolvedCandidate: Sendable {
        let candidate: Candidate
        let size: ApplicationArtifactSize
    }

    private let directoryStats: (any DirectoryStatProviding)?
    private let cache: (any ScanResultCaching)?
    private let identityReader: any ApplicationIdentityReading
    private let spotlightFinder: SpotlightApplicationCandidateFinder
    private let volatileFinder: ApplicationVolatileArtifactFinder
    private let knowledgeBase: ApplicationAssociationKnowledgeBase

    public init(
        directoryStats: (any DirectoryStatProviding)? = nil,
        cache: (any ScanResultCaching)? = nil,
        identityReader: any ApplicationIdentityReading =
            ApplicationIdentityReader(),
        spotlightFinder: SpotlightApplicationCandidateFinder =
            SpotlightApplicationCandidateFinder(),
        volatileFinder: ApplicationVolatileArtifactFinder =
            ApplicationVolatileArtifactFinder(),
        knowledgeBase: ApplicationAssociationKnowledgeBase = .builtInV1
    ) {
        self.directoryStats = directoryStats
        self.cache = cache
        self.identityReader = identityReader
        self.spotlightFinder = spotlightFinder
        self.volatileFinder = volatileFinder
        self.knowledgeBase = knowledgeBase
    }

    public func analyze(
        application: ApplicationRecord,
        homeDirectory: URL,
        indexedItems: [ScannedItem] = [],
        indexedAIApplications: [AIApplicationRecord] = [],
        containerPolicy: ContainerReadPolicy = .useCache,
        appDataIndex: AppDirectoryIndex? = nil
    ) async throws -> ApplicationDetailAnalysis {
        try Task.checkCancellation()
        let identity: ApplicationIdentity
        if let cache,
           let cached = try? await cache.cachedApplicationIdentity(
               for: application
           ) {
            identity = cached
        } else {
            identity = try identityReader.read(application: application)
            if let cache {
                try? await cache.save(
                    applicationIdentity: identity,
                    for: application
                )
            }
        }
        try Task.checkCancellation()

        // Spotlight does not depend on the directory walk. Merge in the same
        // order as before, and cancel the sibling lookup if this analysis exits.
        async let spotlight = spotlightCandidates(for: application, identity: identity, homeDirectory: homeDirectory)
        let read = AppDataProfile(bundleID: application.bundleIdentifier).flatMap { profile in
            containerPolicy.isManual ? appDataIndex.map { AppDataRead(index: $0, profile: profile) } : nil
        }
        let sizes = ApplicationContainerSizes(homeDirectory: homeDirectory, stats: directoryStats,
                                              policy: containerPolicy, dataRead: read)
        let standardResolution = try await ApplicationArtifactResolver(
            directoryStats: sizes, sizeResolver: sizes, maximumConcurrentSizeCalculations: 4
        ).resolve(
            applications: [application],
            identities: [identity],
            homeDirectory: homeDirectory
        )
        let unresolvedStandardItems = standardResolution.items
        let unresolvedStandardAssociations =
            standardResolution.resolutions.first?.associations ?? []

        let spotlightCandidates = try await spotlight
        try Task.checkCancellation()
        let volatileCandidates = try volatileFinder.candidates(
            for: application,
            identity: identity
        )
        let knowledgeCandidates = try knowledgeBase.candidates(
            for: ApplicationAssociationKnowledgeContext(
                applicationName: application.name,
                bundleIdentifier: identity.mainBundleIdentifier
                    ?? application.bundleIdentifier,
                teamIdentifier: identity.teamIdentifier,
                applicationBundleURL: application.url
            ),
            homeDirectory: homeDirectory
        )
        let knowledgeURLs = knowledgeCandidates.map {
            $0.url.standardizedFileURL.resolvingSymlinksInPath()
        }
        let knowledgeConfidenceByPath = knowledgeCandidates.reduce(
            into: [String: AssociationConfidence]()
        ) { result, candidate in
            let path = candidate.url.standardizedFileURL
                .resolvingSymlinksInPath().path
            result[path] = max(
                result[path] ?? .low,
                candidate.confidence
            )
        }
        let standardConfidenceByItemID = unresolvedStandardAssociations.reduce(
            into: [UUID: AssociationConfidence]()
        ) { result, association in
            result[association.itemID] = max(
                result[association.itemID] ?? .low,
                association.confidence
            )
        }
        let supersededStandardItemIDs = Set(
            unresolvedStandardItems.compactMap { item -> UUID? in
                let itemURL = item.url.standardizedFileURL
                    .resolvingSymlinksInPath()
                if knowledgeURLs.contains(where: {
                    Self.isStrictDescendant(itemURL, of: $0)
                }) {
                    return item.id
                }
                guard let knowledgeConfidence = knowledgeConfidenceByPath[
                    itemURL.path
                ], let standardConfidence = standardConfidenceByItemID[
                    item.id
                ], knowledgeConfidence > standardConfidence else {
                    return nil
                }
                return item.id
            }
        )
        let standardItems = unresolvedStandardItems.filter {
            !supersededStandardItemIDs.contains($0.id)
        }
        let standardAssociations = unresolvedStandardAssociations.filter {
            !supersededStandardItemIDs.contains($0.itemID)
        }
        let occupiedURLs = standardItems.map(\.url)
        let candidates = mergeCandidates(
            spotlight: spotlightCandidates,
            volatile: volatileCandidates,
            knowledge: knowledgeCandidates,
            excluding: occupiedURLs,
            application: application,
            homeDirectory: homeDirectory
        )
        let resolvedCandidates = try await resolveSizes(candidates, sizes: sizes)

        var items = standardItems
        var associations = standardAssociations
        items.reserveCapacity(items.count + resolvedCandidates.count)
        associations.reserveCapacity(
            associations.count + resolvedCandidates.count
        )
        for resolved in resolvedCandidates {
            let values = try? resolved.candidate.url.resourceValues(
                forKeys: [
                    .contentModificationDateKey,
                    .fileResourceIdentifierKey
                ]
            )
            let item = ScannedItem(
                url: resolved.candidate.url,
                logicalSize: resolved.size.logical,
                allocatedSize: resolved.size.allocated,
                modificationDate: values?.contentModificationDate,
                resourceIdentifier: values?.fileResourceIdentifier.map {
                    String(describing: $0)
                },
                category: resolved.candidate.category,
                risk: resolved.candidate.risk,
                ownerID: resolved.candidate.ownership == .owned
                    ? application.id
                    : nil,
                explanation: resolved.candidate.explanation
            )
            items.append(item)
            associations.append(ArtifactAssociation(
                itemID: item.id,
                applicationID: application.id,
                evidence: resolved.candidate.evidence,
                confidence: resolved.candidate.confidence,
                risk: resolved.candidate.risk,
                ownership: resolved.candidate.ownership
            ))
        }
        let indexedItemsByID = Dictionary(
            uniqueKeysWithValues: indexedItems.map { ($0.id, $0) }
        )
        let analysisItemsByID = Dictionary(
            uniqueKeysWithValues: items.map { ($0.id, $0) }
        )
        let existingAssociationItemIDs = Set(associations.map(\.itemID))
        var existingAssociationPaths = Set(associations.compactMap {
            analysisItemsByID[$0.itemID]?.url.standardizedFileURL.path
        })
        let productFamilyItemIDs = Self.productFamilyItemIDs(
            for: application,
            aiApplications: indexedAIApplications
        )
        for itemID in productFamilyItemIDs.sorted(by: {
            $0.uuidString < $1.uuidString
        }) where !existingAssociationItemIDs.contains(itemID) {
            guard let item = indexedItemsByID[itemID] else { continue }
            guard existingAssociationPaths.insert(
                item.url.standardizedFileURL.path
            ).inserted else {
                continue
            }
            associations.append(ArtifactAssociation(
                itemID: itemID,
                applicationID: application.id,
                evidence: .knownRule,
                confidence: .high,
                risk: item.risk,
                ownership: .shared
            ))
        }
        let breakdown = await read?.breakdown
        if read != nil && breakdown == nil { throw ContainerReadIssue.missingContainer }
        let bundleSize = try ApplicationBundleSizeReader.sizes(of: application.url)
        return ApplicationDetailAnalysis(
            applicationID: application.id,
            applicationLogicalSize: bundleSize.logical,
            items: items,
            associations: associations,
            appDataBreakdown: breakdown
        )
    }

    private func spotlightCandidates(
        for application: ApplicationRecord, identity: ApplicationIdentity, homeDirectory: URL
    ) async throws -> [SpotlightApplicationCandidate] {
        guard Self.usesSpotlightCandidates(for: application) else { return [] }
        return try await spotlightFinder.candidates(for: application, identity: identity, homeDirectory: homeDirectory)
    }

    private static func usesSpotlightCandidates(
        for application: ApplicationRecord
    ) -> Bool {
        application.bundleIdentifier?.lowercased() != "com.openai.codex"
    }

    private static func productFamilyItemIDs(
        for application: ApplicationRecord,
        aiApplications: [AIApplicationRecord]
    ) -> Set<UUID> {
        let bundleIdentifier = application.bundleIdentifier?.lowercased()
        return aiApplications.reduce(into: Set<UUID>()) { result, aiApplication in
            let sameBundleIdentifier = bundleIdentifier != nil
                && aiApplication.bundleIdentifier?.lowercased()
                    == bundleIdentifier
            let sameApplicationURL = aiApplication.applicationURL?
                .standardizedFileURL == application.url.standardizedFileURL
            if sameBundleIdentifier || sameApplicationURL {
                result.formUnion(aiApplication.itemIDs)
            }
        }
    }

    private func mergeCandidates(
        spotlight: [SpotlightApplicationCandidate],
        volatile: [ApplicationVolatileArtifactCandidate],
        knowledge: [ApplicationAssociationKnowledgeCandidate],
        excluding occupiedURLs: [URL],
        application: ApplicationRecord,
        homeDirectory: URL
    ) -> [Candidate] {
        let applicationURL = application.url.standardizedFileURL
            .resolvingSymlinksInPath()
        var candidates: [Candidate] = knowledge.compactMap { candidate in
            guard candidate.excludedURLs.allSatisfy({
                !FileManager.default.fileExists(atPath: $0.path)
            }) else {
                return nil
            }
            return Candidate(
                url: candidate.url,
                category: candidate.category,
                risk: candidate.risk,
                evidence: candidate.evidence,
                confidence: candidate.confidence,
                ownership: candidate.ownership,
                explanation: "Matched local knowledge rule \(candidate.ruleID)"
            )
        }
        candidates.append(contentsOf: spotlight.map {
            Candidate(
                url: $0.url,
                category: Self.category(for: $0.url, homeDirectory: homeDirectory),
                risk: Self.risk(
                    for: $0.url,
                    confidence: $0.confidence,
                    homeDirectory: homeDirectory
                ),
                evidence: $0.evidence,
                confidence: $0.confidence,
                ownership: $0.confidence == .high ? .owned : .possible,
                explanation: "Discovered from the local Spotlight index"
            )
        })
        candidates.append(contentsOf: volatile.map {
            Candidate(
                url: $0.url,
                category: .cache,
                risk: .rebuildable,
                evidence: $0.evidence,
                confidence: $0.confidence,
                ownership: $0.ownership,
                explanation: "Matched the application's signed bundle namespace in the macOS user temporary area"
            )
        })

        let occupied = occupiedURLs.map {
            $0.standardizedFileURL.resolvingSymlinksInPath()
        }
        let ordered = candidates.sorted {
            if $0.confidence != $1.confidence {
                return $0.confidence > $1.confidence
            }
            return $0.url.pathComponents.count < $1.url.pathComponents.count
        }
        var accepted: [Candidate] = []
        var paths = Set<String>()
        for candidate in ordered {
            let url = candidate.url.standardizedFileURL
            let canonicalURL = url.resolvingSymlinksInPath()
            guard FileManager.default.fileExists(atPath: url.path),
                  !Self.isSameOrDescendant(canonicalURL, of: applicationURL),
                  !occupied.contains(where: {
                      Self.overlaps(canonicalURL, $0)
                  }),
                  !accepted.contains(where: {
                      Self.overlaps(canonicalURL, $0.url)
                  }),
                  paths.insert(canonicalURL.path).inserted,
                  (try? url.resourceValues(
                      forKeys: [.isSymbolicLinkKey]
                  ).isSymbolicLink) != true
            else {
                continue
            }
            accepted.append(Candidate(
                url: canonicalURL,
                category: candidate.category,
                risk: candidate.risk,
                evidence: candidate.evidence,
                confidence: candidate.confidence,
                ownership: candidate.ownership,
                explanation: candidate.explanation
            ))
        }
        return accepted.sorted {
            $0.url.path.localizedStandardCompare($1.url.path)
                == .orderedAscending
        }
    }

    private func resolveSizes(
        _ candidates: [Candidate], sizes: ApplicationContainerSizes
    ) async throws -> [ResolvedCandidate] {
        try await withThrowingTaskGroup(of: ResolvedCandidate.self) { group in
            var iterator = candidates.makeIterator()
            var results: [ResolvedCandidate] = []
            results.reserveCapacity(candidates.count)

            for _ in 0..<min(4, candidates.count) {
                guard let candidate = iterator.next() else { break }
                group.addTask { try await resolveSize(candidate, sizes: sizes) }
            }
            while let result = try await group.next() {
                results.append(result)
                if let candidate = iterator.next() {
                    group.addTask { try await resolveSize(candidate, sizes: sizes) }
                }
            }
            return results.sorted {
                $0.candidate.url.path.localizedStandardCompare(
                    $1.candidate.url.path
                ) == .orderedAscending
            }
        }
    }

    private func resolveSize(_ candidate: Candidate, sizes: ApplicationContainerSizes) async throws
        -> ResolvedCandidate
    {
        if let cached = try await sizes.cachedDirectoryStat(
            at: candidate.url
        ) {
            return ResolvedCandidate(
                candidate: candidate,
                size: ApplicationArtifactSize(
                    logical: cached.totalLogicalSize,
                    allocated: cached.totalAllocatedSize
                )
            )
        }
        return ResolvedCandidate(
            candidate: candidate,
            size: try await sizes.sizes(of: candidate.url)
        )
    }

    private static func overlaps(_ lhs: URL, _ rhs: URL) -> Bool {
        isSameOrDescendant(lhs, of: rhs) || isSameOrDescendant(rhs, of: lhs)
    }

    private static func isStrictDescendant(_ url: URL, of root: URL) -> Bool {
        url.standardizedFileURL.path != root.standardizedFileURL.path
            && isSameOrDescendant(url, of: root)
    }

    private static func isSameOrDescendant(_ url: URL, of root: URL) -> Bool {
        let path = url.standardizedFileURL.path
        let rootPath = root.standardizedFileURL.path
        return path == rootPath || path.hasPrefix(
            rootPath.hasSuffix("/") ? rootPath : rootPath + "/"
        )
    }

    private static func category(
        for url: URL,
        homeDirectory: URL
    ) -> ItemCategory {
        let relative = url.path.replacingOccurrences(
            of: homeDirectory.path + "/",
            with: ""
        )
        if relative.hasPrefix("Library/Caches/") { return .cache }
        if relative.hasPrefix("Library/Logs/") { return .log }
        if relative.hasPrefix("Library/Developer/") { return .developer }
        return .application
    }

    private static func risk(
        for url: URL,
        confidence: AssociationConfidence,
        homeDirectory: URL
    ) -> RiskLevel {
        guard confidence == .high else { return .sensitive }
        switch category(for: url, homeDirectory: homeDirectory) {
        case .cache, .log:
            return .rebuildable
        default:
            return .sensitive
        }
    }
}
