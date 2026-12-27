import CoreServices
import Foundation

private final class FileSystemChangeCallbackBox {
    let root: URL
    let ignoredRoots: [URL]
    let historyDone: (@Sendable () -> Void)?
    let handler: FileSystemChangeMonitor.Handler

    init(
        root: URL,
        ignoredRoots: [URL],
        historyDone: (@Sendable () -> Void)?,
        handler: @escaping FileSystemChangeMonitor.Handler
    ) {
        self.root = root
        self.ignoredRoots = ignoredRoots
        self.historyDone = historyDone
        self.handler = handler
    }
}

private func spacePilotFileSystemEventCallback(
    _ stream: ConstFSEventStreamRef,
    _ info: UnsafeMutableRawPointer?,
    _ count: Int,
    _ eventPaths: UnsafeMutableRawPointer,
    _ eventFlags: UnsafePointer<FSEventStreamEventFlags>,
    _ eventIDs: UnsafePointer<FSEventStreamEventId>
) {
    guard let info else { return }
    let box = Unmanaged<FileSystemChangeCallbackBox>
        .fromOpaque(info)
        .takeUnretainedValue()
    let pathArray = unsafeBitCast(eventPaths, to: CFArray.self)
    let paths = pathArray as NSArray

    var changedPaths: [URL] = []
    var createdPaths = Set<String>()
    changedPaths.reserveCapacity(
        min(count, FileSystemChangeMonitor.maximumChangedPathsPerBatch)
    )
    var completedHistory = false
    defer { if completedHistory { box.historyDone?() } }
    var requiresFullInvalidation = false
    var lastEventID: FSEventStreamEventId = 0
    for index in 0..<count {
        let flags = eventFlags[index]
        if flags & FSEventStreamEventFlags(kFSEventStreamEventFlagHistoryDone) != 0 { completedHistory = true }
        lastEventID = max(lastEventID, eventIDs[index])
        if FileSystemChangeMonitor.requiresFullInvalidation(flags) {
            requiresFullInvalidation = true
        }
        if flags & FSEventStreamEventFlags(
            kFSEventStreamEventFlagHistoryDone
        ) == 0, index < paths.count,
           let path = paths[index] as? String {
            if changedPaths.count
                < FileSystemChangeMonitor.maximumChangedPathsPerBatch {
                let url = URL(fileURLWithPath: path)
                changedPaths.append(url)
                if flags & FSEventStreamEventFlags(kFSEventStreamEventFlagItemCreated) != 0 {
                    createdPaths.insert(url.standardizedFileURL.path)
                }
            } else {
                requiresFullInvalidation = true
            }
        }
    }
    let boundedID = lastEventID > FSEventStreamEventId(Int64.max)
        ? Int64.max
        : Int64(lastEventID)
    let relevantPaths = changedPaths.filter { changedPath in
        let path = changedPath.standardizedFileURL.path
        return !box.ignoredRoots.contains { ignoredRoot in
            let ignoredPath = ignoredRoot.standardizedFileURL.path
            return path == ignoredPath || path.hasPrefix(ignoredPath + "/")
        }
    }
    // The index writes its own cursor. Feeding those writes back into the
    // reconciler would keep the monitor permanently busy.
    guard !relevantPaths.isEmpty || requiresFullInvalidation else { return }
    box.handler(FileSystemChangeBatch(
        changedPaths: relevantPaths,
        lastEventID: boundedID,
        requiresFullInvalidation: requiresFullInvalidation,
        createdPaths: createdPaths
    ))
}

public struct FileSystemChangeBatch: Sendable {
    // Only directory invalidation can discard descendants. Byte tracking
    // needs the original file paths even when a parent also changed.
    public let filePaths: [URL]
    public let createdPaths: Set<String>
    public let changedPaths: [URL]
    public let lastEventID: Int64
    public let requiresFullInvalidation: Bool

    public init(
        changedPaths: [URL],
        lastEventID: Int64,
        requiresFullInvalidation: Bool,
        filePaths: [URL]? = nil,
        createdPaths: Set<String> = []
    ) {
        self.filePaths = filePaths ?? changedPaths
        self.createdPaths = createdPaths
        self.changedPaths = changedPaths
        self.lastEventID = max(0, lastEventID)
        self.requiresFullInvalidation = requiresFullInvalidation
    }
}

public enum ChangedPathReducer {
    public static func reduce(_ paths: [URL], within root: URL) -> [URL] {
        let rootPath = root.standardizedFileURL.path
        let candidates = Set(paths.compactMap { url -> String? in
            let path = url.standardizedFileURL.path
            guard path == rootPath || path.hasPrefix(rootPath + "/") else {
                return nil
            }
            return path
        }).sorted {
            let lhsDepth = $0.split(separator: "/").count
            let rhsDepth = $1.split(separator: "/").count
            return lhsDepth == rhsDepth ? $0 < $1 : lhsDepth < rhsDepth
        }

        var retained: [String] = []
        var retainedPaths = Set<String>()
        retained.reserveCapacity(candidates.count)
        retainedPaths.reserveCapacity(candidates.count)
        for path in candidates where !hasRetainedAncestor(
            of: path,
            in: retainedPaths
        ) {
            retained.append(path)
            retainedPaths.insert(path)
        }
        return retained.map {
            URL(fileURLWithPath: $0, isDirectory: true)
        }
    }

    private static func hasRetainedAncestor(
        of path: String,
        in retainedPaths: Set<String>
    ) -> Bool {
        var ancestor = URL(fileURLWithPath: path)
        while true {
            let ancestorPath = ancestor.path
            if retainedPaths.contains(ancestorPath) {
                return true
            }
            let parent = ancestor.deletingLastPathComponent()
            guard parent.path != ancestorPath else {
                return false
            }
            ancestor = parent
        }
    }
}

public final class FileSystemChangeMonitor: @unchecked Sendable {
    public typealias Handler = @Sendable (FileSystemChangeBatch) -> Void
    public static let maximumChangedPathsPerBatch = 512

    private let root: URL
    private let ignoredRoots: [URL]
    private let queue: DispatchQueue
    private let queueKey = DispatchSpecificKey<Void>()
    private let lock = NSLock()
    private var stream: FSEventStreamRef?
    private var callbackBoxPointer: UnsafeMutableRawPointer?

    public init(
        root: URL,
        ignoredRoots: [URL] = [],
        queue: DispatchQueue = DispatchQueue(
            label: "com.yurunhao.SpacePilot.fsevents",
            qos: .utility
        )
    ) {
        self.root = root.standardizedFileURL
        self.ignoredRoots = ignoredRoots.map(\.standardizedFileURL)
        self.queue = queue
        queue.setSpecific(key: queueKey, value: ())
    }

    deinit {
        stop()
    }

    @discardableResult
    public func start(
        sinceEventID: Int64?,
        latency: TimeInterval = 0.8,
        historyDone: (@Sendable () -> Void)? = nil,
        handler: @escaping Handler
    ) throws -> Int64 {
        lock.lock()
        defer { lock.unlock() }
        guard stream == nil else {
            return max(0, sinceEventID ?? 0)
        }

        let startingID: FSEventStreamEventId
        if let sinceEventID {
            startingID = FSEventStreamEventId(max(0, sinceEventID))
        } else {
            startingID = FSEventsGetCurrentEventId()
        }

        let boxPointer = Unmanaged.passRetained(
            FileSystemChangeCallbackBox(
                root: root,
                ignoredRoots: ignoredRoots,
                historyDone: historyDone,
                handler: handler
            )
        ).toOpaque()
        var context = FSEventStreamContext(
            version: 0,
            info: boxPointer,
            retain: nil,
            release: nil,
            copyDescription: nil
        )
        let flags = FSEventStreamCreateFlags(
            kFSEventStreamCreateFlagUseCFTypes
                | kFSEventStreamCreateFlagFileEvents
                | kFSEventStreamCreateFlagWatchRoot
        )
        guard let created = FSEventStreamCreate(
            nil,
            spacePilotFileSystemEventCallback,
            &context,
            [root.path] as CFArray,
            startingID,
            latency,
            flags
        ) else {
            Unmanaged<FileSystemChangeCallbackBox>
                .fromOpaque(boxPointer)
                .release()
            throw FileSystemChangeMonitorError.couldNotCreateStream
        }
        FSEventStreamSetDispatchQueue(created, queue)
        guard FSEventStreamStart(created) else {
            FSEventStreamInvalidate(created)
            FSEventStreamRelease(created)
            Unmanaged<FileSystemChangeCallbackBox>
                .fromOpaque(boxPointer)
                .release()
            throw FileSystemChangeMonitorError.couldNotStartStream
        }
        stream = created
        callbackBoxPointer = boxPointer
        return startingID > FSEventStreamEventId(Int64.max)
            ? Int64.max
            : Int64(startingID)
    }

    /// Call from the background index worker, never the callback queue.
    func flushPendingEvents() {
        lock.lock()
        defer { lock.unlock() }
        guard let stream, DispatchQueue.getSpecific(key: queueKey) == nil else { return }
        FSEventStreamFlushSync(stream)
        queue.sync {}
    }

    public func stop() {
        lock.lock()
        defer { lock.unlock() }
        guard let stream else { return }
        FSEventStreamStop(stream)
        FSEventStreamInvalidate(stream)
        FSEventStreamRelease(stream)
        self.stream = nil
        if DispatchQueue.getSpecific(key: queueKey) == nil {
            queue.sync {}
        }
        if let callbackBoxPointer {
            Unmanaged<FileSystemChangeCallbackBox>
                .fromOpaque(callbackBoxPointer)
                .release()
            self.callbackBoxPointer = nil
        }
    }

    public static func requiresFullInvalidation(
        _ flags: FSEventStreamEventFlags
    ) -> Bool {
        let invalidatingFlags = FSEventStreamEventFlags(
            kFSEventStreamEventFlagMustScanSubDirs
                | kFSEventStreamEventFlagUserDropped
                | kFSEventStreamEventFlagKernelDropped
                | kFSEventStreamEventFlagEventIdsWrapped
                | kFSEventStreamEventFlagRootChanged
        )
        return flags & invalidatingFlags != 0
    }

    public static func volumeID(for url: URL) -> String {
        if let values = try? url.resourceValues(
            forKeys: [.volumeUUIDStringKey]
        ), let uuid = values.volumeUUIDString {
            return uuid
        }
        return url.standardizedFileURL.path
    }
}

public enum FileSystemChangeMonitorError: Error {
    case couldNotCreateStream
    case couldNotStartStream
}
