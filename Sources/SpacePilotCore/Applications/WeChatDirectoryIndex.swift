import Foundation
import Synchronization

public enum WeChatCategory: Int, CaseIterable, Sendable {
    case attachments, video, files, images, audio, database, cache, temporary, other

    // Classify known directory roles, never infer the contents of .dat files.
    static func classify(_ relativeDirectory: String) -> Self {
        let parts = relativeDirectory.lowercased().split(separator: "/")
        if parts.starts(with: ["data", "library", "caches"]) { return .cache }
        if parts.starts(with: ["data", "tmp"]) { return .temporary }
        guard parts.starts(with: ["data", "documents", "xwechat_files"]), parts.count >= 5 else {
            return .other
        }
        switch parts[4] {
        case "db_storage": return .database
        case "cache": return .cache
        case "msg" where parts.count >= 6:
            switch parts[5] {
            case "attach": return .attachments
            case "video": return .video
            case "file": return .files
            case "image": return .images
            case "audio", "voice": return .audio
            default: return .other
            }
        default: return .other
        }
    }
}

public struct WeChatBreakdown: Sendable {
    public static let bundleID = "com.tencent.xinWeChat"
    public let allocated: [WeChatCategory: Int64]
    public let readDirectories: Int
    public let reusedDirectories: Int
    public let measuredAt: Date
    public var total: Int64 { allocated.values.reduce(0, +) }
}

struct ContainerDirectory: Sendable {
    let path: String
    var logical: Int64 = 0
    var allocated: Int64 = 0
    var children: [String] = []
    var links: [String: ApplicationArtifactSize] = [:]
}

struct ContainerMeasurement: Sendable {
    let size: ApplicationArtifactSize
    let breakdown: WeChatBreakdown?
    let directories: [String: ContainerDirectory]
}

/// Directory summaries stay in memory. Event paths are transient and bounded.
/// Never persist the tree, read file contents or include paths in diagnostics.
public actor WeChatDirectoryIndex {
    private var monitor: FileSystemChangeMonitor?
    private var rootPath: String?
    private var tree: [String: ContainerDirectory] = [:]
    private var baseline: ContinuousClock.Instant?
    private var reading = false
    private let changes = Mutex(Changes())

    struct Changes {
        var reset = false
        var paths = Set<String>()

        mutating func add(_ batch: FileSystemChangeBatch) {
            if batch.requiresFullInvalidation || paths.count + batch.changedPaths.count > 2048 {
                reset = true
                paths.removeAll()
            } else if !reset {
                for url in batch.changedPaths {
                    paths.insert(url.standardizedFileURL.path)
                }
            }
        }

        func invalidate(_ tree: inout [String: ContainerDirectory], root: String) {
            guard !reset else { tree.removeAll(); return }
            var subtrees = Set<String>()
            var parents = Set<String>()
            for path in paths {
                if path == root || root.hasPrefix(path + "/") { tree.removeAll(); return }
                guard path.hasPrefix(root + "/") else { tree.removeAll(); return }
                if tree[path] != nil { subtrees.insert(path) }
                parents.insert((path as NSString).deletingLastPathComponent)
            }
            for parent in parents { tree.removeValue(forKey: parent) }
            guard !subtrees.isEmpty else { return }
            // Avoid a paths × directories comparison after a large rename.
            if subtrees.count > 32 { tree.removeAll(); return }
            let prefixes = subtrees.map { $0 + "/" }
            tree = tree.filter { path, _ in
                !subtrees.contains(path) && !prefixes.contains(where: path.hasPrefix)
            }
        }
    }

    public init() {}

    func measure(_ root: URL, rebuild: Bool = false) async throws -> ContainerMeasurement {
        guard !reading else { throw ContainerReadIssue.inaccessible }
        reading = true
        defer { reading = false }
        let path = root.standardizedFileURL.path
        let now = ContinuousClock.now
        let expired = baseline.map { now - $0 >= .seconds(600) } ?? true
        if rebuild || rootPath != path || expired || monitor == nil {
            monitor?.stop()
            tree.removeAll()
            rootPath = path
            baseline = now
            let watcher = FileSystemChangeMonitor(root: root)
            do {
                try watcher.start(sinceEventID: nil, latency: 0.2) { [weak self] batch in
                    self?.changes.withLock { $0.add(batch) }
                }
                monitor = watcher
            } catch {
                monitor = nil
            }
        }
        if !tree.isEmpty {
            // FlushSync drains the stream, but edits made immediately before
            // the click can still be coalescing in the filesystem service.
            try await Task.sleep(for: .milliseconds(350))
            monitor?.flushPendingEvents()
        }
        let delta = changes.withLock { value in
            defer { value = Changes() }
            return value
        }
        delta.invalidate(&tree, root: path)
        if delta.reset { baseline = nil }
        // Open both boundaries even on a warm pass, so a denial is never
        // reported as a successful, freshly measured protected container.
        tree.removeValue(forKey: path)
        tree.removeValue(forKey: path + "/Data")
        let previous = tree
        tree = [:]
        var result = try await ApplicationContainerSizes.measure(root, previous: previous)
        // Creating a hard link can change the link count of a file in an
        // otherwise untouched directory. Its old listing counted it normally.
        if result.breakdown?.reusedDirectories ?? 0 > 0 {
            let known = Set(previous.values.flatMap { $0.links.keys })
            if result.directories.values.contains(where: { !$0.links.keys.allSatisfy(known.contains) }) {
                result = try await ApplicationContainerSizes.measure(root, previous: [:])
            }
        }
        try Task.checkCancellation()
        if monitor != nil, result.directories.count <= 50_000 {
            tree = result.directories
        }
        return result
    }
}

/// A separate collector per analysis avoids publishing another request's report.
actor WeChatRead {
    let index: WeChatDirectoryIndex
    private(set) var breakdown: WeChatBreakdown?

    init(index: WeChatDirectoryIndex) { self.index = index }

    func measure(_ root: URL, rebuild: Bool) async throws -> ApplicationArtifactSize {
        let result = try await index.measure(root, rebuild: rebuild)
        breakdown = result.breakdown
        return result.size
    }
}
