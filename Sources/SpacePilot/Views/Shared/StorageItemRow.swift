import SpacePilotCore
import SwiftUI

struct StorageItemRow: View {
    let item: ScannedItem
    let owner: ApplicationRecord?
    let showsPath: Bool
    @State private var showsEvidence = false

    private var title: String { owner?.name ?? item.url.lastPathComponent }
    private var subtitle: String {
        item.category == .cache ? L10n.text(.cacheHint) : L10n.explanation(item.explanation)
    }

    var body: some View {
        HStack {
            FileSystemItemIcon(url: owner?.url ?? item.url, size: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: title).fontWeight(.medium).lineLimit(1)
                Text(verbatim: subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .frame(width: showsPath ? 246 : nil, alignment: .leading)
            if showsPath {
                StoragePathLabel(path: item.url.path(percentEncoded: false))
                    .font(.callout)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                Spacer()
            }
            Text(L10n.name(for: item.category)).font(.caption).foregroundStyle(.secondary)
            Button(L10n.text(.usageBreakdown), systemImage: "info.circle") { showsEvidence = true }
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
                .popover(isPresented: $showsEvidence) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(verbatim: title).font(.headline)
                        Text(verbatim: L10n.explanation(item.explanation))
                        Text(verbatim: item.url.path).foregroundStyle(.secondary).textSelection(.enabled)
                        Button(L10n.text(.revealFinder)) { FinderReveal.reveal(item.url) }
                    }
                    .frame(width: 320, alignment: .leading).padding()
                }
            Text(ByteCount.string(item.allocatedSize))
                .frame(minWidth: 85, alignment: .trailing)
                .monospacedDigit()
                .foregroundStyle(.secondary)
        }
        .onDoubleClickRevealInFinder(item.url)
        .interactiveHover(cornerRadius: 6)
        .contextMenu { Button(L10n.text(.revealFinder)) { FinderReveal.reveal(item.url) } }
        .accessibilityElement(children: .contain)
    }
}

struct StoragePathLabel: View {
    let path: String

    var body: some View {
        Text(verbatim: (path as NSString).abbreviatingWithTildeInPath)
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .truncationMode(.middle)
            .help(path)
            .accessibilityLabel(path)
    }
}
