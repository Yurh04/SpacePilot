import Foundation
import Synchronization
import CoreServices

public enum AppDataProfile: String, Sendable, CaseIterable {
    case weChat = "com.tencent.xinWeChat"
    case qq = "com.tencent.qq"
    case feishu = "com.bytedance.macos.feishu"
    case telegram = "ru.keepcoder.Telegram"
    case chrome = "com.google.Chrome"

    public init?(bundleID: String?) { self.init(rawValue: bundleID ?? "") }

    public var relativeRoot: String {
        self == .chrome ? "Library/Application Support/Google/Chrome" : "Library/Containers/" + rawValue
    }

    func classify(_ path: String) -> AppDataCategory {
        if self == .weChat { return AppDataCategory.classify(path) }
        let parts = path.lowercased().split(separator: "/")
        if self != .chrome {
            if parts.starts(with: ["data", "library", "caches"]) { return .cache }
            if parts.starts(with: ["data", "tmp"]) { return .temporary }
            if parts.starts(with: ["data", "library", "logs"]) { return .logs }
            if self == .qq, parts.starts(with: ["data", "library", "application support", "qq"]),
               parts.count >= 6 {
                switch parts[5] {
                case "filerecv": return .files
                case "image": return .images
                case "video": return .video
                case "nt_db": return .database
                default: break
                }
            }
            guard self == .feishu else { return .other }
            if parts.starts(with: ["data", "documents", "bach_private_cache"]) { return .cache }
            let shell: [Substring] = ["data", "library", "application support", "larkshell"]
            if parts.starts(with: shell + ["sdk_storage", "log"]) { return .logs }
            if parts.starts(with: shell), parts.count >= 9, ["aha", "iron"].contains(parts[4]),
               parts[5] == "users", ["profile_main", "profile_explorer"].contains(parts[7]) {
                switch parts[8] {
                case "service worker", "indexeddb", "local storage", "session storage", "webstorage": return .siteData
                case "cache", "code cache", "gpucache": return .cache
                default: return .profile
                }
            }
            guard parts.starts(with: shell)
                    || parts.starts(with: ["data", "library", "application support", "lark", "user data"])
            else { return .other }
        }
        let browser = self == .chrome ? parts[...] : parts.dropFirst(parts[3] == "lark" ? 5 : 4)
        let cacheNames: Set<Substring> = ["cache", "code cache", "codecache", "gpucache", "shadercache",
            "grshadercache", "graphitedawncache", "component_crx_cache", "extensions_crx_cache"]
        if let first = browser.first, cacheNames.contains(first) { return .cache }
        guard let first = browser.first, first == "default" || first.hasPrefix("profile ") else { return .other }
        let sub = browser.dropFirst()
        if let name = sub.first {
            if cacheNames.contains(name) { return .cache }
            if name == "extensions" { return .extensions }
            if ["indexeddb","local storage","session storage","databases","file system","service worker"].contains(name) { return .siteData }
        }
        return .profile
    }
}

public struct AppDataFolder: Sendable, Identifiable {
    public let id: String
    public let allocated: Int64
    public let change: Int64?
}


public enum AppDataCategory: Int, CaseIterable, Sendable {
    case attachments, video, files, images, audio, database, cache, temporary, other, logs, extensions, siteData, profile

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

public struct AppDataBreakdown: Sendable {
    public let hasComparison: Bool
    public let root: URL
    public let folders: [AppDataCategory: [AppDataFolder]]
    public let changes: [AppDataCategory: [AppDataFolder]]
    public let allocated: [AppDataCategory: Int64]
    public let readDirectories: Int
    public let reusedDirectories: Int
    public let measuredAt: Date
    public var total: Int64 { allocated.values.reduce(0, +) }
}

struct ContainerDirectory: Sendable, Codable {
    let path: String
    var logical: Int64 = 0
    var allocated: Int64 = 0
    var children: [String] = []
    var links: [String: ApplicationArtifactSize] = [:]
}

struct ContainerMeasurement: Sendable {
    let size: ApplicationArtifactSize
    let breakdown: AppDataBreakdown?
    let usage: [String: Int64]
    let directories: [String: ContainerDirectory]
}

/// Persist only directory statistics. Raw events and filenames are transient.
private struct DirectoryCheckpoint: Codable {
    let started: Date
    let cursor: Int64
    let rootID: UInt64
    let tree: [String: ContainerDirectory]
    let usage: [String: Int64]

    func valid(for path: String) -> Bool {
        guard tree.count <= 50_000, tree[path] != nil, tree.count == usage.count,
              cursor > 0, UInt64(cursor) <= FSEventsGetCurrentEventId(),
              (-86400...0).contains(started.timeIntervalSinceNow),
              rootID == Self.identity(path) else { return false }
        let limit: Int64 = 1 << 46
        return tree.allSatisfy { key, entry in
            guard key == entry.path, key == path || key.hasPrefix(path + "/"),
                  (0...limit).contains(entry.logical), (0...limit).contains(entry.allocated),
                  let bytes = usage[key], (0...limit).contains(bytes),
                  Set(entry.children).count == entry.children.count else { return false }
            return entry.children.allSatisfy { child in
                guard tree[child] != nil, child.hasPrefix(key + "/") else { return false }
                let name = child.dropFirst(key.count + 1)
                return !name.isEmpty && !name.contains("/") && name != "." && name != ".." && !name.contains("\0")
            }
        }
    }

    static func identity(_ path: String) -> UInt64? {
        (try? FileManager.default.attributesOfItem(atPath: path)[.systemFileNumber] as? NSNumber)?.uint64Value
    }
}

public actor AppDirectoryIndex {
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

    private let cacheDirectory: URL?
    private var lastUsage: [String: Int64]?
    private var cursor: Int64 = 0
    private var started = Date.now

    public init(cacheDirectory: URL? = nil) { self.cacheDirectory = cacheDirectory }

    private func restore(_ url: URL?, path: String) -> DirectoryCheckpoint? {
        guard let url, let meta = try? url.resourceValues(forKeys: [.fileSizeKey, .isSymbolicLinkKey]),
              meta.isSymbolicLink == false, (meta.fileSize ?? .max) < 48_000_000,
              let data = try? Data(contentsOf: url),
              let saved = try? PropertyListDecoder().decode(DirectoryCheckpoint.self, from: data),
              saved.valid(for: path) else { return nil }
        return saved
    }

    private func save(_ url: URL?, path: String, usage: [String: Int64]) {
        guard let url, let cacheDirectory, let id = DirectoryCheckpoint.identity(path) else { return }
        let snapshot = DirectoryCheckpoint(started: started, cursor: cursor, rootID: id, tree: tree, usage: usage)
        do {
            try FileManager.default.createDirectory(at: cacheDirectory, withIntermediateDirectories: true,
                                                    attributes: [.posixPermissions: 0o700])
            let data = try PropertyListEncoder().encode(snapshot)
            guard data.count < 48_000_000 else { return }
            try data.write(to: url, options: .atomic)
        } catch { /* A cache write failure cannot invalidate the measured result. */ }
    }

    func measure(_ root: URL, rebuild: Bool = false, profile: AppDataProfile = .weChat) async throws -> ContainerMeasurement {
        guard !reading else { throw ContainerReadIssue.inaccessible }
        reading = true
        defer { reading = false }
        let path = root.standardizedFileURL.path
        let now = ContinuousClock.now
        let expired = baseline.map { now - $0 >= .seconds(600) } ?? true
        let file = cacheDirectory?.appending(path: profile.rawValue + ".v1.plist")
        let switching = rootPath != path
        if rebuild || switching || expired || monitor == nil {
            monitor?.stop()
            monitor = nil
            tree.removeAll()
            let checkpoint = switching ? restore(file, path: path) : nil
            if switching { lastUsage = checkpoint?.usage }
            rootPath = path
            baseline = now
            let watcher = FileSystemChangeMonitor(root: root)
            let history = Mutex(false)
            let replay = rebuild ? nil : checkpoint
            started = replay?.started ?? .now
            do {
                cursor = try watcher.start(sinceEventID: replay?.cursor, latency: 0.2,
                    historyDone: { history.withLock { $0 = true } }) { [weak self] batch in
                    self?.changes.withLock { $0.add(batch) }
                }
                monitor = watcher
                if let replay {
                    // Never use a saved listing until historical delivery has finished.
                    let deadline = ContinuousClock.now + .seconds(2)
                    while !history.withLock({ $0 }), ContinuousClock.now < deadline {
                        try await Task.sleep(for: .milliseconds(25))
                    }
                    if history.withLock({ $0 }) { tree = replay.tree }
                }
            } catch is CancellationError { throw CancellationError() }
            catch { monitor = nil }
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
        if tree.isEmpty {
            cursor = Int64(clamping: FSEventsGetCurrentEventId())
            started = .now
        }
        // Open both boundaries even on a warm pass, so a denial is never
        // reported as a successful, freshly measured protected container.
        tree.removeValue(forKey: path)
        tree.removeValue(forKey: path + "/Data")
        let previous = tree
        tree = [:]
        var result = try await ApplicationContainerSizes.measure(root, previous: previous, profile: profile, comparison: lastUsage)
        // Creating a hard link can change the link count of a file in an
        // otherwise untouched directory. Its old listing counted it normally.
        if result.breakdown?.reusedDirectories ?? 0 > 0 {
            let known = Set(previous.values.flatMap { $0.links.keys })
            if result.directories.values.contains(where: { !$0.links.keys.allSatisfy(known.contains) }) {
                result = try await ApplicationContainerSizes.measure(root, previous: [:], profile: profile, comparison: lastUsage)
            }
        }
        try Task.checkCancellation()
        if monitor != nil, result.directories.count <= 50_000 {
            tree = result.directories
            lastUsage = result.usage
            save(file, path: path, usage: result.usage)
        }
        return result
    }
}

/// A separate collector per analysis avoids publishing another request's report.
actor AppDataRead {
    let index: AppDirectoryIndex
    private(set) var breakdown: AppDataBreakdown?

    let profile: AppDataProfile
    init(index: AppDirectoryIndex, profile: AppDataProfile) {
        self.index = index
        self.profile = profile
    }

    func measure(_ root: URL, rebuild: Bool) async throws -> ApplicationArtifactSize {
        let result = try await index.measure(root, rebuild: rebuild, profile: profile)
        breakdown = result.breakdown
        return result.size
    }
}
