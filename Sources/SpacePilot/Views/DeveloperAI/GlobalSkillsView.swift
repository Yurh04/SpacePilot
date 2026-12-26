import SpacePilotCore
import SwiftUI

/// Read-only global Skills page grouped by explicit owner/location scope. The
/// grouping comes from Core records only; this view never infers ownership from
/// path, display name, or source strings.
struct GlobalSkillsView: View {
    let skills: [SkillRecord]
    let plugins: [PluginRecord]
    let discoveredToolIDs: Set<String>
    let approvedProjectRoots: [ApprovedProjectRoot]
    let approvedProjectRootIssues: [ApprovedProjectRootIssue]
    let projectScanIssues: [ProjectAIAssetScanIssue]
    let isScanningProjects: Bool
    let projectScanError: String?
    let searchText: String
    let onAddProjectRoot: (URL) -> Void
    let onRemoveProjectRoot: (String) -> Void
    let updateResults: [AIUpdateAssetKey: UpdateCheckResult]
    let isCheckingUpdates: Bool
    let updateAssets: [AIUpdateAsset]
    let onCheckSelectedUpdates: (Set<AIUpdateAssetKey>) -> Void
    let onUpdateSelected: (Set<AIUpdateAssetKey>) -> Void
    let onCancelUpdateCheck: () -> Void
    @Binding var selectedGroupID: String?
    @Binding var selection: Set<UUID>
    var agents: [AIAgentEntry] = []

    /// Grouped view of the discovered skills.
    ///
    /// Read many times per render (once per row for the scope label), so it is
    /// memoised against its inputs instead of rebuilt on each access.
    private var projection: GroupedSkillsProjection {
        AIAgentCache.shared.groupedSkills(
            skills: skills,
            plugins: plugins,
            discoveredToolIDs: discoveredToolIDs
        )
    }

    private var selectedRows: [AIUpdateSelectionPlan.SelectedRow] {
        filteredSkills
            .filter { selection.contains($0.id) }
            .map { AIUpdateSelectionPlan.SelectedRow(key: AIUpdateKeyBuilder.key(for: $0), displayName: $0.name) }
    }

    private var selectionPlan: AIUpdateSelectionPlan {
        AIUpdateSelectionPlan(
            selection: selectedRows,
            assets: updateAssets,
            results: updateResults
        )
    }

    private var selectedGroup: AIAssetGroup? {
        guard let selectedGroupID else { return nil }
        return projection.groups.first { $0.id == selectedGroupID }
    }

    private var filteredSkills: [SkillRecord] {
        guard let selectedGroupID else { return [] }
        return projection.skills(in: selectedGroupID, matching: searchText)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            AIWorkspaceHeader(title: L10n.skills(), systemImage: "sparkles", count: skills.count)
            Divider()
            ProjectApprovalBar(
                approvedProjectRoots: approvedProjectRoots,
                approvedProjectRootIssues: approvedProjectRootIssues,
                projectScanIssues: projectScanIssues,
                isScanningProjects: isScanningProjects,
                projectScanError: projectScanError,
                onAddProjectRoot: onAddProjectRoot,
                onRemoveProjectRoot: onRemoveProjectRoot
            )
            Divider()
            if skills.isEmpty {
                ContentUnavailableView(
                    L10n.text(.aiSkillsEmpty),
                    systemImage: "sparkles"
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if projection.groups.isEmpty {
                ContentUnavailableView(
                    L10n.text(.aiGroupEmpty),
                    systemImage: "folder.badge.questionmark"
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                GeometryReader { geometry in
                    if geometry.size.width < 640 {
                        VStack(spacing: 0) {
                            Picker(L10n.text(.aiGroupScope), selection: $selectedGroupID) {
                                ForEach(projection.groups) { group in
                                    Text("\(groupTitle(group)) · \(group.itemCount)").tag(Optional(group.id))
                                }
                            }
                            .pickerStyle(.menu)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 6)
                            Divider()
                            assetContent
                        }
                    } else {
                        HSplitView {
                            groupList
                                .frame(minWidth: 160, idealWidth: 180, maxWidth: 220)
                            assetContent
                        }
                    }
                }
            }
        }
        .onAppear(perform: resolveSelection)
        .onChange(of: projection.groups.map(\.id)) { _, _ in resolveSelection() }
        .onChange(of: selectedGroupID) { _, _ in resolveRowSelection() }
        .onChange(of: searchText) { _, _ in resolveRowSelection() }
    }

    private var assetContent: some View {
        VStack(spacing: 0) {
            AIUpdateActionBar(
                plan: selectionPlan,
                isChecking: isCheckingUpdates,
                onCheckSelected: { onCheckSelectedUpdates(Set(selectionPlan.selected.map(\.key))) },
                onUpdateSelected: { onUpdateSelected(Set(selectionPlan.selected.map(\.key))) },
                onCancel: onCancelUpdateCheck
            )
            Divider()
            tableContent
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var groupList: some View {
        let groups = projection.groups
        return List(groups, selection: $selectedGroupID) { group in
            AIAssetGroupRow(group: group, title: groupTitle(group), agents: agents)
            .tag(group.id)
        }
        .listStyle(.sidebar)
        .nativeTableHoverHighlight { row in
            groups.indices.contains(row)
        }
    }

    private func groupTitle(_ group: AIAssetGroup) -> String {
        switch group.kind {
        case .shared: L10n.text(.aiGroupSharedSkills)
        case .tool, .unknown: group.title
        }
    }

    @ViewBuilder
    private var tableContent: some View {
        GeometryReader { geometry in
            let layout = PluginTableLayoutMode(availableWidth: geometry.size.width)
            Group {
                if selectedGroupID == nil {
                    ContentUnavailableView(L10n.text(.aiGroupSelect), systemImage: "sidebar.left")
                } else if filteredSkills.isEmpty, !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    ContentUnavailableView(L10n.text(.aiStateNoResults), systemImage: "magnifyingglass")
                } else if filteredSkills.isEmpty {
                    ContentUnavailableView(L10n.text(.aiGroupNoItems), systemImage: "tray")
                } else if layout == .compact {
                    compactTable
                } else {
                    regularTable
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var compactTable: some View {
        let visibleSkills = filteredSkills
        return Table(visibleSkills, selection: $selection) {
            TableColumn(L10n.text(.skill)) { skill in
                skillNameCell(skill)
            }
            TableColumn(L10n.space()) {
                Text(ByteCount.string($0.allocatedSize)).monospacedDigit().lineLimit(1)
            }
            .width(min: 64, ideal: 76, max: 92)
            TableColumn(L10n.text(.aiUpdateStatus)) {
                Text(updateStatusText(for: $0))
                    .lineLimit(1)
            }
            .width(min: 90, ideal: 110, max: 130)
        }
        .nativeTableHoverHighlight { row in
            visibleSkills.indices.contains(row)
        }
        .nativeTableDoubleClickReveal(urlAtRow: urlForRow)
    }

    private var regularTable: some View {
        let visibleSkills = filteredSkills
        return Table(visibleSkills, selection: $selection) {
            TableColumn(L10n.text(.skill)) { skill in
                skillNameCell(skill)
            }
            TableColumn(L10n.text(.aiGroupScope)) {
                Text(scopeLabel(for: $0))
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            .width(min: 96, ideal: 120, max: 160)
            TableColumn(L10n.management()) {
                Text(verbatim: L10n.name(for: $0.managementStatus))
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            .width(min: 96, ideal: 110, max: 130)
            TableColumn(L10n.text(.aiUpdateStatus)) {
                Text(updateStatusText(for: $0))
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            .width(min: 90, ideal: 110, max: 130)
            TableColumn(L10n.space()) {
                Text(ByteCount.string($0.allocatedSize))
                    .monospacedDigit()
                    .lineLimit(1)
            }
            .width(min: 76, ideal: 92, max: 104)
        }
        .nativeTableHoverHighlight { row in
            visibleSkills.indices.contains(row)
        }
        .nativeTableDoubleClickReveal(urlAtRow: urlForRow)
    }

    private func skillNameCell(_ skill: SkillRecord) -> some View {
        AIAssetIdentity(name: skill.name, subtitle: skill.url.path, url: skill.url)
        .contextMenu {
            Button(L10n.text(.revealFinder)) { FinderReveal.reveal(skill.url) }
        }
    }

    private func urlForRow(_ row: Int) -> URL? {
        filteredSkills.indices.contains(row) ? filteredSkills[row].url : nil
    }

    private func updateResult(for skill: SkillRecord) -> UpdateCheckResult? {
        AIUpdateStatusPresentation.result(
            for: AIUpdateKeyBuilder.key(for: skill),
            in: updateResults,
            isChecking: isCheckingUpdates
        )
    }

    private func updateStatusText(for skill: SkillRecord) -> String {
        AIUpdateStatusPresentation.statusText(updateResult(for: skill))
    }

    private func scopeLabel(for skill: SkillRecord) -> String {
        L10n.scopeDetailLabel(projection.scopeDetail(for: skill))
    }

    private func resolveSelection() {
        let oldSelection = selectedGroupID
        selectedGroupID = GroupedSkillsProjection.resolvedSelection(
            current: selectedGroupID,
            preferredOwnerFrom: oldSelection,
            groups: projection.groups
        )
        resolveRowSelection()
    }

    private func resolveRowSelection() {
        // Keep only still-visible rows selected; a group/search change must not
        // leave a phantom selection pointing at a filtered-out row.
        let visible = Set(filteredSkills.map(\.id))
        selection = selection.intersection(visible)
    }
}
