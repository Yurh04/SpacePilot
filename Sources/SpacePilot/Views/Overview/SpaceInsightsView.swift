import SpacePilotCore
import SwiftUI

struct SpaceGoalRow: View {
    let total: Int64
    let available: Int64
    let candidates: Int64
    let openStorage: () -> Void

    @AppStorage("spaceGoalGB") private var customGB = 0
    @State private var draft: SpaceGoalDraft?

    var body: some View {
        let goal = SpaceGoal(total: total, available: available, candidates: candidates, customGB: customGB)
        HStack(spacing: 12) {
            Image(systemName: "target").font(.title2).foregroundStyle(.tint)
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(L10n.text(.spaceGoal))
                    Text(ByteCount.string(goal.target)).fontWeight(.semibold)
                    Text(goal.deficit == 0 ? L10n.text(.goalReached)
                         : L10n.text(.goalShort) + " " + ByteCount.string(goal.deficit))
                        .foregroundStyle(goal.deficit == 0 ? Color.green : Color.secondary)
                }
                if goal.deficit > 0 {
                    Text(goal.estimatedDeficit == 0 ? L10n.text(.goalCovered)
                         : L10n.text(.goalAfter) + " " + ByteCount.string(goal.estimatedDeficit))
                        .font(.callout).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 0)
            if goal.estimatedDeficit > 0 {
                Button(L10n.text(.overviewViewLargestItems), action: openStorage).buttonStyle(.link)
            }
            Button(L10n.text(.changeGoal)) {
                draft = SpaceGoalDraft(customGB: customGB, total: total)
            }
            .popover(item: $draft) { initial in
                SpaceGoalEditor(draft: initial) { value in
                    customGB = value
                    draft = nil
                }
            }
        }
        .help(L10n.text(.goalHint))
    }
}

// Each presentation gets one complete draft. Cancel never writes preferences.
struct SpaceGoalDraft: Identifiable {
    let id = UUID()
    let limit: Int
    var automatic: Bool
    var input: String

    init(customGB: Int, total: Int64) {
        limit = max(0, Int(total / SpaceGoal.gigabyte))
        automatic = customGB <= 0 || customGB > limit
        let defaultGB = Int((Double(total) / Double(SpaceGoal.gigabyte) / 5).rounded())
        input = String(automatic ? max(1, defaultGB) : customGB)
    }

    var value: Int? {
        if automatic { return 0 }
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.allSatisfy({ $0.isASCII && $0.isNumber }),
              let number = Int(text), number > 0, number <= limit else { return nil }
        return number
    }
}

private struct SpaceGoalEditor: View {
    @State var draft: SpaceGoalDraft
    let save: (Int) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label(L10n.text(.spaceGoal), systemImage: "target").font(.headline)
            Toggle(L10n.text(.goalDefault), isOn: $draft.automatic)
            if !draft.automatic {
                HStack {
                    Text(L10n.text(.goalCustom))
                    TextField(L10n.text(.goalCustom), text: $draft.input)
                        .labelsHidden().frame(width: 90)
                }
                Text("\(L10n.text(.goalLimit)) \(draft.limit) GB")
                    .font(.caption).foregroundStyle(draft.value != nil ? Color.secondary : Color.orange)
            }
            Text(L10n.text(.goalHint)).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer()
                Button(L10n.cancel()) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(L10n.text(.goalSave)) {
                    if let value = draft.value { save(value) }
                }
                .keyboardShortcut(.defaultAction)
                .disabled(draft.value == nil)
            }
        }
        .padding(18).frame(width: 332)
    }
}

struct SpaceGrowthView: View {
    let model: AppModel
    @State var range: StorageChangeTimeRange
    @Environment(\.dismiss) private var dismiss
    @AppStorage("ignoredGrowthSources") private var ruleData = Data()
    @State private var viewingRules = false
    @State private var result: SpaceGrowth?
    @State private var limit = 20
    @State private var missing = false

    private struct Request: Equatable {
        let range: StorageChangeTimeRange
        let history: StorageChangeHistory
        let projects: [ApprovedProjectRoot]
        let snapshotID: UUID?
    }

    private var ignored: Set<SpaceGrowth.Source> {
        (try? JSONDecoder().decode(Set<SpaceGrowth.Source>.self, from: ruleData)) ?? []
    }

    private func toggle(_ source: SpaceGrowth.Source) {
        var rules = ignored
        if !rules.insert(source).inserted { rules.remove(source) }
        if let data = try? JSONEncoder().encode(rules) { ruleData = data }
        if rules.isEmpty { viewingRules = false }
    }

    var body: some View {
        let request = Request(range: range, history: model.storageChangeHistory,
                              projects: model.approvedProjectRoots, snapshotID: model.latestSnapshot?.id)
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Label(L10n.text(.growthSources), systemImage: "chart.line.uptrend.xyaxis").font(.title2.bold())
                Spacer()
                Picker(L10n.text(.storageChangesRange), selection: $range) {
                    Text(L10n.text(.storageChanges24Hours)).tag(StorageChangeTimeRange.day)
                    Text(L10n.text(.storageChanges7Days)).tag(StorageChangeTimeRange.week)
                    Text(L10n.text(.storageChanges30Days)).tag(StorageChangeTimeRange.month)
                }
                .pickerStyle(.segmented).labelsHidden().frame(width: 262)
                .disabled(viewingRules)
            }
            if viewingRules {
                rules
            } else if let result {
                summary(result)
                ranking(result)
            } else {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            HStack {
                Button {
                    viewingRules.toggle()
                } label: {
                    if viewingRules {
                        Label(L10n.text(.growthSources), systemImage: "chevron.left")
                    } else {
                        Text("\(L10n.text(.growthIgnored)) (\(ignored.count))")
                    }
                }
                Spacer()
                Button(L10n.text(.aiUpdateConfirmClose)) { dismiss() }.keyboardShortcut(.cancelAction)
            }
        }
        .padding(22).frame(width: 680, height: 520)
        .onChange(of: range) { limit = 20 }
        .task(id: request) {
            let snapshot = model.latestSnapshot
            let value = await Task.detached(priority: .userInitiated) {
                SpaceGrowth(history: request.history, range: request.range,
                            projects: request.projects, applications: snapshot?.applications ?? [],
                            items: snapshot?.items ?? [])
            }.value
            guard !Task.isCancelled else { return }
            result = value
        }
        .alert(L10n.text(.growthMissing), isPresented: $missing) {}
    }

    private func summary(_ value: SpaceGrowth) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 24) {
                metric(.growthTotal, value.incomplete && value.growthBytes == 0
                       ? "—" : ByteCount.string(value.growthBytes))
                metric(.storageChangesDiskDelta, value.availableDelta.map {
                    ($0 > 0 ? "+" : "") + ByteCount.string($0)
                } ?? "—")
                metric(.growthSamples, String(value.sampleCount))
            }
            if value.estimatedBytes > 0 {
                Text("\(L10n.text(.growthEstimate)) · \(ByteCount.string(value.estimatedBytes))")
                    .font(.caption).foregroundStyle(.secondary)
            }
            if let first = value.firstSample, let last = value.lastSample, value.availableDelta != nil {
                Text(first.formatted(date: .abbreviated, time: .shortened) + "  →  "
                     + last.formatted(date: .abbreviated, time: .shortened))
                    .foregroundStyle(.secondary)
            } else {
                Text(L10n.text(.growthUnavailable)).foregroundStyle(.secondary)
            }
            if value.incomplete {
                Label(L10n.text(value.openGap ? .growthGap : .growthPartial),
                      systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
            }
            if let coverage = model.latestSnapshot?.coverage, !coverage.isComplete {
                Label(L10n.inaccessibleFolderCount(coverage.deniedPaths.count), systemImage: "lock")
                    .foregroundStyle(.secondary)
            }
        }
        .font(.callout)
        .padding(14).frame(maxWidth: .infinity, alignment: .leading)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 12))
    }

    private func metric(_ label: L10n.Copy, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(L10n.text(label)).foregroundStyle(.secondary)
            Text(value).monospacedDigit().font(.title2.weight(.semibold))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var rules: some View {
        VStack(alignment: .leading) {
            Text(L10n.text(.growthIgnoreNote)).foregroundStyle(.secondary)
            List(ignored.sorted { $0.key < $1.key }, id: \.self) { source in
                HStack {
                    Text(source.key).lineLimit(2).truncationMode(.middle).help(source.key)
                    Spacer()
                    Button(L10n.text(.growthRestore)) { toggle(source) }
                }
            }
            .overlay {
                if ignored.isEmpty {
                    ContentUnavailableView(L10n.noData(), systemImage: "eye.slash")
                }
            }
        }
    }

    private func ranking(_ value: SpaceGrowth) -> some View {
        let rules = ignored
        let visible = value.groups.lazy.filter { !rules.contains($0.id) }.prefix(limit + 1)
        return VStack(alignment: .leading, spacing: 8) {
            Text(L10n.text(.growthScope)).font(.callout).foregroundStyle(.secondary)
            if visible.isEmpty {
                ContentUnavailableView {
                    Label(L10n.text(value.groups.isEmpty ? .growthEmpty : .growthHidden),
                          systemImage: "chart.bar")
                } description: {
                    Text(L10n.text(value.groups.isEmpty ? .growthRecording : .growthIgnoreNote))
                }
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 10) {
                        ForEach(Array(visible.prefix(limit))) { group in
                            GrowthRow(group: group, ignore: { toggle(group.id) }, reveal: reveal)
                            Divider()
                        }
                        if visible.count > limit {
                            Button(L10n.text(.growthMore)) { limit += 20 }
                        }
                    }.padding(.trailing, 8)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func reveal(_ url: URL) {
        Task {
            let exists = await Task.detached { FileManager.default.fileExists(atPath: url.path) }.value
            if exists { FinderReveal.reveal(url) } else { missing = true }
        }
    }
}

private struct GrowthRow: View {
    let group: SpaceGrowth.Group
    let ignore: () -> Void
    let reveal: (URL) -> Void
    @State private var limit = 10

    private var label: L10n.Copy {
        switch group.id {
        case .project: .growthProject
        case .application: .growthMatched
        case .folder: .growthFolder
        }
    }

    var body: some View {
        DisclosureGroup {
            ForEach(group.entries.prefix(limit)) { entry in
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(verbatim: entry.url.path).lineLimit(1).truncationMode(.middle)
                            .help(entry.url.path).textSelection(.enabled)
                        HStack {
                            Text(entry.observedAt.formatted(date: .abbreviated, time: .shortened))
                            Text(L10n.text(entry.kind == .added ? .storageChangesAdded : .storageChangesGrown))
                            if entry.isAggregated { Text(L10n.text(.growthAggregate)) }
                            if entry.confidence == .estimated { Text(L10n.text(.growthEstimate)) }
                        }.font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text("+" + ByteCount.string(entry.deltaBytes)).monospacedDigit()
                    Button(L10n.text(.revealFinder)) { reveal(entry.url) }
                }.padding(.vertical, 4)
            }
            if group.entries.count > limit {
                Button(L10n.text(.growthMore)) { limit += 10 }
            }
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(verbatim: group.title).font(.headline).lineLimit(1)
                    Text("\(L10n.text(label)) · \(group.id.key)").lineLimit(1)
                        .truncationMode(.middle).font(.caption).foregroundStyle(.secondary).help(group.id.key)
                }
                Spacer()
                Text("+" + ByteCount.string(group.bytes)).fontWeight(.semibold).monospacedDigit()
                Button(L10n.text(.growthIgnore), action: ignore).help(L10n.text(.growthIgnoreNote))
            }
        }
    }
}
