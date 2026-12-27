import CryptoKit
import Darwin
import Foundation
import Synchronization

public enum FileAnalysisMode: Sendable { case large, duplicates }

public struct AnalyzedFile: Identifiable, Sendable {
    public var id: URL { url }
    public let url: URL
    public let size: Int64
    public let allocated: Int64
    public let modified: Date
    let identity: FileIdentity
}

struct FileIdentity: Equatable, Sendable {
    let links: nlink_t
    let device: dev_t
    let inode: ino_t
    let size: Int64
    let seconds: Int
    let nanos: Int
    let changed: Int
    let changeNanos: Int

    init(_ s: stat) {
        links = s.st_nlink
        device = s.st_dev
        inode = s.st_ino
        size = s.st_size
        seconds = s.st_mtimespec.tv_sec
        nanos = s.st_mtimespec.tv_nsec
        changed = s.st_ctimespec.tv_sec
        changeNanos = s.st_ctimespec.tv_nsec
    }
}

public struct DuplicateFiles: Identifiable, Sendable {
    public var id: URL { files[0].url }
    public let files: [AnalyzedFile]
    public var extraBytes: Int64 {
        let bytes = files[0].size.multipliedReportingOverflow(by: Int64(files.count - 1))
        return bytes.overflow ? .max : bytes.partialValue
    }
}

public struct FileAnalysisResult: Sendable {
    public fileprivate(set) var files: [AnalyzedFile] = []
    public fileprivate(set) var groups: [DuplicateFiles] = []
    public fileprivate(set) var skipped = 0
    public fileprivate(set) var inaccessible = 0
    public fileprivate(set) var truncated = false
    public fileprivate(set) var examined = 0

    public fileprivate(set) var totalSize: Int64 = 0
    public fileprivate(set) var totalAllocated: Int64 = 0
    public fileprivate(set) var extraBytes: Int64 = 0

    fileprivate mutating func summarize() {
        func sum<T>(_ entries: [T], _ key: KeyPath<T, Int64>) -> Int64 {
            entries.reduce(0) { partial, entry in
                let next = partial.addingReportingOverflow(entry[keyPath: key])
                return next.overflow ? .max : next.partialValue
            }
        }
        totalSize = sum(files, \.size)
        totalAllocated = sum(files, \.allocated)
        extraBytes = sum(groups, \.extraBytes)
    }

    public func filtered(_ query: String) -> Self {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !term.isEmpty else { return self }
        func matches(_ file: AnalyzedFile) -> Bool { file.url.path.localizedStandardContains(term) }
        var result = self
        result.files = files.filter(matches)
        result.groups = groups.filter { $0.files.contains(where: matches) }
        result.summarize()
        return result
    }
}

/// On-demand only. Neither filenames nor file fingerprints enter the shared index.
public enum FileAnalysis {
    public enum Failure: Error { case invalidRoot, unavailable, changed }
    public enum Progress: Sendable {
        case enumerating(Int)
        case verifying(Int, Int)
        case reading(Int64, Int64)
    }

    private static let media: Set<String> = [
        "jpg","jpeg","png","gif","webp","heic","heif","tiff","bmp","avif","dng","raw",
        "mov","mp4","mkv","avi","webm","m4v","mpeg","mp3","aac","wav","flac","m4a","ogg",
        "pdf","zip","7z","rar","dmg","pkg","iso","tar","gz","xz","bz2"
    ]

    static func excluded(_ name: String) -> Bool {
        let part = name.lowercased()
        return part.hasPrefix(".") || ["library","messages","logs","log","chat","chats","conversations",
            "transcripts","sessions","xwechat_files","wechat","wechat files","plugins","skills",
            "node_modules","聊天记录","日志","对话"].contains(part)
    }

    private static func validRoot(_ root: URL) -> Bool {
        let home = FileManager.default.homeDirectoryForCurrentUser.standardizedFileURL.path
        let path = root.path
        guard path != "/", path != home, !home.hasPrefix(path + "/"),
              !root.pathComponents.contains(where: excluded),
              !["/users", "/volumes", "/private", "/private/var", "/private/tmp", "/private/var/folders"].contains(path.lowercased()),
              !["/system","/applications","/usr","/bin","/sbin","/dev","/private/etc","/private/var/db"]
                .contains(where: { path.lowercased() == $0 || path.lowercased().hasPrefix($0 + "/") }) else { return false }
        let fd = open(path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW_ANY | O_CLOEXEC)
        guard fd >= 0 else { return false }
        defer { close(fd) }
        let values = try? root.resourceValues(forKeys: [.isPackageKey, .volumeIsLocalKey])
        return values?.isPackage != true && values?.volumeIsLocal == true
    }

    // Keep the directory cursor on one thread. Workers only perform read-only,
    // descriptor-relative lookups and return a bounded batch in traversal order.
    private typealias Entry = (name: String, info: stat?)
    private static let batchSize = 1024

    private static func metadata(_ names: [String], fd: Int32, minimumBytes: Int64) -> [Entry] {
        @Sendable func lookup(_ name: String) -> Entry? {
            var info = stat()
            guard fstatat(fd, name, &info, AT_SYMLINK_NOFOLLOW) == 0 else { return (name, nil) }
            if info.st_mode & S_IFMT == S_IFREG && info.st_size < minimumBytes { return nil }
            return (name, info)
        }
        guard names.count >= 64 else { return names.compactMap(lookup) }
        let workers = 8
        let chunks = Mutex(Array(repeating: [Entry](), count: workers))
        DispatchQueue.concurrentPerform(iterations: workers) { index in
            let start = index * names.count / workers
            let end = (index + 1) * names.count / workers
            let part = names[start..<end].compactMap(lookup)
            chunks.withLock { $0[index] = part }
        }
        return chunks.withLock { $0.flatMap { $0 } }
    }

    public static func scan(root: URL, mode: FileAnalysisMode, minimumBytes: Int64,
                            progress: @escaping @Sendable (Progress) -> Void = { _ in }) async throws -> FileAnalysisResult {
        try await run(root: root, mode: mode, minimumBytes: minimumBytes, limit: 50_000, progress: progress)
    }

    static func run(root: URL, mode: FileAnalysisMode, minimumBytes: Int64, limit: Int,
                    progress: @Sendable (Progress) -> Void = { _ in }) async throws -> FileAnalysisResult {
        try Task.checkCancellation()
        // Foundation strips /private from these two system aliases. Restore it
        // without resolving arbitrary symlinks supplied by the user.
        let path = root.standardizedFileURL.path
        let root = URL(fileURLWithPath: path.hasPrefix("/tmp/") || path.hasPrefix("/var/")
                       ? "/private" + path : path, isDirectory: true)
        guard minimumBytes > 0, validRoot(root) else { throw Failure.invalidRoot }
        var lastProgress = ContinuousClock.now
        var result = FileAnalysisResult()
        var pending = [root]
        var candidates: [AnalyzedFile] = []
        var seen = Set<ino_t>()
        var base = stat()
        guard lstat(root.path, &base) == 0 else { throw Failure.unavailable }
        progress(.enumerating(0))
        guard let nameOffset = MemoryLayout<dirent>.offset(of: \.d_name) else { throw Failure.unavailable }
        traversal: while let directory = pending.popLast() {
            try Task.checkCancellation()
            let fd = open(directory.path, O_RDONLY | O_DIRECTORY | O_CLOEXEC | O_NOFOLLOW_ANY)
            guard fd >= 0, let stream = fdopendir(fd) else {
                if fd >= 0 { close(fd) }
                if directory == root { throw Failure.unavailable }
                result.inaccessible += 1
                continue
            }
            defer { closedir(stream) }
            var finished = false
            var names: [String] = []
            while !finished {
                names.removeAll(keepingCapacity: true)
                while names.count < batchSize {
                    try Task.checkCancellation()
                    errno = 0
                    guard let entry = readdir(stream) else {
                        if errno != 0 { result.inaccessible += 1 }
                        finished = true
                        break
                    }
                    let length = Int(entry.pointee.d_namlen)
                    // The name belongs to readdir until its next call. Only owned
                    // strings leave this loop, never pointers into the stream.
                    let rawName = UnsafeRawPointer(entry) + nameOffset
                    let bytes = UnsafeRawBufferPointer(start: rawName, count: length)
                    let dot = UInt8(ascii: ".")
                    if bytes.first == dot && (length == 1 || (length == 2 && bytes[1] == dot)) { continue }
                    result.examined += 1
                    if result.examined == 1 ||
                        (result.examined.isMultiple(of: 256) && lastProgress.duration(to: .now) >= .milliseconds(150)) {
                        progress(.enumerating(result.examined))
                        lastProgress = .now
                    }
                    if bytes.first == dot { result.skipped += 1; continue }
                    // DT_UNKNOWN and directories must still be examined, including
                    // extensionless folders containing supported media.
                    if mode == .duplicates && entry.pointee.d_type == DT_REG &&
                        memchr(rawName, Int32(dot), length) == nil {
                        result.skipped += 1
                        continue
                    }
                    guard let name = String(validating: bytes, as: UTF8.self) else {
                        result.inaccessible += 1
                        continue
                    }
                    if mode == .duplicates, entry.pointee.d_type == DT_REG,
                       let dotIndex = name.lastIndex(of: "."),
                       !media.contains(name[name.index(after: dotIndex)...].lowercased()) {
                        result.skipped += 1
                        continue
                    }
                    names.append(name)
                }
                try Task.checkCancellation()
                let batch = metadata(names, fd: fd, minimumBytes: minimumBytes)
                for (name, info) in batch {
                    try Task.checkCancellation()
                    guard let info else { result.inaccessible += 1; continue }
                    let kind = info.st_mode & S_IFMT
                    guard info.st_flags & UInt32(SF_DATALESS | UF_HIDDEN) == 0,
                          info.st_dev == base.st_dev, kind == S_IFDIR || kind == S_IFREG else {
                        result.skipped += 1
                        continue
                    }
                    guard !excluded(name) else { result.skipped += 1; continue }
                    let url = directory.appending(path: name, directoryHint: kind == S_IFDIR ? .isDirectory : .notDirectory)
                    if kind == S_IFDIR {
                        if !url.pathExtension.isEmpty {
                            guard let attrs = try? url.resourceValues(forKeys: [.isPackageKey]) else {
                                result.inaccessible += 1
                                continue
                            }
                            if attrs.isPackage == true { result.skipped += 1; continue }
                        }
                        if pending.count >= limit { result.truncated = true; break traversal }
                        pending.append(url)
                        continue
                    }
                    if mode == .duplicates {
                        guard media.contains(url.pathExtension.lowercased()), info.st_nlink == 1,
                              ![".log.", "chat.", "conversation.", "transcript.", "messages."].contains(where: name.lowercased().contains)
                        else { result.skipped += 1; continue }
                    }
                    guard let attrs = try? url.resourceValues(forKeys: [.isUbiquitousItemKey]) else {
                        result.inaccessible += 1
                        continue
                    }
                    if attrs.isUbiquitousItem == true { result.skipped += 1; continue }
                    guard seen.insert(info.st_ino).inserted else { result.skipped += 1; continue }
                    if candidates.count >= limit { result.truncated = true; break traversal }
                    candidates.append(AnalyzedFile(url: url, size: info.st_size, allocated: info.st_blocks * 512,
                        modified: Date(timeIntervalSince1970: Double(info.st_mtimespec.tv_sec)), identity: FileIdentity(info)))
                }
            }
        }
        candidates.sort { $0.size != $1.size ? $0.size > $1.size : $0.url.path < $1.url.path }
        if mode == .large {
            result.files = candidates
            result.summarize()
            try Task.checkCancellation()
            return result
        }

        let batches = Dictionary(grouping: candidates, by: \.size).values.filter { $0.count > 1 }
        let total = batches.reduce(0) { $0 + $1.count }
        var completed = 0
        progress(.verifying(0, total))
        for batch in batches {
            var matches = [SHA256.Digest: [AnalyzedFile]]()
            var contenders = batch
            // A sample can only reject candidates. Matching samples still require
            // full SHA-256, as does the independent cleanup review.
            if batch[0].size >= 8 * 1024 * 1024 {
                var samples = [SHA256.Digest: [AnalyzedFile]]()
                for file in batch {
                    try Task.checkCancellation()
                    do {
                        let key = try sample(file)
                        samples[key, default: []].append(file)
                    } catch is CancellationError { throw CancellationError() }
                    catch { result.inaccessible += 1 }
                }
                contenders = samples.values.filter { $0.count > 1 }.flatMap { $0 }
                completed += batch.count - contenders.count
                progress(.verifying(completed, total))
            }
            for file in contenders {
                try Task.checkCancellation()
                do {
                    let digest = try fingerprint(file) { bytes in
                        progress(.reading(bytes, file.size))
                    }
                    matches[digest, default: []].append(file)
                } catch is CancellationError { throw CancellationError() }
                catch { result.inaccessible += 1 }
                completed += 1
                if completed.isMultiple(of: 16) || completed == total || file.size >= 64_000_000 { progress(.verifying(completed, total)) }
            }
            for files in matches.values where files.count > 1 {
                try Task.checkCancellation()
                result.groups.append(DuplicateFiles(files: files))
            }
        }
        // Revalidate all groups after the last long read, including early matches.
        result.groups = try result.groups.compactMap { group in
            try Task.checkCancellation()
            let files = group.files
            let stable = try files.filter { file in
                try Task.checkCancellation()
                var current = stat()
                return lstat(file.url.path, &current) == 0 && FileIdentity(current) == file.identity
            }
            result.inaccessible += files.count - stable.count
            return stable.count > 1 ? DuplicateFiles(files: stable) : nil
        }
        result.summarize()
        result.groups.sort { $0.extraBytes != $1.extraBytes ? $0.extraBytes > $1.extraBytes : $0.id.path < $1.id.path }
        try Task.checkCancellation()
        return result
    }

    private static func withValidatedFile(_ file: AnalyzedFile, readContents: (Int32) throws -> SHA256.Digest) throws -> SHA256.Digest {
        let fd = open(file.url.path, O_RDONLY | O_CLOEXEC | O_NONBLOCK | O_NOFOLLOW_ANY)
        guard fd >= 0 else { throw Failure.unavailable }
        defer { close(fd) }
        func validate() throws {
            var s = stat()
            guard fstat(fd, &s) == 0, s.st_mode & S_IFMT == S_IFREG, s.st_nlink == 1,
                  s.st_flags & UInt32(SF_DATALESS) == 0, FileIdentity(s) == file.identity else { throw Failure.changed }
        }
        try validate()
        let result = try readContents(fd)
        try validate()
        return result
    }

    private static func sample(_ file: AnalyzedFile) throws -> SHA256.Digest {
        try withValidatedFile(file) { fd in
            let length = 64 * 1024
            var buffer = [UInt8](repeating: 0, count: length)
            var digest = SHA256()
            for offset in [0, file.size - Int64(length)] {
                try Task.checkCancellation()
                var readBytes = 0
                while readBytes < length {
                    let count = buffer.withUnsafeMutableBytes {
                        pread(fd, $0.baseAddress?.advanced(by: readBytes), length - readBytes, offset + Int64(readBytes))
                    }
                    if count == -1 && errno == EINTR { continue }
                    guard count > 0 else { throw Failure.changed }
                    readBytes += count
                }
                buffer.withUnsafeBytes { digest.update(bufferPointer: $0) }
            }
            return digest.finalize()
        }
    }

    static func fingerprint(_ file: AnalyzedFile, progress: (Int64) -> Void) throws -> SHA256.Digest {
        try withValidatedFile(file) { fd in
            var digest = SHA256()
            var buffer = [UInt8](repeating: 0, count: 512 * 1024)
            var remaining = file.size
            var lastUpdate = ContinuousClock.now
            while remaining > 0 {
                try Task.checkCancellation()
                let count = buffer.withUnsafeMutableBytes { read(fd, $0.baseAddress, min($0.count, Int(remaining))) }
                if count == -1 && errno == EINTR { continue }
                guard count > 0 else { throw Failure.changed }
                buffer.withUnsafeBytes { digest.update(bufferPointer: UnsafeRawBufferPointer(rebasing: $0.prefix(count))) }
                remaining -= Int64(count)
                if ContinuousClock.now - lastUpdate >= .milliseconds(150) {
                    progress(file.size - remaining)
                    lastUpdate = .now
                }
            }
            return digest.finalize()
        }
    }
}
