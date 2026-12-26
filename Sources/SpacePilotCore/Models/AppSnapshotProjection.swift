import Foundation

public struct AppSnapshotProjection: Sendable {
    public let snapshotID: UUID
    public let overview: OverviewProjection
    public let safeCleanup: SafeCleanupProjection
    public let applicationCaches: ApplicationCacheProjection
    public let storage: StorageProjection
    public let applications: ApplicationListProjection
    public let largestApplications: [ApplicationProjection]
    public let developerAI: DeveloperAIProjection
    public let developerStorage: DeveloperStorageProjection

    public init(snapshot: ScanSnapshot) {
        let snapshot = snapshot.mergingAIProductFamilies()
        self.init(
            snapshotID: snapshot.id,
            overview: OverviewProjection(snapshot: snapshot),
            safeCleanup: SafeCleanupProjection(snapshot: snapshot),
            applicationCaches: ApplicationCacheProjection(snapshot: snapshot),
            storage: StorageProjection(snapshot: snapshot),
            applications: ApplicationListProjection(snapshot: snapshot, searchText: ""),
            developerAI: DeveloperAIProjection(snapshot: snapshot),
            developerStorage: DeveloperStorageProjection(snapshot: snapshot)
        )
    }

    public static func build(snapshot: ScanSnapshot) throws -> Self {
        let checkCancellation: @Sendable () throws -> Void = {
            try Task.checkCancellation()
        }
        return try build(snapshot: snapshot, checkCancellation: checkCancellation)
    }

    static func build(
        snapshot: ScanSnapshot,
        checkCancellation: @escaping @Sendable () throws -> Void
    ) throws -> Self {
        try checkCancellation()
        let snapshot = snapshot.mergingAIProductFamilies()
        let overview = try OverviewProjection(
            snapshot: snapshot,
            checkCancellation: checkCancellation
        )
        try checkCancellation()
        let safeCleanup = try SafeCleanupProjection(
            snapshot: snapshot,
            checkCancellation: checkCancellation
        )
        try checkCancellation()
        let applicationCaches = try ApplicationCacheProjection(
            snapshot: snapshot,
            checkCancellation: checkCancellation
        )
        try checkCancellation()
        let storage = try StorageProjection(
            snapshot: snapshot,
            checkCancellation: checkCancellation
        )
        try checkCancellation()
        let applications = try ApplicationListProjection(
            snapshot: snapshot,
            checkCancellation: checkCancellation
        )
        try checkCancellation()
        let developerAI = try DeveloperAIProjection(
            snapshot: snapshot,
            checkCancellation: checkCancellation
        )
        try checkCancellation()
        let developerStorage = try DeveloperStorageProjection(
            snapshot: snapshot,
            checkCancellation: checkCancellation
        )
        try checkCancellation()
        return Self(
            snapshotID: snapshot.id,
            overview: overview,
            safeCleanup: safeCleanup,
            applicationCaches: applicationCaches,
            storage: storage,
            applications: applications,
            developerAI: developerAI,
            developerStorage: developerStorage
        )
    }

    private init(
        snapshotID: UUID,
        overview: OverviewProjection,
        safeCleanup: SafeCleanupProjection,
        applicationCaches: ApplicationCacheProjection,
        storage: StorageProjection,
        applications: ApplicationListProjection,
        developerAI: DeveloperAIProjection,
        developerStorage: DeveloperStorageProjection
    ) {
        self.snapshotID = snapshotID
        self.overview = overview
        self.safeCleanup = safeCleanup
        self.applicationCaches = applicationCaches
        self.storage = storage
        self.applications = applications
        largestApplications = Array(applications.applications.sorted {
            if $0.totalAllocatedSize != $1.totalAllocatedSize { return $0.totalAllocatedSize > $1.totalAllocatedSize }
            return $0.application.name < $1.application.name
        }.prefix(5))
        self.developerAI = developerAI
        self.developerStorage = developerStorage
    }
}

public struct SafeCleanupProjection: Sendable {
    public let items: [ScannedItem]
    public let totalBytes: Int64

    public init(snapshot: ScanSnapshot) {
        self = try! Self(snapshot: snapshot, checkCancellation: {})
    }

    init(
        snapshot: ScanSnapshot,
        checkCancellation: @escaping @Sendable () throws -> Void
    ) throws {
        var safeItems: [ScannedItem] = []
        var total: Int64 = 0
        var checkpoint = ProjectionCancellationCheckpoint(
            checkCancellation: checkCancellation
        )
        for item in snapshot.items where item.risk == .safe {
            try checkpoint.checkPeriodically()
            safeItems.append(item)
            total += item.allocatedSize
        }
        items = safeItems.sorted {
            if $0.allocatedSize != $1.allocatedSize {
                return $0.allocatedSize > $1.allocatedSize
            }
            return $0.url.path < $1.url.path
        }
        totalBytes = total
        try checkCancellation()
    }
}

public struct DeveloperStorageProjection: Sendable {
    public let items: [ScannedItem]
    public let totalBytes: Int64

    public init(snapshot: ScanSnapshot) {
        self = try! Self(snapshot: snapshot, checkCancellation: {})
    }

    init(
        snapshot: ScanSnapshot,
        checkCancellation: @escaping @Sendable () throws -> Void
    ) throws {
        var selected: [ScannedItem] = []
        var total: Int64 = 0
        var checkpoint = ProjectionCancellationCheckpoint(
            checkCancellation: checkCancellation
        )
        for item in snapshot.items
        where item.developerStorageMetadata != nil {
            try checkpoint.checkPeriodically()
            selected.append(item)
            total += item.allocatedSize
        }
        items = selected.sorted {
            if $0.allocatedSize != $1.allocatedSize {
                return $0.allocatedSize > $1.allocatedSize
            }
            return $0.url.path < $1.url.path
        }
        totalBytes = total
        try checkCancellation()
    }
}

public struct AIApplicationProjection: Identifiable, Sendable {
    public var id: UUID { application.id }
    public let application: AIApplicationRecord
    public let totalSize: Int64
    public let dataItems: [ScannedItem]
    public let plugins: [PluginRecord]
    public let skills: [SkillRecord]
    public let storageComponents: [AIStorageComponentProjection]

    public init(
        application: AIApplicationRecord,
        totalSize: Int64,
        dataItems: [ScannedItem],
        plugins: [PluginRecord],
        skills: [SkillRecord],
        storageComponents: [AIStorageComponentProjection] = []
    ) {
        self.application = application
        self.totalSize = totalSize
        self.dataItems = dataItems
        self.plugins = plugins
        self.skills = skills
        self.storageComponents = storageComponents
    }
}

public struct AIStorageComponentProjection: Identifiable, Sendable, Equatable {
    public var id: ItemCategory { category }
    public let category: ItemCategory
    public let allocatedSize: Int64

    public init(category: ItemCategory, allocatedSize: Int64) {
        self.category = category
        self.allocatedSize = max(0, allocatedSize)
    }
}

public struct AIApplicationQueryProjection: Sendable {
    public let applicationID: UUID
    public let query: String
    public let dataItems: [ScannedItem]
    public let skills: [SkillRecord]

    public static func build(
        application: AIApplicationProjection,
        query: String
    ) throws -> Self {
        try Task.checkCancellation()
        guard !query.isEmpty else {
            let result = Self(
                applicationID: application.id,
                query: query,
                dataItems: application.dataItems,
                skills: application.skills
            )
            try Task.checkCancellation()
            return result
        }

        var checkpoint = ProjectionCancellationCheckpoint {
            try Task.checkCancellation()
        }
        var dataItems: [ScannedItem] = []
        for item in application.dataItems {
            try checkpoint.checkPeriodically()
            if item.url.path.localizedCaseInsensitiveContains(query) {
                dataItems.append(item)
            }
        }
        var skills: [SkillRecord] = []
        for skill in application.skills {
            try checkpoint.checkPeriodically()
            if skill.name.localizedCaseInsensitiveContains(query) {
                skills.append(skill)
            }
        }
        let result = Self(
            applicationID: application.id,
            query: query,
            dataItems: dataItems,
            skills: skills
        )
        try Task.checkCancellation()
        return result
    }
}

public struct DeveloperAIProjection: Sendable {
    public let developerBytes: Int64
    public let applications: [AIApplicationProjection]
    public let pluginDiagnostics: [String]
    /// All skills discovered in the snapshot, including shared and unowned
    /// records, sorted deterministically. Used by the global Skills page.
    public let allSkills: [SkillRecord]
    /// All plugins discovered in the snapshot, including those not attached to
    /// a single application, sorted deterministically. Used by the global
    /// Plugins page.
    public let allPlugins: [PluginRecord]

    public init(snapshot: ScanSnapshot) {
        self = try! Self(snapshot: snapshot, checkCancellation: {})
    }

    init(
        snapshot: ScanSnapshot,
        checkCancellation: @escaping @Sendable () throws -> Void
    ) throws {
        try checkCancellation()
        var checkpoint = ProjectionCancellationCheckpoint(checkCancellation: checkCancellation)
        var pluginsByID: [UUID: PluginRecord] = [:]
        for plugin in snapshot.plugins {
            try checkpoint.checkPeriodically()
            pluginsByID[plugin.id] = plugin
        }
        var skillsByID: [UUID: SkillRecord] = [:]
        for skill in snapshot.skills {
            try checkpoint.checkPeriodically()
            skillsByID[skill.id] = skill
        }

        var applicationIDByItemID: [UUID: UUID] = [:]
        for application in snapshot.aiApplications {
            try checkpoint.checkPeriodically()
            for itemID in application.itemIDs {
                try checkpoint.checkPeriodically()
                applicationIDByItemID[itemID] = application.id
            }
        }

        var developerItemBytes: Int64 = 0
        var dataItemsByApplicationID: [UUID: [ScannedItem]] = [:]
        for item in snapshot.items {
            try checkpoint.checkPeriodically()
            if item.category == .developer {
                developerItemBytes += item.allocatedSize
            }
            if let applicationID = applicationIDByItemID[item.id] {
                dataItemsByApplicationID[applicationID, default: []].append(item)
            }
        }

        developerBytes = developerItemBytes
        var applicationProjections: [AIApplicationProjection] = []
        applicationProjections.reserveCapacity(snapshot.aiApplications.count)
        for application in snapshot.aiApplications {
            try checkpoint.checkPeriodically()
            let dataItems = try ProjectionCancellationAwareOrdering.sorted(
                dataItemsByApplicationID[application.id, default: []],
                by: { $0.allocatedSize > $1.allocatedSize },
                checkCancellation: checkCancellation
            )

            var unorderedPlugins: [PluginRecord] = []
            unorderedPlugins.reserveCapacity(application.pluginIDs.count)
            for pluginID in application.pluginIDs {
                try checkpoint.checkPeriodically()
                if let plugin = pluginsByID[pluginID] {
                    unorderedPlugins.append(plugin)
                }
            }
            let plugins = try ProjectionCancellationAwareOrdering.sorted(
                unorderedPlugins,
                by: {
                    $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
                },
                checkCancellation: checkCancellation
            )

            var unorderedSkills: [SkillRecord] = []
            unorderedSkills.reserveCapacity(application.skillIDs.count)
            for skillID in application.skillIDs {
                try checkpoint.checkPeriodically()
                if let skill = skillsByID[skillID] {
                    unorderedSkills.append(skill)
                }
            }
            let skills = try ProjectionCancellationAwareOrdering.sorted(
                unorderedSkills,
                by: {
                    $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
                },
                checkCancellation: checkCancellation
            )

            let byteBreakdown = try AIAssetByteOwnership.aggregate(
                applicationBytes: application.applicationAllocatedSize,
                items: dataItems,
                plugins: plugins,
                skills: skills,
                ownedPluginIDs: application.pluginIDs,
                checkCancellation: checkCancellation
            )
            var componentBytes = byteBreakdown.dataItemBytesByCategory
            componentBytes[.application, default: 0]
                += byteBreakdown.applicationBytes
            componentBytes[.plugin, default: 0]
                += byteBreakdown.pluginBytes
            componentBytes[.skill, default: 0]
                += byteBreakdown.standaloneSkillBytes
            let storageComponents = componentBytes
                .filter { $0.value > 0 }
                .map {
                    AIStorageComponentProjection(
                        category: $0.key,
                        allocatedSize: $0.value
                    )
                }
                .sorted {
                    if $0.allocatedSize != $1.allocatedSize {
                        return $0.allocatedSize > $1.allocatedSize
                    }
                    return $0.category.rawValue < $1.category.rawValue
                }
            applicationProjections.append(AIApplicationProjection(
                application: application,
                totalSize: byteBreakdown.total,
                dataItems: dataItems,
                plugins: plugins,
                skills: skills,
                storageComponents: storageComponents
            ))
            try checkCancellation()
        }
        applications = applicationProjections

        allSkills = try ProjectionCancellationAwareOrdering.sorted(
            Self.deduplicatedByCanonicalURL(
                snapshot.skills,
                url: { $0.url },
                name: { $0.name },
                id: { $0.id },
                owner: { $0.owner },
                locationScope: { $0.locationScope },
                checkCancellation: checkCancellation
            ),
            by: {
                let order = $0.name.localizedCaseInsensitiveCompare($1.name)
                if order != .orderedSame {
                    return order == .orderedAscending
                }
                return $0.id.uuidString < $1.id.uuidString
            },
            checkCancellation: checkCancellation
        )
        allPlugins = try ProjectionCancellationAwareOrdering.sorted(
            Self.deduplicatedByCanonicalURL(
                snapshot.plugins,
                url: { $0.url },
                name: { $0.name },
                id: { $0.id },
                owner: { $0.owner },
                locationScope: { $0.locationScope },
                checkCancellation: checkCancellation
            ),
            by: {
                let order = $0.name.localizedCaseInsensitiveCompare($1.name)
                if order != .orderedSame {
                    return order == .orderedAscending
                }
                return $0.id.uuidString < $1.id.uuidString
            },
            checkCancellation: checkCancellation
        )

        pluginDiagnostics = snapshot.pluginDiagnostics ?? []
        try checkCancellation()
    }

    /// Deduplicates records that resolve to the same canonical (standardized,
    /// symlink-resolved) URL with the same explicit owner and location scope so
    /// overlapping roots do not produce duplicate rows in the global
    /// Skills/Plugins pages.
    ///
    /// The survivor for a given canonical URL is deterministic regardless of
    /// snapshot input order: records are first placed in a stable total order
    /// (canonical path → case-insensitive name → UUID) and the first record for
    /// each canonical path wins. Callers apply their own display sort afterwards.
    private static func deduplicatedByCanonicalURL<Record>(
        _ records: [Record],
        url: (Record) -> URL,
        name: (Record) -> String,
        id: (Record) -> UUID,
        owner: (Record) -> AIAssetOwner,
        locationScope: (Record) -> AIAssetLocationScope,
        checkCancellation: @escaping @Sendable () throws -> Void
    ) throws -> [Record] {
        var checkpoint = ProjectionCancellationCheckpoint(checkCancellation: checkCancellation)

        // Precompute canonical paths once, then order by a stable total order so
        // the survivor of a duplicate canonical URL never depends on input order.
        var annotated: [(record: Record, key: CanonicalAssetDedupKey)] = []
        annotated.reserveCapacity(records.count)
        for record in records {
            try checkpoint.checkPeriodically()
            annotated.append((record, CanonicalAssetDedupKey(
                canonicalPath: url(record).standardizedFileURL.resolvingSymlinksInPath().path,
                owner: owner(record),
                locationScope: locationScope(record)
            )))
        }
        annotated.sort { lhs, rhs in
            if lhs.key.canonicalPath != rhs.key.canonicalPath {
                return lhs.key.canonicalPath < rhs.key.canonicalPath
            }
            if lhs.key.ownerSortKey != rhs.key.ownerSortKey {
                return lhs.key.ownerSortKey < rhs.key.ownerSortKey
            }
            if lhs.key.locationSortKey != rhs.key.locationSortKey {
                return lhs.key.locationSortKey < rhs.key.locationSortKey
            }
            let nameOrder = name(lhs.record).localizedCaseInsensitiveCompare(name(rhs.record))
            if nameOrder != .orderedSame {
                return nameOrder == .orderedAscending
            }
            return id(lhs.record).uuidString < id(rhs.record).uuidString
        }

        var seenKeys = Set<CanonicalAssetDedupKey>()
        var result: [Record] = []
        result.reserveCapacity(annotated.count)
        for entry in annotated {
            try checkpoint.checkPeriodically()
            guard seenKeys.insert(entry.key).inserted else { continue }
            result.append(entry.record)
        }
        return result
    }
}

private struct CanonicalAssetDedupKey: Hashable {
    let canonicalPath: String
    let owner: AIAssetOwner
    let locationScope: AIAssetLocationScope

    var ownerSortKey: String {
        switch owner {
        case .shared:
            return "0:shared"
        case .tool(let definitionID):
            return "1:tool:\(definitionID)"
        case .plugin(let pluginID):
            return "2:plugin:\(pluginID)"
        case .unknown:
            return "3:unknown"
        }
    }

    var locationSortKey: String {
        switch locationScope {
        case .userGlobal:
            return "0:global"
        case .project(let project):
            return "1:project:\(project.id)"
        case .bundled:
            return "2:bundled"
        case .system:
            return "3:system"
        }
    }
}
