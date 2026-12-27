import AppKit
import SpacePilotCore
import SwiftUI

struct FileAnalysisView: View {
    let cleanFiles: ((FileCleanupReview) async -> String)?
    @Environment(\.dismiss) private var dismiss
    @State private var folder = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
    @State private var mode = FileAnalysisMode.large
    @State private var large = AnalysisPage(minimum: 100)
    @State private var duplicates = AnalysisPage(minimum: 1)

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                Label(L10n.text(.fileAnalysis), systemImage: "doc.on.doc")
                    .font(.title2.weight(.semibold))
                Spacer()
                Picker("", selection: $mode) {
                    Text(L10n.text(.fileBig)).tag(FileAnalysisMode.large)
                    Text(L10n.text(.fileTwins)).tag(FileAnalysisMode.duplicates)
                }
                .labelsHidden().pickerStyle(.segmented).frame(width: 260)
            }
            .disabled(large.busy || duplicates.busy)
            HStack(spacing: 10) {
                Image(systemName: "folder.fill").foregroundStyle(.blue)
                Text(folder?.path ?? "—").lineLimit(1).truncationMode(.middle).help(folder?.path ?? "")
                Spacer()
                Button(L10n.text(.filePick)) { chooseFolder() }
            }
            .disabled(large.busy || duplicates.busy)
            .padding(10).background(.background.secondary, in: RoundedRectangle(cornerRadius: 9))

            AnalysisResults(mode: mode, folder: folder, page: mode == .large ? $large : $duplicates,
                            cleanFiles: cleanFiles) { message in
                large = AnalysisPage(minimum: large.minimum)
                duplicates = AnalysisPage(minimum: duplicates.minimum)
                if mode == .large { large.feedback = message } else { duplicates.feedback = message }
            }
                .id(mode)
            Divider()
            HStack {
                Text(L10n.text(mode == .large ? .fileLargeHint : .fileDuplicateHint))
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 20)
                Button(L10n.text(.fileFinish)) { dismiss() }.keyboardShortcut(.cancelAction)
                    .disabled(large.busy || duplicates.busy)
            }
        }
        .padding(20)
        .frame(width: 736, height: 538)
        .interactiveDismissDisabled(large.busy || duplicates.busy)
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = false
        panel.allowsMultipleSelection = false
        panel.directoryURL = folder
        panel.prompt = L10n.text(.filePick).replacingOccurrences(of: "…", with: "")
        guard panel.runModal() == .OK, let url = panel.url, url != folder else { return }
        folder = url
        large = AnalysisPage(minimum: large.minimum)
        duplicates = AnalysisPage(minimum: duplicates.minimum)
    }
}

private struct AnalysisPage {
    var minimum: Int
    var elapsed: Duration?
    var result: FileAnalysisResult?
    var visible: FileAnalysisResult?
    var message: L10n.Copy?
    var progress: FileAnalysis.Progress?
    var feedback: String?
    var visibleQuery = ""
    var query = ""
    var expanded = Set<URL>()
    var limit = 100
    var selection = [URL: Int64]()
    var checking = false
    var busy: Bool { progress != nil || checking }
    var selectionText: String {
        L10n.selectedItems(selection.count, space: ByteCount.string(selection.values.reduce(0, +)))
    }
}

private struct AnalysisResults: View {
    let mode: FileAnalysisMode
    let folder: URL?
    @Binding var page: AnalysisPage
    let cleanFiles: ((FileCleanupReview) async -> String)?
    let finished: (String) -> Void
    @State private var review: FileCleanupReview?
    @State private var task: Task<Void, Never>?
    @State private var generation = UUID()

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Picker(L10n.text(.fileLimit), selection: $page.minimum) {
                    ForEach([1, 10, 50, 100, 500, 1000], id: \.self) { value in
                        Text(ByteCount.string(Int64(value) * 1_000_000)).tag(value)
                    }
                }
                .fixedSize().disabled(page.busy)
                Spacer()
                if let elapsed = page.elapsed, !page.busy {
                    Label(elapsed.formatted(.units(allowed: [.seconds], width: .abbreviated,
                                                    fractionalPart: .show(length: 2))), systemImage: "timer")
                        .monospacedDigit().foregroundStyle(.secondary).fixedSize()
                }
                if page.result != nil && !page.busy {
                    TextField(L10n.text(.fileFilter), text: $page.query)
                        .textFieldStyle(.roundedBorder).frame(width: 196)
                }
                if page.busy {
                    Button(L10n.cancel()) { task?.cancel() }
                } else {
                    Button(L10n.text(page.result == nil ? .fileStart : .fileRepeat)) { start() }
                        .buttonStyle(.borderedProminent).disabled(folder == nil)
                }
            }
            if page.checking {
                VStack(spacing: 12) {
                    ProgressView()
                    Text(L10n.text(.fileCheck))
                    if case let .reading(done, total) = page.progress {
                        Text(ByteCount.string(done) + " / " + ByteCount.string(total)).monospacedDigit()
                    }
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let progress = page.progress {
                loading(progress)
            } else if let report = page.visible {
                summary(report)
                if report.files.isEmpty && report.groups.isEmpty {
                    placeholder(page.query.isEmpty ? .fileNoHits : .fileNoFilter)
                } else {
                    rows(report).disabled(page.visibleQuery != page.query)
                }
                if cleanFiles != nil && (!report.groups.isEmpty || !report.files.isEmpty) {
                    HStack(spacing: 12) {
                        if page.selection.isEmpty {
                            Text(L10n.text(mode == .duplicates ? .fileEstimate : .fileRestricted))
                                .font(.caption).foregroundStyle(.secondary)
                        } else {
                            Text(page.selectionText).monospacedDigit()
                            Button(L10n.text(.cleanupClearSelection)) { page.selection.removeAll() }
                        }
                        Spacer()
                        Button(L10n.text(.cleanupReview)) { prepare() }
                            .disabled(page.selection.isEmpty || page.visibleQuery != page.query)
                    }
                }
            } else {
                if let feedback = page.feedback {
                    Text(feedback).multilineTextAlignment(.center).textSelection(.enabled)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    placeholder(page.message ?? .fileChoice)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .sheet(item: $review) { value in
            if let cleanFiles {
                FileTrashConfirmation(review: value, summary: page.selectionText) {
                    let message = await cleanFiles(value)
                    review = nil
                    finished(message)
                }
            }
        }
        .onChange(of: page.query) { page.selection.removeAll() }
        .onChange(of: page.minimum) { page = AnalysisPage(minimum: page.minimum) }
        .task(id: page.query) {
            guard let result = page.result else { return }
            let query = page.query
            if !query.isEmpty { try? await Task.sleep(for: .milliseconds(150)) }
            guard !Task.isCancelled else { return }
            let filtered = await result.matching(query)
            guard !Task.isCancelled, page.query == query, page.result != nil else { return }
            page.visibleQuery = query
            page.visible = filtered
            page.limit = 100
        }
        .onDisappear { task?.cancel() }
    }

    private func placeholder(_ message: L10n.Copy) -> some View {
        VStack(spacing: 12) {
            Image(systemName: mode == .large ? "doc.text.magnifyingglass" : "doc.on.doc")
                .font(.system(size: 36)).foregroundStyle(.secondary)
            Text(L10n.text(message)).multilineTextAlignment(.center).foregroundStyle(.secondary)
        }
        .padding().frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func loading(_ progress: FileAnalysis.Progress) -> some View {
        VStack(spacing: 12) {
            switch progress {
            case .enumerating(let count):
                ProgressView()
                Text(L10n.text(.fileCounting) + " · " + count.formatted())
            case .reading(let done, let total):
                ProgressView(value: Double(done), total: Double(total)).frame(width: 280)
                Text(L10n.text(.fileChecking) + " · " + ByteCount.string(done) + " / " + ByteCount.string(total))
            case .verifying(let done, let total):
                ProgressView(value: Double(done), total: Double(max(1, total))).frame(width: 280)
                Text(L10n.text(.fileChecking) + " · " + done.formatted() + " / " + total.formatted())
            }
        }.monospacedDigit().frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func summary(_ report: FileAnalysisResult) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 14) {
                if mode == .large {
                    metric(.fileCount, report.files.count.formatted())
                    metric(.fileLogical, ByteCount.string(report.totalSize))
                    metric(.filePhysical, ByteCount.string(report.totalAllocated))
                } else {
                    metric(.fileGroupCount, report.groups.count.formatted())
                    metric(.fileExtra, ByteCount.string(report.extraBytes))
                }
                Spacer()
                if report.skipped > 0 {
                    Text(L10n.text(.fileIgnored) + " " + report.skipped.formatted()).foregroundStyle(.secondary)
                }
            }
            if report.inaccessible > 0 {
                Label(L10n.text(.filePartial) + " " + report.inaccessible.formatted(), systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.orange)
            }
            if report.truncated { Text(L10n.text(.fileCapped)).foregroundStyle(.orange) }
        }
        .font(.callout).monospacedDigit()
    }

    private func metric(_ label: L10n.Copy, _ value: String) -> some View {
        HStack(spacing: 5) {
            Text(L10n.text(label)).foregroundStyle(.secondary)
            Text(value).fontWeight(.semibold)
        }.fixedSize()
    }

    private func rows(_ report: FileAnalysisResult) -> some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(report.files.prefix(page.limit)) { file in
                    fileRow(file)
                    Divider()
                }
                ForEach(report.groups.prefix(page.limit)) { group in
                    let open = page.expanded.contains(group.id)
                    Button {
                        if open { page.expanded.remove(group.id) } else { page.expanded.insert(group.id) }
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: open ? "chevron.down" : "chevron.right").frame(width: 12)
                            Text(group.id.lastPathComponent).fontWeight(.medium).lineLimit(1).truncationMode(.middle)
                            Spacer()
                            Text(group.files.count.formatted() + " × " + ByteCount.string(group.files[0].size))
                                .foregroundStyle(.secondary).monospacedDigit().fixedSize()
                                .help(L10n.text(.fileCopies) + " × " + L10n.text(.fileLogical))
                            Text(L10n.text(.fileExtra) + " " + ByteCount.string(group.extraBytes))
                                .fontWeight(.medium).monospacedDigit().fixedSize()
                                .frame(minWidth: 148, alignment: .trailing)
                        }
                        .padding(10).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).interactiveHover(cornerRadius: 6)
                    .accessibilityHint(L10n.text(open ? .fileCollapse : .fileExpand))
                    if open {
                        let remaining = group.files.lazy.filter { page.selection[$0.id] == nil }.prefix(2)
                        let retained = remaining.count == 1 ? remaining.first?.id : nil
                        ForEach(group.files) { file in
                            fileRow(file, last: file.id == retained).padding(.leading, 18)
                        }
                    }
                    Divider()
                }
                if max(report.groups.count, report.files.count) > page.limit {
                    Button(L10n.text(.fileMore)) { page.limit += 100 }.padding(8)
                }
            }
        }
        .scrollIndicators(.visible)
        .id(page.query)
        .background(.background, in: RoundedRectangle(cornerRadius: 8))
    }

    private func fileRow(_ file: AnalyzedFile, last: Bool = false) -> some View {
        let chosen = page.selection[file.id] != nil
        let allowed = file.canTrash()
        return HStack(spacing: 2) {
            if cleanFiles != nil {
                Toggle(file.url.lastPathComponent, isOn: Binding(get: { chosen }, set: { checked in
                    page.selection[file.id] = checked ? file.size : nil
                }))
                .labelsHidden().toggleStyle(.checkbox).disabled(last || !allowed)
                .help(L10n.text(!allowed ? .fileRestricted : last ? .fileLast : .cleanupReview))
            }
            AnalysisFileRow(file: file, retained: last)
        }
        .padding(.leading, 10)
        .background(Color.accentColor.opacity(chosen ? 0.10 : 0), in: RoundedRectangle(cornerRadius: 6))
    }

    private func prepare() {
        guard let report = page.visible, page.visibleQuery == page.query, !page.busy else { return }
        let selected = Set(page.selection.keys)
        page.checking = true
        let token = UUID()
        generation = token
        task = Task {
            defer { page.checking = false; page.progress = nil; task = nil }
            do {
                let prepared = try await FileCleanupReview.prepare(report: report, selected: selected) { done, total in
                    Task { @MainActor in
                        if generation == token && page.checking { page.progress = .reading(done, total) }
                    }
                }
                try Task.checkCancellation()
                review = prepared
            } catch is CancellationError {
                return
            } catch {
                finished(L10n.text(.fileRefused))
            }
        }
    }

    private func start() {
        guard let folder, !page.busy else { return }
        let minimum = page.minimum
        page = AnalysisPage(minimum: minimum, progress: .enumerating(0))
        let token = UUID()
        generation = token
        task = Task {
            defer { page.progress = nil; task = nil }
            do {
                let started = ContinuousClock.now
                let result = try await FileAnalysis.scan(root: folder, mode: mode, minimumBytes: Int64(minimum) * 1_000_000) { value in
                    Task { @MainActor in
                        if generation == token && page.busy { page.progress = value }
                    }
                }
                try Task.checkCancellation()
                page.elapsed = started.duration(to: .now)
                page.result = result
                page.visible = result
            } catch is CancellationError { page.message = .fileStopped }
            catch FileAnalysis.Failure.invalidRoot { page.message = .fileBadRoot }
            catch { page.message = .fileUnreadable }
        }
    }
}

private extension FileAnalysisResult {
    nonisolated func matching(_ term: String) async -> Self { filtered(term) }
}

private struct AnalysisFileRow: View {
    let file: AnalyzedFile
    let retained: Bool

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "doc").font(.title3).foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(file.url.lastPathComponent).fontWeight(.medium).lineLimit(1).truncationMode(.middle)
                    if retained {
                        Text(L10n.text(.fileKeep)).font(.caption.weight(.medium)).fixedSize()
                            .padding(.horizontal, 6).background(.quaternary, in: Capsule())
                    }
                }
                Text(file.url.deletingLastPathComponent().path).font(.caption).foregroundStyle(.secondary)
                    .lineLimit(1).truncationMode(.middle).textSelection(.enabled)
            }
            .help(file.url.path + " · " + file.modified.formatted())
            Spacer()
            VStack(alignment: .trailing, spacing: 3) {
                Text(ByteCount.string(file.size)).fontWeight(.medium)
                Text(L10n.text(.filePhysical) + " " + ByteCount.string(file.allocated))
                    .font(.caption).foregroundStyle(.secondary)
            }.monospacedDigit().fixedSize()
            Button { FinderReveal.reveal(file.url) } label: {
                Image(systemName: "folder")
            }.help(L10n.text(.fileOpen)).accessibilityLabel(L10n.text(.fileOpen))
        }.padding(.horizontal, 10).padding(.vertical, 7)
    }
}

private struct FileTrashConfirmation: View {
    let review: FileCleanupReview
    let summary: String
    let confirm: () async -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var acknowledged = false
    @State private var moving = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label(L10n.text(.cleanupReview), systemImage: "trash").font(.title2.bold())
                Spacer()
                Text(summary).monospacedDigit()
            }
            Text(L10n.text(.cleanupReviewDescription)).foregroundStyle(.secondary)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 8) {
                    ForEach(review.entries) { entry in
                        HStack(alignment: .top) {
                            Image(systemName: "trash").foregroundStyle(.red)
                            Text(verbatim: entry.file.url.path).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            Text(ByteCount.string(entry.file.size)).monospacedDigit().fixedSize()
                        }
                        if let keeper = entry.keeper {
                            Label(L10n.text(.fileKeep) + "  " + keeper.url.path, systemImage: "checkmark.shield")
                                .foregroundStyle(.secondary).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                        }
                        Divider()
                    }
                }.padding(12)
            }.background(.background, in: RoundedRectangle(cornerRadius: 8))
            Toggle(L10n.text(.filePersonal), isOn: $acknowledged).disabled(moving)
            HStack {
                Spacer()
                Button(L10n.cancel()) { dismiss() }.keyboardShortcut(.cancelAction).disabled(moving)
                Button(role: .destructive) {
                    moving = true
                    Task { await confirm() }
                } label: {
                    Text(L10n.text(moving ? .cleanupMoving : .cleanupMoveTrash))
                }
                .disabled(!acknowledged || moving)
            }
        }
        .padding(20).frame(width: 636, height: min(412, 216 + CGFloat(review.entries.count) * 84))
        .interactiveDismissDisabled(moving)
    }
}
