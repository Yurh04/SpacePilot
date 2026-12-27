import SpacePilotCore
import SwiftUI

struct AppDataBreakdownButton: View {
    let profile: AppDataProfile
    let name: String
    let report: AppDataBreakdown?
    let reading: Bool
    let pending: Bool
    let timedOut: Bool
    let issue: ContainerReadIssue?
    let refresh: () -> Void
    let rebuild: () -> Void
    @State private var presented = false

    @State private var selected: AppDataCategory?
    @State private var changed = false

    var body: some View {
        Button {
            selected = nil
            presented = true
        } label: {
            Label(L10n.text(.wxBreakdown), systemImage: "chart.bar.xaxis")
        }
        .fixedSize()
        .popover(isPresented: $presented) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    if let selected {
                        Button { self.selected = nil } label: {
                            Label(L10n.text(.wxBreakdown), systemImage: "chevron.left")
                        }.buttonStyle(.link)
                        Text(L10n.text(selected.title)).font(.headline)
                    } else {
                        Text(profile == .weChat ? L10n.text(.wxTitle) : name).font(.headline).lineLimit(1)
                    }
                    Spacer()
                    if let report {
                        Text(ByteCount.string(selected.map { report.allocated[$0, default: 0] } ?? report.total)).font(.headline).monospacedDigit()
                    }
                }
                if selected == nil {
                    Text(L10n.text(profile == .weChat ? .wxScope : .dataScope)).font(.caption).foregroundStyle(.secondary)
                        .help("~/" + profile.relativeRoot)
                }
                if let report {
                    if let selected {
                        details(report, category: selected)
                    } else {
                        distribution(report)
                    }
                    Divider()
                    Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 4) {
                        GridRow {
                            Text(L10n.text(.wxAt))
                            Text(report.measuredAt, format: .dateTime.month().day().hour().minute().second())
                        }
                        GridRow {
                            Text(L10n.text(.wxRead))
                            Text(report.readDirectories.formatted())
                        }
                        GridRow {
                            Text(L10n.text(.wxReused))
                            Text(report.reusedDirectories.formatted())
                        }
                    }
                    .font(.caption).monospacedDigit()
                }
                Text(L10n.text(selected.map { $0 == .cache || $0 == .temporary ? .dataReview : .dataProtect }
                                ?? (profile == .weChat ? .wxNote : .dataNote)))
                    .font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack {
                    if reading {
                        ProgressView().controlSize(.small)
                        Text(L10n.text(.appReadingData))
                    } else if pending {
                        Text(L10n.text(.appAccessPending))
                    } else if timedOut {
                        Text(L10n.text(.appAnalysisTimeout))
                    } else if issue == .missingContainer {
                        Text(L10n.text(profile == .weChat ? .wxMissing : .dataMissing))
                    } else if issue == .inaccessible {
                        Text(L10n.text(.appContainerUnavailable))
                    } else if issue == .needsRefresh {
                        Text(L10n.text(.appContainerPending))
                    }
                    Spacer(minLength: 4)
                    if !reading && !pending {
                        if report != nil {
                            Button(L10n.text(.wxRebuild), action: rebuild)
                        }
                        Button(L10n.text(report == nil ? (profile == .weChat ? .wxStart : .dataStart) : .appUpdateSize), action: refresh)
                            .buttonStyle(.borderedProminent)
                    }
                }
                .font(.caption)
            }
            .padding(18)
            .frame(width: 394)
        }
    }

    @ViewBuilder private func distribution(_ report: AppDataBreakdown) -> some View {
        let categories = AppDataCategory.allCases.filter {
            report.allocated[$0, default: 0] > 0 || report.changes[$0] != nil
        }.sorted { report.allocated[$0, default: 0] > report.allocated[$1, default: 0] }
        if categories.isEmpty { Text(L10n.text(.wxEmpty)) }
        ScrollView {
            VStack(spacing: 0) {
                ForEach(categories, id: \.self) { category in
                    let size = report.allocated[category, default: 0]
                    Button {
                        changed = size == 0
                        selected = category
                    } label: {
                        VStack(spacing: 3) {
                            HStack {
                                Text(L10n.text(category.title))
                                Spacer()
                                Text(ByteCount.string(size)).monospacedDigit()
                                Image(systemName: "chevron.right").font(.caption2).foregroundStyle(.secondary)
                            }
                            GeometryReader { geo in
                                let ratio = CGFloat(size) / CGFloat(max(1, report.total))
                                Capsule().fill(.secondary.opacity(0.13))
                                    .overlay(alignment: .leading) {
                                        Capsule().fill(category.tint)
                                            .frame(width: size > 0 ? max(2, geo.size.width * ratio) : 0)
                                    }
                            }
                            .frame(height: 4).accessibilityHidden(true)
                        }
                        .padding(.horizontal, 8).frame(height: 39).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .interactiveHover(cornerRadius: 6)
                }
            }
        }
        .frame(height: CGFloat(min(7, categories.count)) * 39)
    }

    private func details(_ report: AppDataBreakdown, category: AppDataCategory) -> some View {
        let rows = (changed ? report.changes : report.folders)[category] ?? []
        return VStack(alignment: .leading, spacing: 8) {
            Picker("", selection: $changed) {
                Text(L10n.text(.dataLargest)).tag(false)
                Text(L10n.text(.dataChanged)).tag(true)
            }.labelsHidden().pickerStyle(.segmented)
            Text(L10n.text(changed ? .dataDelta : .dataDirect)).font(.caption).foregroundStyle(.secondary)
            ScrollView {
                if rows.isEmpty {
                    Text(L10n.text(report.hasComparison ? .dataNoChange : .dataBaseline))
                        .foregroundStyle(.secondary).padding(.top, 28)
                }
                VStack(spacing: 0) {
                    ForEach(rows) { row in
                        let path = row.id.isEmpty ? L10n.text(.dataRoot) : row.id
                        HStack {
                            Text(path).lineLimit(1).truncationMode(.middle)
                                .help(report.root.appending(path: row.id).path)
                                .textSelection(.enabled)
                            Spacer()
                            if changed, let delta = row.change {
                                Text((delta > 0 ? "+" : "−") + ByteCount.string(abs(delta)))
                                    .foregroundStyle(delta > 0 ? Color.orange : Color.green)
                            } else {
                                Text(ByteCount.string(row.allocated))
                            }
                        }
                        .monospacedDigit().frame(height: 32)
                        Divider()
                    }
                }
            }.frame(height: 212)
        }
    }
}

private extension AppDataCategory {
    var tint: Color {
        switch self {
        case .other, .logs: .secondary
        case .video, .siteData: .indigo
        case .cache, .temporary: .teal
        case .database, .profile: .purple
        case .files, .audio: .orange
        default: .accentColor
        }
    }

    var title: L10n.Copy {
        switch self {
        case .attachments: .wxAttachments
        case .video: .wxVideo
        case .files: .wxFiles
        case .images: .wxImages
        case .audio: .wxAudio
        case .database: .wxDatabase
        case .cache: .wxCache
        case .temporary: .wxTemporary
        case .logs: .dataLogs
        case .extensions: .dataExtensions
        case .siteData: .dataSites
        case .profile: .dataProfile
        case .other: .wxOther
        }
    }
}
