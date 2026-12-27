import AppKit
import SpacePilotCore
import SwiftUI

struct FileAnalysisView: View {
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

            AnalysisResults(mode: mode, folder: folder, page: mode == .large ? $large : $duplicates)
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
    var result: FileAnalysisResult?
    var visible: FileAnalysisResult?
    var message: L10n.Copy?
    var progress: FileAnalysis.Progress?
    var query = ""
    var expanded = Set<URL>()
    var limit = 100
    var busy: Bool { progress != nil }
}

private struct AnalysisResults: View {
    let mode: FileAnalysisMode
    let folder: URL?
    @Binding var page: AnalysisPage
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
                if page.result != nil {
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
            if let progress = page.progress {
                loading(progress)
            } else if let report = page.visible {
                summary(report)
                if report.files.isEmpty && report.groups.isEmpty {
                    placeholder(page.query.isEmpty ? .fileNoHits : .fileNoFilter)
                } else {
                    rows(report)
                }
                if mode == .duplicates {
                    Text(L10n.text(.fileEstimate)).font(.caption).foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            } else {
                placeholder(page.message ?? .fileChoice)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onChange(of: page.minimum) { page = AnalysisPage(minimum: page.minimum) }
        .task(id: page.query) {
            guard let result = page.result else { return }
            let query = page.query
            if !query.isEmpty { try? await Task.sleep(for: .milliseconds(150)) }
            guard !Task.isCancelled else { return }
            let filtered = await result.matching(query)
            guard !Task.isCancelled, page.query == query, page.result != nil else { return }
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
                    AnalysisFileRow(file: file)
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
                        ForEach(group.files) { file in
                            AnalysisFileRow(file: file).padding(.leading, 18)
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

    private func start() {
        guard let folder, !page.busy else { return }
        let minimum = page.minimum
        page = AnalysisPage(minimum: minimum, progress: .enumerating(0))
        let token = UUID()
        generation = token
        task = Task {
            defer { page.progress = nil; task = nil }
            do {
                let result = try await FileAnalysis.scan(root: folder, mode: mode, minimumBytes: Int64(minimum) * 1_000_000) { value in
                    Task { @MainActor in
                        if generation == token && page.busy { page.progress = value }
                    }
                }
                try Task.checkCancellation()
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

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "doc").font(.title3).foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 3) {
                Text(file.url.lastPathComponent).fontWeight(.medium).lineLimit(1).truncationMode(.middle)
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
