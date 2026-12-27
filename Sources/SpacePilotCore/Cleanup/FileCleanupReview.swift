import Darwin
import Foundation

public extension AnalyzedFile {
    func canTrash(home: URL = FileManager.default.homeDirectoryForCurrentUser) -> Bool {
        let base = home.standardizedFileURL.pathComponents
        let components = url.standardizedFileURL.pathComponents
        let parts = components.dropFirst(base.count)
        guard identity.links == 1, components.starts(with: base), parts.count >= 2,
              ["Downloads", "Documents", "Desktop", "Pictures", "Movies", "Music"].contains(parts.first),
              !parts.contains(where: FileAnalysis.excluded),
              !url.path.unicodeScalars.contains(where: {
                  CharacterSet.controlCharacters.contains($0) || (0x202A...0x202E).contains($0.value)
              }) else { return false }
        return true
    }

    fileprivate func validate(_ policy: PathSafetyPolicy) throws -> URLResourceValues {
        let fresh = URL(fileURLWithPath: url.path, isDirectory: false)
        guard canTrash(home: policy.homeDirectory), try policy.validate(fresh).path == fresh.standardizedFileURL.path else {
            throw FileAnalysis.Failure.changed
        }
        var parent = fresh.deletingLastPathComponent()
        while parent.standardizedFileURL.pathComponents.count > policy.homeDirectory.standardizedFileURL.pathComponents.count {
            let attrs = try parent.resourceValues(forKeys: [.isPackageKey, .isHiddenKey, .isUbiquitousItemKey])
            guard attrs.isPackage == false, attrs.isHidden == false, attrs.isUbiquitousItem != true else {
                throw FileAnalysis.Failure.changed
            }
            parent.deleteLastPathComponent()
        }
        let attrs = try fresh.resourceValues(forKeys: [.isUbiquitousItemKey, .volumeIsLocalKey,
            .fileResourceIdentifierKey, .contentModificationDateKey, .totalFileAllocatedSizeKey])
        guard attrs.isUbiquitousItem != true, attrs.volumeIsLocal == true else { throw FileAnalysis.Failure.changed }
        let fd = open(fresh.path, O_EVTONLY | O_NOFOLLOW_ANY | O_CLOEXEC)
        guard fd >= 0 else { throw FileAnalysis.Failure.unavailable }
        defer { close(fd) }
        var info = stat()
        guard fstat(fd, &info) == 0, info.st_mode & S_IFMT == S_IFREG,
              info.st_flags & UInt32(SF_DATALESS | UF_HIDDEN) == 0, identity == FileIdentity(info)
        else { throw FileAnalysis.Failure.changed }
        return attrs
    }
}

/// An immutable, session-only review. The retained file is never a plan candidate.
public struct FileCleanupReview: Identifiable, Sendable {
    public struct Entry: Identifiable, Sendable {
        public var id: URL { file.url }
        public let file: AnalyzedFile
        public let keeper: AnalyzedFile?
    }

    public let id = UUID()
    public let entries: [Entry]
    private let policy: PathSafetyPolicy

    private init(entries: [Entry], policy: PathSafetyPolicy) {
        self.entries = entries
        self.policy = policy
    }

    public static func prepare(report: FileAnalysisResult, selected: Set<URL>,
                               home: URL = FileManager.default.homeDirectoryForCurrentUser,
                               progress: @Sendable (Int64, Int64) -> Void = { _, _ in }) async throws -> Self {
        let policy = PathSafetyPolicy(homeDirectory: home, allowedVolumeRoot: URL(fileURLWithPath: "/"))
        guard !selected.isEmpty else { throw FileAnalysis.Failure.invalidRoot }
        var entries = report.files.filter { selected.contains($0.id) }.map { Entry(file: $0, keeper: nil) }
        for group in report.groups {
            try Task.checkCancellation()
            let chosen = group.files.filter { selected.contains($0.id) }
            if chosen.isEmpty { continue }
            guard let keeper = group.files.first(where: { !selected.contains($0.id) }) else {
                throw FileAnalysis.Failure.changed
            }
            _ = try keeper.validate(policy)
            let digest = try FileAnalysis.fingerprint(keeper) { progress($0, keeper.size) }
            for file in chosen {
                _ = try file.validate(policy)
                let actual = try FileAnalysis.fingerprint(file) { progress($0, file.size) }
                guard digest == actual else { throw FileAnalysis.Failure.changed }
                entries.append(Entry(file: file, keeper: keeper))
            }
            _ = try keeper.validate(policy)
        }
        guard entries.count == selected.count else { throw FileAnalysis.Failure.changed }
        for entry in entries {
            try Task.checkCancellation()
            _ = try entry.file.validate(policy)
        }
        return Self(entries: entries, policy: policy)
    }

    public func execute(snapshot: ScanSnapshot, explanation: String) async throws -> (CleanupPlan, CleanupTransaction) {
        let ids = Dictionary(snapshot.items.map { ($0.url.path, $0.id) }, uniquingKeysWith: { first, _ in first })
        return try await execute(snapshotID: snapshot.id, ids: ids, explanation: explanation, mover: FileManagerTrashMover())
    }

    func execute(snapshotID: UUID, ids: [String: UUID] = [:], explanation: String,
                 mover: some TrashMoving) async throws -> (CleanupPlan, CleanupTransaction) {
        let candidates = try entries.map { entry in
            try Task.checkCancellation()
            let file = entry.file
            let attrs = try file.validate(policy)
            if let keeper = entry.keeper { _ = try keeper.validate(policy) }
            guard let bytes = attrs.totalFileAllocatedSize, let identifier = attrs.fileResourceIdentifier else {
                throw FileAnalysis.Failure.changed
            }
            return CleanupCandidate(itemID: ids[file.url.path] ?? UUID(), url: file.url, allocatedSize: Int64(bytes),
                risk: .sensitive, expectedResourceIdentifier: String(describing: identifier),
                expectedModificationDate: attrs.contentModificationDate, explanation: explanation)
        }
        let plan = CleanupPlan(snapshotID: snapshotID, candidates: candidates)
        let checks = Dictionary(uniqueKeysWithValues: zip(candidates.map(\.id), entries))
        let transaction = try await CleanupExecutor(policy: policy, mover: mover).execute(plan: plan) { candidate, canonical in
            guard let entry = checks[candidate.id], canonical.path == entry.file.url.standardizedFileURL.path else { return false }
            do {
                if let keeper = entry.keeper { _ = try keeper.validate(policy) }
                _ = try entry.file.validate(policy)
                return true
            } catch { return false }
        }
        return (plan, transaction)
    }
}
