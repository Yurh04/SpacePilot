import SpacePilotCore
import SwiftUI

struct ApplicationAssociationGroup: Identifiable {
    var id: ItemCategory { category }
    let category: ItemCategory
    let pairs: [ApplicationAssociationProjection]
    let allocatedSize: Int64

    static func grouped(
        _ pairs: [ApplicationAssociationProjection]
    ) -> [ApplicationAssociationGroup] {
        let pairsByCategory = Dictionary(grouping: pairs) { $0.item.category }
        return ItemCategory.allCases.compactMap { category in
            guard let categoryPairs = pairsByCategory[category] else {
                return nil
            }
            let orderedPairs = categoryPairs.sorted {
                if $0.item.allocatedSize != $1.item.allocatedSize {
                    return $0.item.allocatedSize > $1.item.allocatedSize
                }
                return $0.item.url.path.localizedStandardCompare(
                    $1.item.url.path
                ) == .orderedAscending
            }
            return ApplicationAssociationGroup(
                category: category,
                pairs: orderedPairs,
                allocatedSize: orderedPairs.reduce(Int64(0)) {
                    $0 + $1.item.allocatedSize
                }
            )
        }
    }

    static func tableRowURLs(
        for groups: [ApplicationAssociationGroup],
        collapsedCategories: Set<ItemCategory>,
        expandAll: Bool
    ) -> [URL?] {
        groups.flatMap { group -> [URL?] in
            var rowURLs: [URL?] = [nil]
            if expandAll || !collapsedCategories.contains(group.category) {
                rowURLs.append(contentsOf: group.pairs.map { $0.item.url })
            }
            return rowURLs
        }
    }
}

struct ApplicationsView: View {
    let projection: ApplicationListProjection?
    let hasSnapshot: Bool
    var requestedApplication: UUID? = nil
    let relatedFileSearchText: String
    let analyzingApplicationID: UUID?
    let applicationAnalysisDates: [UUID: Date]
    let timedOutApplicationIDs: Set<UUID>
    let containerIssues: [UUID: ContainerReadIssue]
    let appDataReports: [URL: AppDataBreakdown]
    let pendingContainerReads: Set<UUID>
    let analyze: (ApplicationProjection) -> Void
    let retryAnalysis: (ApplicationProjection) -> Void
    let rebuildContainer: (ApplicationProjection) -> Void
    let uninstall: (ApplicationProjection) -> Void
    let reset: (ApplicationProjection) -> Void
    @State private var selectedApplicationURL: URL?
    @State private var applicationSearchText = ""
    @State private var applicationSortOrder = ApplicationSortOrder.totalSpace

    var body: some View {
        if let projection {
            let applications = projection.results(
                matching: applicationSearchText,
                sortedBy: applicationSortOrder
            )

            let selected = selectedApplication(in: applications)
            let waiting = analyzingApplicationID.map {
                $0 != selected?.id && pendingContainerReads.contains($0)
            } ?? false
            HSplitView {
                ApplicationListPane(
                    applications: applications,
                    selection: Binding(
                        get: { selected?.id },
                        set: { id in
                            // Native lists can clear selection while rebuilding their rows.
                            if let next = applications.first(where: { $0.id == id }) {
                                selectedApplicationURL = next.application.url.standardizedFileURL
                            }
                        }
                    ),
                    searchText: $applicationSearchText,
                    sortOrder: $applicationSortOrder,
                    uninstall: uninstall,
                    reset: reset
                )
                .frame(minWidth: 220, idealWidth: 280, maxWidth: 280)

                if let application = selected {
                    ApplicationDetail(
                        projection: application,
                        isAnalyzing: analyzingApplicationID == application.id,
                        waitingForRefresh: waiting,
                        analysisCompletedAt: applicationAnalysisDates[application.id],
                        timedOut: timedOutApplicationIDs.contains(application.id),
                        containerIssue: containerIssues[application.id],
                        breakdown: appDataReports[application.application.url.standardizedFileURL],
                        refreshingContainers: pendingContainerReads.contains(application.id),
                        retryAnalysis: { retryAnalysis(application) },
                        rebuildContainer: { rebuildContainer(application) },
                        searchText: relatedFileSearchText,
                        uninstall: { uninstall(application) },
                        reset: { reset(application) }
                    )
                    .id(application.application.url.standardizedFileURL)
                    .frame(minWidth: 0, maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ContentUnavailableView(
                        applicationSearchText.isEmpty ? L10n.text(.application) : L10n.text(.aiStateNoResults),
                        systemImage: applicationSearchText.isEmpty ? "square.grid.2x2" : "magnifyingglass"
                    )
                    .frame(minWidth: 0, maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .navigationTitle(L10n.applications())
            .onChange(of: DetailSelection(id: selected?.id, count: selected?.associations.count,
                                          waitingForRefresh: waiting), initial: true) { _, _ in
                if let selected { selectedApplicationURL = selected.application.url.standardizedFileURL }
                if !waiting, let selected { analyze(selected) }
            }
        } else if hasSnapshot {
            ProgressView(L10n.preparingSummary())
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .navigationTitle(L10n.applications())
        } else {
            empty(L10n.applications(), image: "square.grid.2x2")
        }
    }

    private struct DetailSelection: Equatable {
        let id: UUID?
        let count: Int?
        let waitingForRefresh: Bool
    }

    private func selectedApplication(
        in applications: [ApplicationProjection]
    ) -> ApplicationProjection? {
        if let selectedApplicationURL,
           let match = applications.first(where: { $0.application.url.standardizedFileURL == selectedApplicationURL }) {
            return match
        }
        if let requestedApplication, let match = applications.first(where: { $0.id == requestedApplication }) {
            return match
        }
        return applications.first
    }
}

private struct ApplicationListPane: View {
    let applications: [ApplicationProjection]
    @Binding var selection: UUID?
    @Binding var searchText: String
    @Binding var sortOrder: ApplicationSortOrder
    let uninstall: (ApplicationProjection) -> Void
    let reset: (ApplicationProjection) -> Void

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.secondary)
                    TextField(L10n.text(.applicationSearch), text: $searchText)
                        .textFieldStyle(.plain)
                    if !searchText.isEmpty {
                        Button {
                            searchText = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                        .interactiveHover(cornerRadius: 6)
                        .accessibilityLabel(L10n.text(.cleanupClearSelection))
                    }
                }
                .padding(.horizontal, 10)
                .frame(height: 32)
                .background(
                    .background.secondary,
                    in: RoundedRectangle(cornerRadius: 8)
                )

                HStack {
                    Text(applications.count.formatted())
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                    Spacer()
                    Picker(L10n.text(.applicationSort), selection: $sortOrder) {
                        ForEach(ApplicationSortOrder.allCases, id: \.self) { order in
                            Text(order.localizedName).tag(order)
                        }
                    }
                    .pickerStyle(.menu)
                    .fixedSize()
                    .accessibilityLabel(L10n.text(.applicationSort))
                }
                .font(.caption)
            }
            .padding(12)

            Divider()

            List(applications, selection: $selection) { projection in
                let application = projection.application
                ApplicationListRow(projection: projection)
                    .contentShape(Rectangle())
                    .simultaneousGesture(
                        TapGesture().onEnded {
                            selection = projection.id
                        }
                    )
                    .tag(projection.id)
                    .contextMenu {
                        Button(L10n.text(.revealFinder)) { FinderReveal.reveal(application.url) }
                        Divider()
                        Button(L10n.text(.applicationReviewReset)) { reset(projection) }
                        Button(L10n.text(.applicationReviewUninstall)) {
                            uninstall(projection)
                        }
                    }
                    .accessibilityLabel(
                        "\(application.name), \(ByteCount.string(projection.totalSize))"
                    )
            }
            .nativeTableDoubleClickReveal { row in
                applications.indices.contains(row)
                    ? applications[row].application.url
                    : nil
            }
            .nativeTableHoverHighlight { row in
                applications.indices.contains(row)
            }
            .listStyle(.sidebar)
            .scrollContentBackground(.hidden)
            .background(.background)
            .overlay {
                if applications.isEmpty {
                    if searchText.isEmpty {
                        ContentUnavailableView(
                            L10n.applications(),
                            systemImage: "square.grid.2x2"
                        )
                    } else {
                        ContentUnavailableView.search(text: searchText)
                    }
                }
            }
        }
    }
}

private struct ApplicationListRow: View {
    let projection: ApplicationProjection

    private var application: ApplicationRecord { projection.application }

    var body: some View {
        HStack(spacing: 10) {
            FileSystemItemIcon(url: application.url, size: 32)

            VStack(alignment: .leading, spacing: 2) {
                Text(application.name)
                    .fontWeight(.medium)
                    .lineLimit(1)
                    .help(application.name)
                Text(application.bundleIdentifier ?? application.url.path)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .help(application.bundleIdentifier ?? application.url.path)
            }

            Spacer(minLength: 8)

            VStack(alignment: .trailing, spacing: 2) {
                Text(ByteCount.string(projection.totalSize))
                    .fontWeight(.medium)
                    .monospacedDigit()
                Text(projection.associations.count.formatted())
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            .fixedSize(horizontal: true, vertical: false)
            .layoutPriority(1)
        }
        .padding(.vertical, 4)
    }
}

private struct ApplicationDetail: View {
    let projection: ApplicationProjection
    let isAnalyzing: Bool
    let waitingForRefresh: Bool
    let analysisCompletedAt: Date?
    let timedOut: Bool
    let containerIssue: ContainerReadIssue?
    let breakdown: AppDataBreakdown?
    let refreshingContainers: Bool
    let retryAnalysis: () -> Void
    let rebuildContainer: () -> Void
    let searchText: String
    let uninstall: () -> Void
    let reset: () -> Void
    @State private var collapsedCategories: Set<ItemCategory> = []
    @State private var selectedAssociationID: UUID?
    @State private var includeOther = false

    private var application: ApplicationRecord { projection.application }
    private var visibleAssociations: [ApplicationAssociationProjection] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else {
            return includeOther ? projection.associations : projection.associations.filter {
                $0.association.confidence == .high
            }
        }
        return projection.associations.filter { pair in
            pair.item.url.path.localizedCaseInsensitiveContains(query)
                || pair.item.explanation.localizedCaseInsensitiveContains(query)
        }
    }

    var body: some View {
        let associationGroups = ApplicationAssociationGroup.grouped(
            visibleAssociations
        )
        let rowURLs = ApplicationAssociationGroup.tableRowURLs(
            for: associationGroups,
            collapsedCategories: collapsedCategories,
            expandAll: !searchText.isEmpty
        )

        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .center, spacing: 14) {
                    FileSystemItemIcon(url: application.url, size: 52)

                    VStack(alignment: .leading, spacing: 4) {
                        Text(application.name)
                            .font(.title2)
                            .fontWeight(.semibold)
                            .lineLimit(1)
                        Text(application.bundleIdentifier ?? application.url.path)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Text(verbatim: application.versionOrDash)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    if let profile = AppDataProfile(bundleID: application.bundleIdentifier) {
                        AppDataBreakdownButton(
                            profile: profile, name: application.name, report: breakdown, reading: isAnalyzing, pending: refreshingContainers,
                            timedOut: timedOut, issue: containerIssue, refresh: retryAnalysis,
                            rebuild: rebuildContainer
                        )
                    }
                }
                .padding(.trailing, 46)
                .onDoubleClickRevealInFinder(application.url)
                .interactiveHover(cornerRadius: 8)

            }
            .overlay(alignment: .trailing) {
                Menu {
                    Button(L10n.text(.applicationReset), action: reset)
                    Button(L10n.text(.applicationUninstall), action: uninstall)
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .accessibilityLabel(L10n.text(.application))
            }
            .padding(16)

            Divider()

            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) { metricViews(minimumWidth: 112) }
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 6) {
                    metricViews()
                }
            }
            .padding(14)

            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text(L10n.text(.applicationRelated)).font(.headline)
                    if !searchText.isEmpty {
                        Text(visibleAssociations.count.formatted()).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                    analysisStatus
                }
                if searchText.isEmpty {
                    HStack {
                        if !includeOther {
                            Text(verbatim: L10n.text(.applicationOnlyHighConfidence))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 0)
                        if projection.associations.contains(where: { $0.association.confidence != .high }) {
                            Toggle(L10n.text(.cleanupOther), isOn: $includeOther)
                                .toggleStyle(.checkbox).controlSize(.small).fixedSize()
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 10)

            Divider()

            List(selection: $selectedAssociationID) {
                ForEach(associationGroups) { group in
                    DisclosureGroup(
                        isExpanded: expansionBinding(for: group.category)
                    ) {
                        ForEach(group.pairs) { pair in
                            ApplicationAssociationRow(pair: pair, emphasized: selectedAssociationID == pair.id)
                                .tag(pair.id)
                                .contextMenu {
                                    Button(L10n.text(.revealFinder)) {
                                        FinderReveal.reveal(pair.item.url)
                                    }
                                }
                        }
                    } label: {
                        ApplicationAssociationGroupHeader(group: group)
                    }
                }
            }
            .nativeTableDoubleClickReveal { row in
                return rowURLs.indices.contains(row)
                    ? rowURLs[row]
                    : nil
            }
            .nativeTableHoverHighlight { row in
                rowURLs.indices.contains(row) && rowURLs[row] != nil
            }
            .listStyle(.inset)
            .overlay {
                if !isAnalyzing && !searchText.isEmpty && visibleAssociations.isEmpty {
                    ContentUnavailableView.search(text: searchText)
                } else if !isAnalyzing && visibleAssociations.isEmpty {
                    ContentUnavailableView(
                        L10n.text(.aiStateNoResults),
                        systemImage: "externaldrive.badge.magnifyingglass"
                    )
                }
            }
        }
    }

    @ViewBuilder
    private var analysisStatus: some View {
        if isAnalyzing {
            HStack(spacing: 6) {
                ProgressView()
                    .controlSize(.small)
                Text(verbatim: L10n.text(refreshingContainers ? .appReadingData : .applicationAnalysisInProgress))
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .accessibilityElement(children: .combine)
        } else if refreshingContainers {
            Label(L10n.text(.appAccessPending), systemImage: "clock")
                .font(.caption)
                .foregroundStyle(.secondary)
                .help(L10n.text(.appContainerHelp))
        } else if let containerIssue {
            HStack(spacing: 6) {
                Label(L10n.text(containerIssue == .missingContainer ? .wxMissing : containerIssue == .needsRefresh ? .appContainerPending : .appContainerUnavailable),
                      systemImage: "lock")
                    .foregroundStyle(.secondary)
                Button(L10n.text(.appUpdateSize), action: retryAnalysis).buttonStyle(.link)
                    .help(L10n.text(.appContainerHelp))
            }
            .font(.caption)
        } else if timedOut {
            HStack(spacing: 6) {
                Label(L10n.text(.appAnalysisTimeout), systemImage: "clock.badge.exclamationmark")
                    .foregroundStyle(.secondary)
                Button(L10n.text(.appAnalysisRetry), action: retryAnalysis).buttonStyle(.link)
            }
            .font(.caption)
        } else if let analysisCompletedAt {
            Label {
                HStack(spacing: 4) {
                    Text(verbatim: L10n.text(.applicationAnalysisCompleted))
                    Text(analysisCompletedAt, style: .relative)
                }
            } icon: {
                Image(systemName: "checkmark.circle")
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .accessibilityElement(children: .combine)
            updateSizeButton
        } else if waitingForRefresh {
            Label(L10n.text(.appAnalysisQueued), systemImage: "clock")
                .font(.caption)
                .foregroundStyle(.secondary)
        } else {
            // A superseded read may have neither a result nor an error.
            updateSizeButton
        }
    }

    private var updateSizeButton: some View {
        Button(action: retryAnalysis) {
            Label(L10n.text(.appUpdateSize), systemImage: "arrow.clockwise")
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.borderless)
        .help(L10n.text(.appContainerHelp))
    }

    private func expansionBinding(
        for category: ItemCategory
    ) -> Binding<Bool> {
        guard searchText.isEmpty else { return .constant(true) }
        return Binding(
            get: { !collapsedCategories.contains(category) },
            set: { isExpanded in
                if isExpanded {
                    collapsedCategories.remove(category)
                } else {
                    collapsedCategories.insert(category)
                }
            }
        )
    }

    @ViewBuilder
    private func metricViews(minimumWidth: CGFloat? = nil) -> some View {
        ApplicationMetric(
            title: L10n.text(.applicationDiskUsage),
            value: ByteCount.string(projection.totalAllocatedSize),
            systemImage: "internaldrive"
        )
        .frame(minWidth: minimumWidth)
        .help("\(L10n.text(.applicationTotalSpace)) · \(ByteCount.string(projection.totalSize))")
        ApplicationMetric(
            title: L10n.text(.applicationBundleSize),
            value: application.logicalSize.map { ByteCount.string($0) } ?? "—",
            systemImage: "app"
        )
        .frame(minWidth: minimumWidth)
        ApplicationMetric(
            title: L10n.text(.overviewSafeRecommendations),
            value: ByteCount.string(projection.associations.filter {
                $0.item.risk == .safe && $0.association.risk == .safe
                    && $0.association.ownership == .owned && $0.association.confidence == .high
            }.reduce(0) { $0 + $1.item.allocatedSize }),
            systemImage: "sparkles"
        )
        .frame(minWidth: minimumWidth)
        ApplicationMetric(
            title: L10n.text(.dataProtection),
            value: ByteCount.string(projection.associations.filter {
                max($0.item.risk, $0.association.risk) == .sensitive
            }.reduce(0) { $0 + $1.item.allocatedSize }),
            systemImage: "lock.shield"
        )
        .frame(minWidth: minimumWidth)
    }

}

private struct ApplicationAssociationGroupHeader: View {
    let group: ApplicationAssociationGroup

    var body: some View {
        HStack(spacing: 8) {
            Label(
                L10n.name(for: group.category),
                systemImage: group.category.systemImage
            )
            Spacer(minLength: 12)
            Text(
                "\(group.pairs.count.formatted()) · "
                    + ByteCount.string(group.allocatedSize)
            )
            .font(.caption)
            .foregroundStyle(.secondary)
            .monospacedDigit()
        }
        .textCase(nil)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

private struct ApplicationMetric: View {
    let title: String
    let value: String
    let systemImage: String

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: systemImage)
                .font(.body)
                .foregroundStyle(.blue)
                .frame(width: 18)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(value)
                    .font(.headline)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, minHeight: 58, alignment: .leading)
        .background(
            .background.secondary,
            in: RoundedRectangle(cornerRadius: 10)
        )
    }
}

private struct ApplicationAssociationRow: View {
    let pair: ApplicationAssociationProjection
    let emphasized: Bool

    private var ownership: AssociationOwnership { pair.association.ownership }
    private var risk: RiskLevel { max(pair.item.risk, pair.association.risk) }

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            FileSystemItemIcon(url: pair.item.url, size: 24)

            VStack(alignment: .leading, spacing: 3) {
                Text(pair.item.url.lastPathComponent)
                    .fontWeight(.medium)
                    .lineLimit(1)
                Text(pair.item.url.deletingLastPathComponent().path(percentEncoded: false))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .help(pair.item.url.path)
                HStack(spacing: 4) {
                    if ownership == .shared {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .accessibilityHidden(true)
                    }
                    Text(verbatim: L10n.name(for: ownership))
                    Text(verbatim: "·")
                    Text(verbatim: L10n.association(
                        pair.association.evidence,
                        confidence: pair.association.confidence
                    ))
                }
                .font(.caption)
                .lineLimit(1)
                .help(L10n.name(for: ownership) + " · " + L10n.association(
                    pair.association.evidence, confidence: pair.association.confidence))
                .foregroundStyle(emphasized ? AnyShapeStyle(.primary) : AnyShapeStyle(ownership == .shared ? Color.orange : .secondary))
            }

            Spacer(minLength: 12)

            VStack(alignment: .trailing, spacing: 5) {
                Text(ByteCount.string(pair.item.allocatedSize))
                    .fontWeight(.medium)
                    .monospacedDigit()
                Text(verbatim: L10n.name(for: risk))
                    .font(.caption)
                    .foregroundStyle(emphasized ? AnyShapeStyle(.primary) : AnyShapeStyle(risk.tint))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(emphasized ? Color.white.opacity(0.19) : risk.tint.opacity(0.12), in: Capsule())
            }
        }
        .padding(.vertical, 3)
    }
}

private extension ApplicationRecord {
    var versionOrDash: String { version ?? "—" }
}

private extension ApplicationSortOrder {
    var localizedName: String {
        switch self {
        case .totalSpace:
            L10n.text(.applicationTotalSpace)
        case .name:
            L10n.text(.name)
        case .relatedFiles:
            L10n.text(.applicationRelated)
        case .lastUsed:
            L10n.text(.applicationLastUsed)
        }
    }
}

private extension RiskLevel {
    var tint: Color {
        switch self {
        case .safe:
            .green
        case .rebuildable:
            .blue
        case .sensitive:
            .orange
        case .managed:
            .secondary
        }
    }
}

private extension ItemCategory {
    var systemImage: String {
        switch self {
        case .application: "app"
        case .installer: "shippingbox.and.arrow.backward"
        case .personal: "person.crop.circle"
        case .developer: "hammer"
        case .aiData: "sparkles.rectangle.stack"
        case .cache: "internaldrive"
        case .log: "doc.text.magnifyingglass"
        case .conversation: "bubble.left.and.bubble.right"
        case .model: "cpu"
        case .plugin: "puzzlepiece.extension"
        case .skill: "wand.and.stars"
        case .system: "gearshape.2"
        case .unclassified: "questionmark.folder"
        }
    }
}
