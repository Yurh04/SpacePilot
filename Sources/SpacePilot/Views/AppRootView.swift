import AppKit
import SpacePilotCore
import SwiftUI

struct AppRootView: View {
    @Bindable var model: AppModel

    @State private var requestedApplication: UUID?
    @State private var growthRange: StorageChangeTimeRange?

    private var searchPrompt: String {
        switch model.selection {
        case .applications: L10n.text(.appFilesSearch)
        case .storage where model.storageItemMode != .recent: L10n.text(.topSearch)
        default: L10n.text(.searchCurrent)
        }
    }

    var body: some View {
        NavigationSplitView {
            SidebarView(model: model)
        } detail: {
            VStack(spacing: 0) {
                if model.selection == .overview || model.selection == .history {
                    detail.frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    detail.frame(maxWidth: .infinity, maxHeight: .infinity)
                        .searchable(text: $model.searchText, placement: .toolbar, prompt: searchPrompt)
                }
                if model.showsScanStatus || model.errorMessage != nil {
                    ScanStatusView(model: model)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .tint(.blue)
        .sheet(item: $growthRange) { range in
            SpaceGrowthView(model: model, range: range)
        }
        .onChange(of: model.selection) { _, destination in
            model.searchText = ""
            if destination != .applications { requestedApplication = nil }
        }
        .toolbar {
            ToolbarItemGroup {
                if model.showsScanStatus {
                    Button(L10n.cancel(), systemImage: "xmark") { model.cancelScan() }
                        .keyboardShortcut(.cancelAction)
                } else if model.canRefreshCurrentView {
                    Button(L10n.scan(), systemImage: "arrow.clockwise") {
                        model.refreshCurrentView()
                    }
                        .keyboardShortcut("r", modifiers: .command)
                }
            }
        }
        .alert(L10n.text(.cacheTitle), isPresented: Binding(
            get: { model.blockedCacheReview != nil },
            set: { if !$0 { model.blockedCacheReview = nil } }
        ), presenting: model.blockedCacheReview) { review in
            if !review.available.isEmpty {
                Button("\(L10n.text(.reviewAvailable)) (\(review.available.count))") {
                    model.prepareApplicationCacheCleanup(items: review.available)
                }
            }
            Button(L10n.cancel(), role: .cancel) {}
        } message: { review in
            Text(verbatim: review.message)
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            model.applicationDidBecomeActive()
        }
        .sheet(isPresented: $model.showingCleanupConfirmation) {
            CleanupConfirmationView(
                items: model.cleanupCandidates,
                isExecuting: model.isCleaning,
                onConfirm: model.executePreparedCleanup,
                onCancel: { model.showingCleanupConfirmation = false }
            )
        }
    }

    @ViewBuilder
    private var detail: some View {
        switch model.selection ?? .overview {
        case .overview:
            OverviewView(
                snapshot: model.projection,
                scannedAt: model.latestSnapshot?.completedAt,
                latestCleanup: model.cleanupHistory.first,
                changeHistory: model.storageChangeHistory,
                scanSnapshot: model.latestSnapshot,
                projects: model.approvedProjectRoots,
                startScan: { model.startScan(scope: .full) },
                openCleanupCenter: {
                    model.cleanupCenterSection = .recommended
                    model.selection = .applicationCaches
                },
                openStorage: {
                    model.storageItemMode = .largest
                    model.storageCategorySelection = .all
                    model.selection = .storage
                },
                openGrowth: { growthRange = .week },
                openRecentChanges: {
                    model.storageItemMode = .recent
                    model.storageCategorySelection = .all
                    model.selection = .storage
                },
                openInstallers: {
                    model.storageItemMode = .largest
                    model.storageCategorySelection = .category(.installer)
                    model.selection = .storage
                },
                openApplications: { model.selection = .applications },
                openApplication: { id in
                    requestedApplication = id
                    model.selection = .applications
                },
                openHistory: { model.selection = .history },
                openDiskAccessSettings: {
                    model.openFullDiskAccessSettings()
                }
            )
        case .applicationCaches:
            CleanupCenterView(
                section: $model.cleanupCenterSection,
                safeCleanup: model.projection?.safeCleanup,
                applicationCaches: model.projection?.applicationCaches,
                developerStorage: model.projection?.developerStorage,
                hasSnapshot: model.latestSnapshot != nil,
                searchText: model.searchText,
                scanApplicationCaches: {
                    model.startScan(scope: .applicationCaches)
                },
                scanDeveloperTools: {
                    model.startScan(scope: .developerTools)
                },
                reviewSafeCleanup: model.prepareApplicationCacheCleanup,
                reviewApplicationCaches: model.prepareApplicationCacheCleanup,
                reviewDeveloperStorage: model.prepareCleanup
            )
        case .storage:
            StorageView(
                projection: model.projection?.storage,
                changeHistory: model.storageChangeHistory,
                hasSnapshot: model.latestSnapshot != nil,
                searchText: model.searchText,
                mode: $model.storageItemMode,
                categorySelection: $model.storageCategorySelection,
                reviewCleanup: model.prepareApplicationCacheCleanup,
                openApplications: { model.selection = .applications },
                openGrowth: { growthRange = $0 },
                cleanFiles: model.cleanAnalyzedFiles
            )
        case .applications:
            ApplicationsView(
                projection: model.projection?.applications,
                hasSnapshot: model.latestSnapshot != nil,
                requestedApplication: requestedApplication,
                relatedFileSearchText: model.searchText,
                analyzingApplicationID: model.analyzingApplicationID,
                applicationAnalysisDates: model.applicationAnalysisDates,
                timedOutApplicationIDs: model.timedOutApplicationIDs,
                containerIssues: model.containerIssues,
                appDataReports: model.appDataReports,
                pendingContainerReads: model.pendingContainerReads,
                analyze: model.analyzeApplication,
                retryAnalysis: model.retryAnalysis,
                rebuildContainer: model.rebuildContainer,
                uninstall: model.prepareUninstall,
                reset: model.prepareReset
            )
        case .developerAI:
            DeveloperAIView(
                model: model,
                projection: model.projection?.developerAI,
                hasSnapshot: model.latestSnapshot != nil
            )
        case .history:
            CleanupHistoryView(transactions: model.cleanupHistory)
        }
    }
}
