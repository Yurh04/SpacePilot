import Foundation

public struct SpaceGoal: Sendable {
    public static let gigabyte: Int64 = 1_000_000_000
    public let target: Int64
    public let deficit: Int64
    public let estimatedDeficit: Int64

    public init(total: Int64, available: Int64, candidates: Int64, customGB: Int) {
        let capacity = max(0, total)
        let limit = capacity / Self.gigabyte
        target = customGB > 0 && customGB <= limit
            ? Int64(customGB) * Self.gigabyte : capacity / 5
        deficit = max(0, target - max(0, available))
        estimatedDeficit = max(0, deficit - max(0, candidates))
    }
}

/// A single positive event belongs to exactly one source. Never infer a
/// process from a substring or treat a directory aggregate as a cleanup item.
public struct SpaceGrowth: Sendable {
    public enum Source: Hashable, Codable, Sendable {
        case project(String)
        case application(String)
        case folder(String)

        public var key: String {
            switch self {
            case .project(let path), .folder(let path), .application(let path): path
            }
        }
    }

    public struct Group: Identifiable, Equatable, Sendable {
        public let id: Source
        public let title: String
        public let bytes: Int64
        public let entries: [StorageChangeEntry]
    }

    public let groups: [Group]
    public let growthBytes: Int64
    public let estimatedBytes: Int64
    public let sampleCount: Int
    public let firstSample: Date?
    public let lastSample: Date?
    public let availableDelta: Int64?
    public let incomplete: Bool
    public let openGap: Bool

    public init(
        history: StorageChangeHistory, range: StorageChangeTimeRange,
        projects: [ApprovedProjectRoot], applications: [ApplicationRecord],
        items: [ScannedItem] = [], home: URL = FileManager.default.homeDirectoryForCurrentUser, now: Date = .now
    ) {
        let cutoff = range.cutoff(relativeTo: now)
        let coverage = ChangeCoverage(history, cutoff: cutoff, now: now)
        firstSample = coverage.samples.first?.observedAt
        lastSample = coverage.samples.last?.observedAt
        sampleCount = coverage.samples.count
        availableDelta = coverage.delta
        openGap = coverage.openGap
        incomplete = coverage.incomplete

        let roots = projects.map { $0.canonicalRootURL.path }.sorted { $0.count > $1.count }
        var names: [String: String] = [:]
        var owned = [UUID: Set<String>]()
        var ambiguous = Set<UUID>()
        for app in applications {
            guard let bundle = app.bundleIdentifier, !bundle.isEmpty else { continue }
            names[bundle] = app.name
            for link in app.associations {
                if link.applicationID == app.id && link.confidence == .high && link.ownership == .owned {
                    owned[link.itemID, default: []].insert(bundle)
                } else {
                    ambiguous.insert(link.itemID)
                }
            }
        }
        var owners = [String: Set<String>]()
        for item in items {
            if let bundles = owned[item.id], !ambiguous.contains(item.id) {
                owners[item.url.path, default: []].formUnion(bundles)
            }
        }
        let library = home.appending(path: "Library", directoryHint: .isDirectory).path + "/"
        func source(_ event: StorageChangeEntry) -> Source {
            let path = event.url.path
            if let root = roots.first(where: { path == $0 || path.hasPrefix($0 + "/") }) {
                return .project(root)
            }
            if let bundles = owners[path], bundles.count == 1, let owner = bundles.first {
                return .application(owner)
            }
            if path.hasPrefix(library) {
                let parts = path.dropFirst(library.count).split(separator: "/", maxSplits: 2)
                if parts.count >= 2, ["Caches", "Containers", "Application Support", "Logs"].contains(parts[0]),
                   names[String(parts[1])] != nil {
                    return .application(String(parts[1]))
                }
            }
            return .folder(event.isAggregated ? path : event.url.deletingLastPathComponent().path)
        }
        let increases = history.entries.filter {
            $0.observedAt >= cutoff && $0.observedAt <= now && $0.kind != .deleted && $0.deltaBytes > 0
        }
        growthBytes = increases.reduce(0) { $0 + $1.deltaBytes }
        estimatedBytes = increases.lazy.filter { $0.confidence == .estimated }.reduce(0) { $0 + $1.deltaBytes }
        groups = Dictionary(grouping: increases, by: source).map { id, entries in
            let title: String
            switch id {
            case .application(let bundle): title = names[bundle] ?? bundle
            case .project(let path), .folder(let path): title = (path as NSString).lastPathComponent
            }
            return Group(id: id, title: title, bytes: entries.reduce(0) { $0 + $1.deltaBytes },
                         entries: entries.sorted { $0.observedAt > $1.observedAt })
        }.sorted {
            $0.bytes == $1.bytes ? $0.id.key < $1.id.key : $0.bytes > $1.bytes
        }
    }
}
