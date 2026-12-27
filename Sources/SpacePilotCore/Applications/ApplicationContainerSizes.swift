import Foundation

public enum ContainerReadPolicy: Sendable {
    case useCache
    case cachedOnly
    case refresh
    case rebuild

    public var isManual: Bool { self == .refresh || self == .rebuild }
}

public enum ContainerReadIssue: Error, Sendable {
    case missingContainer
    case needsRefresh
    case inaccessible
}

/// Both standard and additional detail candidates must obey the same policy.
/// A readable attribute or access(2) check does not predict whether opening
/// another app's Data folder will wait for a macOS privacy decision.
struct ApplicationContainerSizes: DirectoryStatProviding, ApplicationArtifactSizeResolving {
    let homeDirectory: URL
    let stats: (any DirectoryStatProviding)?
    let policy: ContainerReadPolicy
    var weChat: WeChatRead? = nil

    private func isContainer(_ url: URL) -> Bool {
        let library = homeDirectory.appending(path: "Library", directoryHint: .isDirectory)
        let path = url.standardizedFileURL.path
        return ["Containers", "Group Containers"].contains {
            let root = library.appending(path: $0, directoryHint: .isDirectory).standardizedFileURL.path
            return path == root || path.hasPrefix(root + "/")
        }
    }

    func cachedDirectoryStat(at url: URL) async throws -> DirectoryStat? {
        if policy.isManual, isContainer(url) { return nil }
        guard let stat = try await stats?.cachedDirectoryStat(at: url), !stat.isDirty else { return nil }
        return stat
    }

    func sizes(of url: URL) async throws -> ApplicationArtifactSize {
        try Task.checkCancellation()
        guard isContainer(url) else {
            return try await FileSystemApplicationArtifactSizeResolver().sizes(of: url)
        }
        guard policy != .cachedOnly else { throw ContainerReadIssue.needsRefresh }
        do {
            let values = try url.resourceValues(forKeys: Self.keys)
            guard values.isSymbolicLink == false else { throw ContainerReadIssue.inaccessible }
            if values.isRegularFile == true { return try Self.fileSize(values) }
            guard values.isDirectory == true else { throw ContainerReadIssue.inaccessible }
            if let weChat, url.standardizedFileURL.path == homeDirectory
                .appending(path: "Library/Containers/" + WeChatBreakdown.bundleID).standardizedFileURL.path {
                return try await weChat.measure(url, rebuild: policy == .rebuild)
            }
            return try await Self.measure(url).size
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            // Never replace an earlier measurement with a partial sum or expose
            // private descendant names through localized filesystem errors.
            throw ContainerReadIssue.inaccessible
        }
    }

    /// Only an explicit WeChat measurement supplies a directory index.
    /// Merge reused and new shallow listings through the same accounting path.
    static func measure(_ root: URL, previous: [String: ContainerDirectory]? = nil) async throws -> ContainerMeasurement {
        try await withThrowingTaskGroup(of: [ContainerDirectory].self) { group in
            let limit = 4
            let rootPath = root.standardizedFileURL.path
            var pending = [rootPath]
            var active = 0
            var logical: Int64 = 0
            var allocated: Int64 = 0
            var directories = [String: ContainerDirectory]()
            var totals = [WeChatCategory: Int64]()
            var links = [String: (WeChatCategory, ApplicationArtifactSize)]()
            var reused = 0
            var enumerated = 0

            func merge(_ entry: ContainerDirectory) {
                logical += entry.logical
                allocated += entry.allocated
                pending += entry.children
                var category = WeChatCategory.other
                if previous != nil {
                    directories[entry.path] = entry
                    category = .classify(String(entry.path.dropFirst(rootPath.count)))
                    totals[category, default: 0] += entry.allocated
                }
                for (id, size) in entry.links {
                    // Stable attribution independent of worker completion order.
                    if let existing = links[id], existing.0.rawValue <= category.rawValue { continue }
                    links[id] = (category, size)
                }
            }

            while !pending.isEmpty || active > 0 {
                try Task.checkCancellation()
                while active < limit && !pending.isEmpty {
                    try Task.checkCancellation()
                    let count = min(16, max(1, pending.count / (limit - active)))
                    let candidates = Array(pending.suffix(count))
                    pending.removeLast(count)
                    let batch = candidates.filter { path in
                        guard let cached = previous?[path], cached.links.isEmpty else { return true }
                        reused += 1
                        merge(cached)
                        return false
                    }
                    guard !batch.isEmpty else { continue }
                    enumerated += batch.count
                    group.addTask(executorPreference: ContainerIOExecutor.shared) { try batch.map(read) }
                    active += 1
                }
                guard let result = try await group.next() else { break }
                active -= 1
                for entry in result { merge(entry) }
            }
            try Task.checkCancellation()
            for (category, size) in links.values {
                logical += size.logical
                allocated += size.allocated
                totals[category, default: 0] += size.allocated
            }
            return ContainerMeasurement(
                size: ApplicationArtifactSize(logical: logical, allocated: allocated),
                breakdown: previous == nil ? nil : WeChatBreakdown(
                    allocated: totals, readDirectories: enumerated,
                    reusedDirectories: reused, measuredAt: .now
                ),
                directories: directories
            )
        }
    }

    private static let keys: Set<URLResourceKey> = [
        .isRegularFileKey, .isSymbolicLinkKey, .isDirectoryKey, .fileSizeKey,
        .totalFileAllocatedSizeKey, .linkCountKey, .fileResourceIdentifierKey
    ]

    private static func fileSize(_ values: URLResourceValues) throws -> ApplicationArtifactSize {
        guard let logical = values.fileSize, let allocated = values.totalFileAllocatedSize else {
            throw ContainerReadIssue.inaccessible
        }
        return ApplicationArtifactSize(logical: Int64(logical), allocated: Int64(allocated))
    }

    private static func read(_ path: String) throws -> ContainerDirectory {
        var result = ContainerDirectory(path: path)
        let directory = URL(fileURLWithPath: path, isDirectory: true)
        try Task.checkCancellation()
        let children = try list(directory)
        for (index, child) in children.enumerated() {
            if index.isMultiple(of: 128) { try Task.checkCancellation() }
            let values = try child.resourceValues(forKeys: keys)
            guard values.isSymbolicLink == false else { continue }
            if values.isDirectory == true {
                result.children.append(path + "/" + child.lastPathComponent)
                continue
            }
            guard values.isRegularFile == true else { continue }
            let size = try fileSize(values)
            if values.linkCount != 1, let id = values.fileResourceIdentifier {
                result.links[String(describing: id)] = size
            } else {
                result.logical += size.logical
                result.allocated += size.allocated
            }
        }
        return result
    }

    private static func list(_ directory: URL) throws -> [URL] {
        // Foundation can wrap EINTR in NSFileReadUnknownError. Retry just this
        // shallow listing, before any of its entries have been counted.
        var retries = 2
        while true {
            try Task.checkCancellation()
            do {
                return try FileManager.default.contentsOfDirectory(
                    at: directory, includingPropertiesForKeys: Array(keys)
                )
            } catch let error as NSError {
                let interrupted = ([error] + error.underlyingErrors.map { $0 as NSError }).contains {
                    $0.domain == NSPOSIXErrorDomain && $0.code == Int(EINTR)
                }
                guard interrupted, retries > 0 else { throw error }
                retries -= 1
            }
        }
    }
}

/// A privacy prompt can suspend open(2) even after Swift task cancellation.
/// Keep these blocking jobs off the cooperative pool and bound concurrency
/// across all containers, including extension and group containers.
private final class ContainerIOExecutor: TaskExecutor {
    static let shared = ContainerIOExecutor()
    private let queue = OperationQueue()

    private init() {
        queue.name = "SpacePilot.ContainerIO"
        queue.qualityOfService = .userInitiated
        queue.maxConcurrentOperationCount = 4
    }

    func enqueue(_ job: consuming ExecutorJob) {
        let work = UnownedJob(job)
        queue.addOperation { [self] in
            work.runSynchronously(on: asUnownedTaskExecutor())
        }
    }
}
