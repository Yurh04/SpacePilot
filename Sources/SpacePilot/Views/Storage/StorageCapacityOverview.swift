import SpacePilotCore
import SwiftUI

struct StorageCapacityHeader: View {
    let projection: StorageProjection
    var dashboard = false
    var openApplications: (() -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            if !dashboard {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline) {
                        diskTitle
                        Spacer()
                        usageSummary
                    }

                    VStack(alignment: .leading, spacing: 3) {
                        diskTitle
                        usageSummary
                    }
                }
            }
            StorageSegmentedCapacityBar(segments: barSegments)
                .frame(height: 18)
                .accessibilityLabel(L10n.text(.storageUsed))
                .accessibilityValue(usageSummaryText)

            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: 192), spacing: 12)],
                alignment: .leading,
                spacing: 7
            ) {
                ForEach(legendEntries.filter { !dashboard || $0.id != "available" }) { entry in
                    if entry.id == "app-bundles", let openApplications {
                        Button(action: openApplications) {
                            StorageLegendEntryView(entry: entry)
                                .foregroundStyle(.tint)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.link)
                    } else {
                        StorageLegendEntryView(entry: entry)
                    }
                }
            }

            if projection.analyzedExcessBytes > 0 {
                Label(L10n.text(.capacityOverlap), systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.orange).font(.callout)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if dashboard {
                ViewThatFits(in: .horizontal) {
                    HStack {
                        usageSummary
                        Spacer()
                        analyzedLabel
                    }
                    VStack(alignment: .leading) {
                        usageSummary
                        analyzedLabel
                    }
                }
                .font(.callout)
            } else {
                analyzedLabel.font(.caption)
            }
        }
        .padding(dashboard ? 0 : 16)
    }

    private var analyzedLabel: some View {
        Text("\(L10n.text(.overviewAnalyzedLocally))  \(ByteCount.string(projection.analyzedBytes))")
            .foregroundStyle(.secondary)
    }

    private var diskTitle: some View {
        HStack(spacing: 7) {
            Image(systemName: "internaldrive.fill")
                .foregroundStyle(.secondary)
            Text(verbatim: L10n.text(.storageInternalDisk))
                .font(.headline)
        }
    }

    private var usageSummaryText: String {
        L10n.usedSpace(
            ByteCount.string(projection.usedBytes),
            total: ByteCount.string(projection.totalCapacity)
        )
    }

    private var usageSummary: some View {
        Text(verbatim: usageSummaryText)
            .foregroundStyle(.secondary)
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.85)
    }

    private var barSegments: [StorageCapacitySegment] {
        let analyzedForBar = min(projection.analyzedBytes, projection.usedBytes)
        let scale = projection.analyzedBytes > 0
            ? Double(analyzedForBar) / Double(projection.analyzedBytes)
            : 0
        var result: [StorageCapacitySegment] = analyzedEntries.compactMap { entry in
            let bytes = Int64((Double(entry.bytes) * scale).rounded(.down))
            guard bytes > 0 else { return nil }
            return StorageCapacitySegment(id: entry.id, bytes: bytes, color: entry.color)
        }
        if projection.unattributedBytes > 0 {
            result.append(StorageCapacitySegment(
                id: "unattributed",
                bytes: projection.unattributedBytes,
                color: .gray.opacity(0.72)
            ))
        }
        if projection.availableBytes > 0 {
            result.append(StorageCapacitySegment(
                id: "available",
                bytes: projection.availableBytes,
                color: .gray.opacity(0.18)
            ))
        }
        return result
    }

    private var analyzedEntries: [StorageLegendEntry] {
        let visibleCategoryCount = 5
        var entries = projection.categories.prefix(visibleCategoryCount).map { summary in
            StorageLegendEntry(
                id: "category.\(summary.category.rawValue)",
                title: L10n.name(for: summary.category),
                bytes: summary.allocatedSize,
                color: StorageCategoryAppearance.color(for: summary.category)
            )
        }
        if projection.applicationBundleBytes > 0 {
            entries.insert(StorageLegendEntry(
                id: "app-bundles", title: L10n.text(.appBundles),
                bytes: projection.applicationBundleBytes, color: .indigo
            ), at: 0)
        }
        let otherBytes = projection.categories.dropFirst(visibleCategoryCount)
            .reduce(Int64(0)) { $0 + $1.allocatedSize }
        if otherBytes > 0 {
            entries.append(StorageLegendEntry(
                id: "other-analyzed",
                title: L10n.text(.storageOtherAnalyzed),
                bytes: otherBytes,
                color: .blue.opacity(0.55)
            ))
        }
        return entries
    }

    private var legendEntries: [StorageLegendEntry] {
        var entries = analyzedEntries
        if projection.unattributedBytes > 0 {
            entries.append(StorageLegendEntry(
                id: "unattributed",
                title: L10n.text(.storageUnattributed),
                bytes: projection.unattributedBytes,
                color: .gray.opacity(0.72)
            ))
        }
        if projection.availableBytes > 0 {
            entries.append(StorageLegendEntry(
                id: "available",
                title: L10n.text(.storageAvailable),
                bytes: projection.availableBytes,
                color: .gray.opacity(0.24)
            ))
        }
        return entries
    }

}

enum StorageCategoryAppearance {
    static func color(for category: ItemCategory) -> Color {
        switch category {
        case .application: .red
        case .installer: .pink
        case .personal: .orange
        case .developer: .green
        case .aiData: .purple
        case .cache: .yellow
        case .log: .brown
        case .conversation: .mint
        case .model: .indigo
        case .plugin: .cyan
        case .skill: .teal
        case .system: .gray
        case .unclassified: .blue.opacity(0.55)
        }
    }

    static func symbol(for category: ItemCategory) -> String {
        switch category {
        case .application: "app.fill"
        case .installer: "shippingbox.and.arrow.backward.fill"
        case .personal: "doc.fill"
        case .developer: "hammer.fill"
        case .aiData: "brain.head.profile.fill"
        case .cache: "shippingbox.fill"
        case .log: "text.alignleft"
        case .conversation: "bubble.left.and.bubble.right.fill"
        case .model: "cube.fill"
        case .plugin: "puzzlepiece.extension.fill"
        case .skill: "wand.and.stars"
        case .system: "gearshape.fill"
        case .unclassified: "questionmark.folder.fill"
        }
    }
}

private struct StorageSegmentedCapacityBar: View {
    let segments: [StorageCapacitySegment]

    var body: some View {
        GeometryReader { geometry in
            let spacing = 2.0
            let total = max(segments.reduce(0.0) { $0 + Double($1.bytes) }, 1)
            let usableWidth = max(
                0,
                geometry.size.width - spacing * Double(max(segments.count - 1, 0))
            )
            HStack(spacing: spacing) {
                ForEach(segments) { segment in
                    Rectangle()
                        .fill(segment.color)
                        .frame(width: usableWidth * Double(segment.bytes) / total)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .background(.quinary)
            .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .stroke(.separator.opacity(0.35), lineWidth: 0.5)
            }
        }
    }
}

private struct StorageLegendEntryView: View {
    let entry: StorageLegendEntry

    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(entry.color)
                .frame(width: 8, height: 8)
            Text(entry.title)
                .font(.callout)
                .lineLimit(2)
            Spacer(minLength: 4)
            Text(ByteCount.string(entry.bytes))
                .font(.callout)
                .fixedSize()
                .foregroundStyle(.secondary)
                .monospacedDigit()
                .lineLimit(1)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: entry.title))
        .accessibilityValue(Text(verbatim: ByteCount.string(entry.bytes)))
    }
}

private struct StorageCapacitySegment: Identifiable {
    let id: String
    let bytes: Int64
    let color: Color
}

private struct StorageLegendEntry: Identifiable {
    let id: String
    let title: String
    let bytes: Int64
    let color: Color
}
