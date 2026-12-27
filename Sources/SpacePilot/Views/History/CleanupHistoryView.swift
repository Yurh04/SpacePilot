import SpacePilotCore
import SwiftUI

struct CleanupHistoryView: View {
    let transactions: [CleanupTransaction]
    @State private var expandedTransactionIDs: Set<UUID> = []

    var body: some View {
        if transactions.isEmpty {
            ContentUnavailableView {
                Label(L10n.text(.cleanupHistoryEmpty), systemImage: "clock.arrow.circlepath")
            } description: {
                Text(verbatim: L10n.text(.cleanupHistoryEmptyDescription))
            }
            .navigationTitle(L10n.cleanupHistory())
        } else {
            let hoverRows = transactions.flatMap { transaction -> [Bool] in
                var rows = [true]
                if expandedTransactionIDs.contains(transaction.id) {
                    rows.append(contentsOf: transaction.outcomes.map { outcome in
                        FinderReveal.cleanupHistoryURL(
                            resultingURL: outcome.resultingURL,
                            sourceURL: outcome.sourceURL
                        ) != nil
                    })
                }
                return rows
            }
            List(transactions) { transaction in
                DisclosureGroup(isExpanded: expansionBinding(for: transaction.id)) {
                    ForEach(transaction.outcomes) { outcome in
                        let revealURL = FinderReveal.cleanupHistoryURL(
                            resultingURL: outcome.resultingURL,
                            sourceURL: outcome.sourceURL
                        )
                        let displayURL = revealURL
                            ?? outcome.sourceURL
                            ?? outcome.resultingURL
                        if let displayURL {
                            HStack(alignment: .top, spacing: 12) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(displayURL.lastPathComponent)
                                    let parentPath = displayURL.deletingLastPathComponent()
                                        .path(percentEncoded: false)
                                    Text(parentPath)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .accessibilityLabel(
                                            "\(L10n.location()): \(parentPath)"
                                        )
                                    Text(verbatim: L10n.cleanupOutcomeMessage(outcome))
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                VStack(alignment: .trailing, spacing: 2) {
                                    if let bytes = outcome.sourceAllocatedSize {
                                        Text(ByteCount.string(bytes))
                                            .monospacedDigit()
                                    }
                                    Text(verbatim: L10n.name(for: outcome.status))
                                        .foregroundStyle(outcome.status == .failed ? Color.red : .secondary)
                                }
                            }
                            .onDoubleClickRevealInFinder(revealURL)
                        } else {
                            LabeledContent(
                                L10n.cleanupOutcomeMessage(outcome.message, status: outcome.status),
                                value: L10n.name(for: outcome.status)
                            )
                        }
                    }
                } label: {
                    HStack(spacing: 16) {
                        VStack(alignment: .leading, spacing: 5) {
                            CleanupStatusLabel(summary: transaction.summary)
                            Text(transaction.completedAt.formatted(date: .abbreviated, time: .shortened))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        .frame(minWidth: 145, alignment: .leading)
                        Spacer(minLength: 0)
                        VStack(alignment: .leading, spacing: 5) {
                            Text(verbatim: L10n.movedCount(transaction.outcomes.filter { $0.status == .movedToTrash }.count))
                            if transaction.skippedCount + transaction.failedCount > 0 {
                                Text(verbatim: "\(L10n.text(.skippedCount)) \(transaction.skippedCount) · \(L10n.text(.failedCount)) \(transaction.failedCount)")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        Spacer(minLength: 0)
                        VStack(alignment: .trailing, spacing: 5) {
                            if let bytes = transaction.verifiedFreedBytes {
                                Text(verbatim: L10n.verifiedSpace(ByteCount.string(bytes)))
                            }
                            Text(verbatim: "\(L10n.text(.netChange))  \(transaction.capacityChangeLabel)")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        .monospacedDigit()
                    }
                    .padding(.vertical, 7)
                }
            }
            .nativeTableHoverHighlight { row in
                hoverRows.indices.contains(row) && hoverRows[row]
            }
            .navigationTitle(L10n.cleanupHistory())
        }
    }

    private func expansionBinding(for transactionID: UUID) -> Binding<Bool> {
        Binding(
            get: { expandedTransactionIDs.contains(transactionID) },
            set: { isExpanded in
                if isExpanded {
                    expandedTransactionIDs.insert(transactionID)
                } else {
                    expandedTransactionIDs.remove(transactionID)
                }
            }
        )
    }
}

struct CleanupStatusLabel: View {
    let summary: CleanupSummary

    var body: some View {
        Label(L10n.name(for: summary), systemImage: symbol)
            .fontWeight(.medium)
            .foregroundStyle(summary == .success ? Color.green : summary == .failed ? .red : .orange)
    }

    private var symbol: String {
        switch summary {
        case .success: "checkmark.circle.fill"
        case .partialFailure: "exclamationmark.triangle.fill"
        case .failed: "xmark.circle.fill"
        }
    }
}

extension CleanupTransaction {
    var capacityChangeLabel: String {
        guard let delta = availableCapacityDelta else { return L10n.text(.notMeasured) }
        return (delta > 0 ? "+" : "") + ByteCount.string(delta)
    }
}
