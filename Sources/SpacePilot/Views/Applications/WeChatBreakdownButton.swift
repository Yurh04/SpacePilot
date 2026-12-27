import SpacePilotCore
import SwiftUI

struct WeChatBreakdownButton: View {
    let report: WeChatBreakdown?
    let reading: Bool
    let pending: Bool
    let timedOut: Bool
    let issue: ContainerReadIssue?
    let refresh: () -> Void
    let rebuild: () -> Void
    @State private var presented = false

    var body: some View {
        Button {
            presented = true
        } label: {
            Label(L10n.text(.wxBreakdown), systemImage: "chart.bar.xaxis")
        }
        .fixedSize()
        .popover(isPresented: $presented) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text(L10n.text(.wxTitle)).font(.headline)
                    Spacer()
                    if let report {
                        Text(ByteCount.string(report.total)).font(.headline).monospacedDigit()
                    }
                }
                Text(L10n.text(.wxScope)).font(.caption).foregroundStyle(.secondary)
                if let report {
                    distribution(report)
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
                Text(L10n.text(.wxNote))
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
                        Text(L10n.text(.wxMissing))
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
                        Button(L10n.text(report == nil ? .wxStart : .appUpdateSize), action: refresh)
                            .buttonStyle(.borderedProminent)
                    }
                }
                .font(.caption)
            }
            .padding(18)
            .frame(width: 350)
        }
    }

    @ViewBuilder private func distribution(_ report: WeChatBreakdown) -> some View {
        let categories = WeChatCategory.allCases.filter { report.allocated[$0, default: 0] > 0 }
            .sorted { report.allocated[$0, default: 0] > report.allocated[$1, default: 0] }
        if categories.isEmpty {
            Text(L10n.text(.wxEmpty))
        }
        ForEach(categories, id: \.self) { category in
            let size = report.allocated[category, default: 0]
            VStack(spacing: 3) {
                HStack {
                    Text(L10n.text(category.title))
                    Spacer()
                    Text(ByteCount.string(size)).monospacedDigit()
                }
                ProgressView(value: Double(size), total: Double(max(1, report.total)))
                    .progressViewStyle(.linear)
                    .accessibilityHidden(true)
            }
            .accessibilityElement(children: .combine)
        }
    }
}

private extension WeChatCategory {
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
        case .other: .wxOther
        }
    }
}
