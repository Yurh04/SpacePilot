import Foundation
import SpacePilotCore

enum L10n {
    struct Copy: Sendable {
        static let appReadingData = Self(key: "ui.appReadingData", english: "Reading data… macOS may ask for access")
        static let appContainerPending = Self(key: "ui.appContainerPending", english: "Container size needs updating")
        static let appContainerUnavailable = Self(key: "ui.appContainerUnavailable", english: "Container unavailable")
        static let appUpdateSize = Self(key: "ui.appUpdateSize", english: "Update size")
        static let appContainerHelp = Self(key: "ui.appContainerHelp", english: "Read app containers again. macOS may ask for permission. Previous results are kept if access fails.")
        static let wxBreakdown = Self(key: "ui.wxBreakdown", english: "Data breakdown")
        static let dataLogs = Self(key: "ui.dataLogs", english: "Logs")
        static let dataExtensions = Self(key: "ui.dataExtensions", english: "Extensions")
        static let dataSites = Self(key: "ui.dataSites", english: "Site data")
        static let dataProfile = Self(key: "ui.dataProfile", english: "Profile data")
        static let dataLargest = Self(key: "ui.dataLargest", english: "Largest")
        static let dataChanged = Self(key: "ui.dataChanged", english: "Changes")
        static let dataDirect = Self(key: "ui.dataDirect", english: "Top 30 by direct file usage, excluding subfolders.")
        static let dataDelta = Self(key: "ui.dataDelta", english: "Compared with the previous measurement, by absolute change.")
        static let dataNoChange = Self(key: "ui.dataNoChange", english: "No changes since the previous measurement.")
        static let dataBaseline = Self(key: "ui.dataBaseline", english: "Measure again to compare changes.")
        static let dataReview = Self(key: "ui.dataReview", english: "Review in the app first. Clearing caches may require downloads or remove offline data.")
        static let dataProtect = Self(key: "ui.dataProtect", english: "Keep these files. They may contain accounts, messages or local work.")
        static let dataScope = Self(key: "ui.dataScope", english: "Main data directory only · Disk usage")
        static let dataStart = Self(key: "ui.dataStart", english: "Analyze directory")
        static let dataMissing = Self(key: "ui.dataMissing", english: "Verified data directory unavailable")
        static let dataNote = Self(key: "ui.dataNote", english: "Read-only estimates by folder. Select a category to inspect folders.")
        static let dataRoot = Self(key: "ui.dataRoot", english: "Main directory")
        static let theme = Self(key: "ui.theme", english: "Color scheme")
        static let themeSystem = Self(key: "ui.themeSystem", english: "System")
        static let themeLight = Self(key: "ui.themeLight", english: "Light")
        static let themeDark = Self(key: "ui.themeDark", english: "Dark")
        static let fileAnalysis = Self(key: "ui.fileAnalysis", english: "File analysis")
        static let fileTools = Self(key: "ui.fileTools", english: "Large & duplicate files")
        static let fileBig = Self(key: "ui.fileBig", english: "Large files")
        static let fileTwins = Self(key: "ui.fileTwins", english: "Duplicates")
        static let fileStart = Self(key: "ui.fileStart", english: "Analyze")
        static let fileRepeat = Self(key: "ui.fileRepeat", english: "Analyze again")
        static let filePick = Self(key: "ui.filePick", english: "Choose folder…")
        static let fileLimit = Self(key: "ui.fileLimit", english: "At least")
        static let fileLargeHint = Self(key: "ui.fileLargeHint", english: "Rank regular files by size. Only metadata is read. Hidden files, packages, links and cloud items are excluded.")
        static let fileDuplicateHint = Self(key: "ui.fileDuplicateHint", english: "Checks same-size media, PDFs, archives and disk images locally with SHA-256. Skips hard links, logs and chat folders.")
        static let fileKeep = Self(key: "ui.fileKeep", english: "Keep")
        static let fileRestricted = Self(key: "ui.fileRestricted", english: "Only standalone local files in Downloads, Desktop, Documents, Pictures, Movies or Music can move to Trash.")
        static let fileLast = Self(key: "ui.fileLast", english: "Keep at least one copy in each group.")
        static let fileCheck = Self(key: "ui.fileCheck", english: "Rechecking selected files…")
        static let fileRefused = Self(key: "ui.fileRefused", english: "Cannot verify the files or retained copy. Analyze again before moving anything.")
        static let filePartialMove = Self(key: "ui.filePartialMove", english: "Some files were skipped or failed. See History for details.")
        static let fileHistoryError = Self(key: "ui.fileHistoryError", english: "Could not update history or storage. Check the Trash and analyze again.")
        static let filePersonal = Self(key: "ui.filePersonal", english: "I reviewed the paths and understand these may be personal files.")
        static let fileMovedNote = Self(key: "ui.fileMovedNote", english: "Check the Trash to restore files. Space may not be freed immediately.")
        static let fileEstimate = Self(key: "ui.fileEstimate", english: "Extra copies use logical size. Keep at least one file per group.")
        static let fileChoice = Self(key: "ui.fileChoice", english: "Choose a local folder and a minimum file size.")
        static let fileNoHits = Self(key: "ui.fileNoHits", english: "No matches in the analyzed range")
        static let fileNoFilter = Self(key: "ui.fileNoFilter", english: "No matching names or paths")
        static let fileCounting = Self(key: "ui.fileCounting", english: "Checking entries")
        static let fileChecking = Self(key: "ui.fileChecking", english: "Verifying files")
        static let fileStopped = Self(key: "ui.fileStopped", english: "Analysis cancelled")
        static let fileBadRoot = Self(key: "ui.fileBadRoot", english: "Choose a local folder outside system, hidden and private data directories. The entire home folder is not supported.")
        static let fileUnreadable = Self(key: "ui.fileUnreadable", english: "Cannot read this folder. Check access or choose a different folder.")
        static let filePartial = Self(key: "ui.filePartial", english: "Limited coverage · Unreadable or changed")
        static let fileCapped = Self(key: "ui.fileCapped", english: "Candidate limit reached. Choose a smaller folder.")
        static let fileIgnored = Self(key: "ui.fileIgnored", english: "Excluded")
        static let fileCount = Self(key: "ui.fileCount", english: "Files")
        static let fileGroupCount = Self(key: "ui.fileGroupCount", english: "Groups")
        static let fileExtra = Self(key: "ui.fileExtra", english: "Extra copies")
        static let fileLogical = Self(key: "ui.fileLogical", english: "File size")
        static let filePhysical = Self(key: "ui.filePhysical", english: "On disk")
        static let fileFilter = Self(key: "ui.fileFilter", english: "Filter by name or path")
        static let fileCopies = Self(key: "ui.fileCopies", english: "Copies")
        static let fileMore = Self(key: "ui.fileMore", english: "Show more")
        static let fileFinish = Self(key: "ui.fileFinish", english: "Done")
        static let fileOpen = Self(key: "ui.fileOpen", english: "Show in Finder")
        static let fileCollapse = Self(key: "ui.fileCollapse", english: "Collapse")
        static let fileExpand = Self(key: "ui.fileExpand", english: "Show copies")
        static let wxTitle = Self(key: "ui.wxTitle", english: "WeChat data")
        static let wxScope = Self(key: "ui.wxScope", english: "Main container only · Disk usage")
        static let wxNote = Self(key: "ui.wxNote", english: "Read-only estimates by directory. Attachments may include images or other media. No message contents are read.")
        static let wxStart = Self(key: "ui.wxStart", english: "Analyze container")
        static let wxRead = Self(key: "ui.wxRead", english: "Directories read")
        static let wxReused = Self(key: "ui.wxReused", english: "Directories reused")
        static let wxAt = Self(key: "ui.wxAt", english: "Measured")
        static let wxAttachments = Self(key: "ui.wxAttachments", english: "Message attachments")
        static let wxVideo = Self(key: "ui.wxVideo", english: "Video")
        static let wxFiles = Self(key: "ui.wxFiles", english: "Sent and received files")
        static let wxImages = Self(key: "ui.wxImages", english: "Images")
        static let wxAudio = Self(key: "ui.wxAudio", english: "Audio")
        static let wxDatabase = Self(key: "ui.wxDatabase", english: "Databases")
        static let wxCache = Self(key: "ui.wxCache", english: "Cache")
        static let wxTemporary = Self(key: "ui.wxTemporary", english: "Temporary data")
        static let wxOther = Self(key: "ui.wxOther", english: "Other data")
        static let wxEmpty = Self(key: "ui.wxEmpty", english: "No data in this container")
        static let wxMissing = Self(key: "ui.wxMissing", english: "No verified main container found")
        static let wxRebuild = Self(key: "ui.wxRebuild", english: "Recalculate all")
        static let appAnalysisQueued = Self(key: "ui.appAnalysisQueued", english: "Analysis queued")
        static let appAccessPending = Self(key: "ui.appAccessPending", english: "Waiting for system access")
        static let appAnalysisRetry = Self(key: "ui.appAnalysisRetry", english: "Retry")
        static let appAnalysisTimeout = Self(key: "ui.appAnalysisTimeout", english: "Analysis timed out")
        static let growthUnavailable = Self(key: "ui.growthUnavailable", english: "Fewer than two comparable samples")
        static let growthRecording = Self(key: "ui.growthRecording", english: "Only metadata is recorded. Files of 100 MiB or more appear individually. Smaller changes are grouped from 4 MiB per folder and type in each batch.")
        static let growthMore = Self(key: "ui.growthMore", english: "Show more")
        static let growthMissing = Self(key: "ui.growthMissing", english: "This location is no longer accessible.")
        static let growthHidden = Self(key: "ui.growthHidden", english: "All sources are hidden")
        static let growthIgnoreNote = Self(key: "ui.growthIgnoreNote", english: "Hides sources in Overview and Growth sources. Totals, history and cleanup suggestions are unchanged.")
        static let growthRestore = Self(key: "ui.growthRestore", english: "Restore")
        static let growthIgnored = Self(key: "ui.growthIgnored", english: "Ignored sources")
        static let growthIgnore = Self(key: "ui.growthIgnore", english: "Ignore")
        static let growthAggregate = Self(key: "ui.growthAggregate", english: "Folder total")
        static let growthEstimate = Self(key: "ui.growthEstimate", english: "Estimated")
        static let growthFolder = Self(key: "ui.growthFolder", english: "Folder")
        static let growthProject = Self(key: "ui.growthProject", english: "Approved project")
        static let growthMatched = Self(key: "ui.growthMatched", english: "App ID")
        static let growthEmpty = Self(key: "ui.growthEmpty", english: "No recorded growth in this period")
        static let growthPartial = Self(key: "ui.growthPartial", english: "Partial history. Samples are taken about every 15 minutes while running.")
        static let growthGap = Self(key: "ui.growthGap", english: "Event history has gaps. A full scan can reset the baseline but cannot reconstruct the past.")
        static let growthScope = Self(key: "ui.growthScope", english: "All categories in the home folder. New files without a baseline are estimates. Deletions are excluded.")
        static let growthSamples = Self(key: "ui.growthSamples", english: "Disk samples")
        static let growthTotal = Self(key: "ui.growthTotal", english: "Recorded additions and growth")
        static let growthSources = Self(key: "ui.growthSources", english: "Growth sources")
        static let goalLimit = Self(key: "ui.goalLimit", english: "Whole GB, up to")
        static let goalHint = Self(key: "ui.goalHint", english: "Based on the last scan. Disk alerts still use 20%. Moving items to Trash may not immediately free space. Check History for measured changes.")
        static let goalCovered = Self(key: "ui.goalCovered", english: "Estimates cover the gap")
        static let goalAfter = Self(key: "ui.goalAfter", english: "If all estimates are recovered, still needed")
        static let goalShort = Self(key: "ui.goalShort", english: "Still needed")
        static let goalReached = Self(key: "ui.goalReached", english: "Goal reached")
        static let goalSave = Self(key: "ui.goalSave", english: "Save")
        static let goalCustom = Self(key: "ui.goalCustom", english: "Custom target (GB)")
        static let goalDefault = Self(key: "ui.goalDefault", english: "Keep 20% free")
        static let changeGoal = Self(key: "ui.changeGoal", english: "Edit goal")
        static let spaceGoal = Self(key: "ui.spaceGoal", english: "Free space goal")
        static let standaloneHint = Self(key: "ui.standaloneHint", english: "Commands included with an AI agent are listed under that agent.")
        static let canReview = Self(key: "ui.canReview", english: "Ready for review")
        static let requiresQuit = Self(key: "ui.requiresQuit", english: "Requires quitting apps")
        static let capacityOverlap = Self(key: "ui.capacityOverlap", english: "Analyzed sizes exceed used space and may overlap. The bar is scaled to fit. Labels show original sizes.")
        static let cleanupOther = Self(key: "ui.cleanupOther", english: "Other related files")
        static let cleanupFootprint = Self(key: "ui.cleanupFootprint", english: "Estimated size before moving to Trash")
        static let usageBreakdown = Self(key: "ui.usageBreakdown", english: "Storage breakdown")
        static let dataProtection = Self(key: "ui.dataProtection", english: "Sensitive data")
        static let scanScope = Self(key: "ui.scanScope", english: "Scan coverage")
        static let healthyThreshold = Self(key: "ui.healthyThreshold", english: "Alert below 20% free")
        static let growth = Self(key: "ui.growth", english: "Largest increases")
        static let agentStorage = Self(key: "ui.agentStorage", english: "Agent storage")
        static let coverageDetails = Self(key: "ui.coverageDetails", english: "View inaccessible folders")
        static let reviewCount = Self(key: "ui.reviewCount", english: "Review suggestions")
        static let standaloneCLI = Self(key: "ui.standaloneCLI", english: "Standalone CLI tools")
        static let notChecked = Self(key: "ui.notChecked", english: "Not checked yet")
        static let cacheHint = Self(key: "ui.cacheHint", english: "Rebuilds when the app needs it")
        static let allFiles = Self(key: "ui.allFiles", english: "Browsable files")
        static let topSearch = Self(key: "ui.topSearch", english: "Search the top 100 items")
        static let appFilesSearch = Self(key: "ui.appFilesSearch", english: "Search related files")
        static let topFiles = Self(key: "ui.topFiles", english: "Largest items")
        static let topApps = Self(key: "ui.topApps", english: "Largest apps")
        static let lastScan = Self(key: "ui.lastScan", english: "Last scan")
        static let failedCount = Self(key: "ui.failedCount", english: "Failed")
        static let skippedCount = Self(key: "ui.skippedCount", english: "Skipped")
        static let reviewAvailable = Self(key: "ui.reviewAvailable", english: "Review available items only")
        static let incomplete = Self(key: "ui.incomplete", english: "Incomplete records for this period")
        static let notMeasured = Self(key: "ui.notMeasured", english: "Not measured")
        static let netChange = Self(key: "ui.netChange", english: "Available space change")
        static let appBundles = Self(key: "ui.appBundles", english: "App bundles")
        static let outsideFilter = Self(key: "ui.outsideFilter", english: "Selected outside filter")
        fileprivate let key: String
        fileprivate let english: String

        static let aiBasicFootprint = Self(key: "ai.basic-footprint", english: "Basic footprint")
        static let aiDataItems = Self(key: "ai.data-items", english: "Data items")
        static let aiDeepAnalysis = Self(key: "ai.deep-analysis", english: "Deep analysis")
        static let aiDeveloperStorage = Self(key: "ai.developer-storage", english: "Developer storage")
        static let developerToolsTitle = Self(key: "developer-tools.title", english: "Developer Tools")
        static let developerToolsSubtitle = Self(key: "developer-tools.subtitle", english: "Rebuildable caches and downloaded toolchain components")
        static let developerToolsCheckFirst = Self(key: "developer-tools.check-first", english: "Review before cleaning; tools may need to download or rebuild these files again.")
        static let developerToolsScan = Self(key: "developer-tools.scan", english: "Scan Developer Tools")
        static let developerToolsEmpty = Self(key: "developer-tools.empty", english: "No Developer Tool Caches Found")
        static let developerToolsEmptyDescription = Self(key: "developer-tools.empty-description", english: "Run a scan to check supported Xcode, package-manager, browser-test, and compiler caches.")
        static let developerToolsReview = Self(key: "developer-tools.review", english: "Review Selected")
        static let developerToolsSectionCaches = Self(key: "developer-tools.section-caches", english: "Caches & Components")
        static let developerToolsSectionDevices = Self(key: "developer-tools.section-devices", english: "Simulator Devices")
        static let developerToolsSectionRuntimes = Self(key: "developer-tools.section-runtimes", english: "Simulator Runtimes")
        static let developerToolsManagedInXcode = Self(key: "developer-tools.managed-in-xcode", english: "Manage in Xcode")
        static let developerSimulatorInUse = Self(key: "developer-tools.simulator-in-use", english: "In use")
        static let developerSimulatorGeneric = Self(key: "developer-tools.simulator-generic", english: "Simulator")
        static let aiLocalFootprint = Self(key: "ai.local-footprint", english: "Local footprint")
        static let aiNoContentIndexed = Self(key: "ai.no-content-indexed", english: "Conversation and log contents are not indexed.")
        static let aiPluginsManaged = Self(key: "ai.plugins-managed", english: "Plugin packages are managed by their owning application.")
        static let aiPrivacy = Self(key: "ai.privacy", english: "Privacy")
        static let aiSearching = Self(key: "ai.searching", english: "Searching…")
        static let aiSection = Self(key: "ai.section", english: "Section")
        static let aiAgentsCollapse = Self(key: "ai.agents.collapse", english: "Collapse AI Agents")
        static let aiAgentsExpand = Self(key: "ai.agents.expand", english: "Expand AI Agents")
        static let aiUpdateSelectHint = Self(key: "ai.update.select-hint", english: "Select one or more rows first")
        static let aiUpdateOpenApp = Self(key: "ai.update.open-app", english: "Open app to update…")
        static let aiSectionApps = Self(key: "ai.section.apps", english: "AI Agents")
        static let aiSkillsGlobalNote = Self(
            key: "ai.skills.global-note",
            english: "Global skills are shared with other AI agents."
        )
        static let aiSectionCLI = Self(key: "ai.section.cli", english: "CLI Tools")
        static let aiSectionMCP = Self(key: "ai.section.mcp", english: "MCP")
        static let aiGroupCapabilities = Self(key: "ai.group.capabilities", english: "Capabilities")
        static let aiMCPEmpty = Self(key: "ai.mcp.empty", english: "No MCP servers found")
        static let aiMCPUsedBy = Self(key: "ai.mcp.used-by", english: "Used by")
        static let aiMCPTransport = Self(key: "ai.mcp.transport", english: "Transport")
        static let aiMCPState = Self(key: "ai.mcp.state", english: "State")
        static let aiMCPEnabled = Self(key: "ai.mcp.enabled", english: "Enabled")
        static let aiMCPDisabled = Self(key: "ai.mcp.disabled", english: "Disabled")
        static let aiOtherToolsEmpty = Self(key: "ai.other.empty", english: "No other AI tools found")
        static let aiOtherKind = Self(key: "ai.other.kind", english: "Role")
        static let aiOtherInstall = Self(key: "ai.other.install", english: "Installed via")
        static let aiOtherKindConfigManager = Self(key: "ai.other.kind.config-manager", english: "Config manager")
        static let aiOtherKindHookProvider = Self(key: "ai.other.kind.hook-provider", english: "Hook provider")
        static let aiOtherKindMCPServer = Self(key: "ai.other.kind.mcp-server", english: "MCP server")
        static let aiOtherKindPluginSource = Self(key: "ai.other.kind.plugin-source", english: "Plugin source")
        static let aiOtherKindPackage = Self(key: "ai.other.kind.package", english: "Package")
        static let aiOtherInstallApp = Self(key: "ai.other.install.app", english: "Application")
        static let aiOtherInstallMCP = Self(key: "ai.other.install.mcp", english: "MCP registration")
        static let aiAgentHooks = Self(key: "ai.agent.hooks", english: "Hooks")
        static let aiAgentInstructions = Self(key: "ai.agent.instructions", english: "Instructions")
        static let aiAgentMCP = Self(key: "ai.agent.mcp", english: "MCP")
        static let aiDuplicateStorage = Self(key: "ai.duplicate.storage", english: "Duplicate storage")
        static let aiSectionOtherTools = Self(key: "ai.section.other-tools", english: "Other AI Tools")
        static let aiOverviewApps = Self(key: "ai.overview.apps", english: "AI Agents")
        static let aiAgentsLocal = Self(key: "ai.agents.local", english: "Local Agents")
        static let aiAgentsRemote = Self(key: "ai.agents.remote", english: "Remote Agents")
        static let aiAgentsLocalEmpty = Self(key: "ai.agents.local-empty", english: "No local agents found")
        static let aiAgentsRemoteEmpty = Self(key: "ai.agents.remote-empty", english: "No remote agents found")
        static let aiAgentsSelect = Self(key: "ai.agents.select", english: "Select an AI Agent")
        static let aiAgentStorage = Self(key: "ai.agent.storage", english: "Data & Storage")
        static let aiAgentNotApplicable = Self(key: "ai.agent.not-applicable", english: "Not applicable")
        static let aiAgentModuleEmpty = Self(key: "ai.agent.module-empty", english: "None detected")
        static let aiAgentFormApp = Self(key: "ai.agent.form.app", english: "App")
        static let aiAgentFormCLI = Self(key: "ai.agent.form.cli", english: "CLI")
        static let aiAgentFormCloud = Self(key: "ai.agent.form.cloud", english: "Cloud")
        static let aiAgentFormFactors = Self(key: "ai.agent.form-factors", english: "Form factors")
        static let aiOverviewCLIs = Self(key: "ai.overview.clis", english: "CLI tools")
        static let aiOverviewPartialCoverage = Self(key: "ai.overview.partial-coverage", english: "Partial coverage")
        static let aiOverviewDiscovering = Self(key: "ai.overview.discovering", english: "Discovering AI tools…")
        static let aiOverviewDiscoveryIssue = Self(key: "ai.overview.discovery-issue", english: "Discovery issue")
        static let aiHealthSection = Self(key: "ai.health.section", english: "Health findings")
        static let aiHealthDuplicate = Self(key: "ai.health.duplicate", english: "Duplicated skills")
        static let aiHealthLargeFootprint = Self(key: "ai.health.large-footprint", english: "Large footprint")
        static let aiHealthSymlink = Self(key: "ai.health.symlink", english: "Symlinked skills")
        static let aiHealthUnreferenced = Self(key: "ai.health.unreferenced", english: "Unreferenced skills")
        static let aiConfigSection = Self(key: "ai.config.section", english: "Model & configuration")
        static let aiConfigModel = Self(key: "ai.config.model", english: "Model")
        static let aiConfigReasoningEffort = Self(key: "ai.config.reasoning-effort", english: "Reasoning effort")
        static let aiConfigCredential = Self(key: "ai.config.credential", english: "Credential")
        static let aiConfigCredentialConfigured = Self(key: "ai.config.credential-configured", english: "Configured")
        static let aiConfigCredentialNone = Self(key: "ai.config.credential-none", english: "Not detected")
        static let aiCLIExecutable = Self(key: "ai.cli.executable", english: "Executable")
        static let aiCLIInstallSource = Self(key: "ai.cli.install-source", english: "Install source")
        static let aiCLIInstallLocal = Self(key: "ai.cli.install-local", english: "Local install")
        static let aiCLIOwner = Self(key: "ai.cli.owner", english: "Owner")
        static let aiCLIStatus = Self(key: "ai.cli.status", english: "Status")
        static let aiCLIAvailable = Self(key: "ai.cli.available", english: "Available")
        static let aiCLIAliases = Self(key: "ai.cli.aliases", english: "Aliases")
        static let aiCLIEmpty = Self(key: "ai.cli.empty", english: "No standalone CLI tools found")
        static let aiGroupBundled = Self(key: "ai.group.bundled", english: "Bundled")
        static let aiGroupEmpty = Self(key: "ai.group.empty", english: "No ownership groups")
        static let aiGroupGlobal = Self(key: "ai.group.global", english: "Global")
        static let aiGroupNoItems = Self(key: "ai.group.no-items", english: "No items in this group")
        static let aiGroupProject = Self(key: "ai.group.project", english: "Project")
        static let aiGroupScope = Self(key: "ai.group.scope", english: "Scope")
        static let aiGroupSelect = Self(key: "ai.group.select", english: "Select a group")
        static let aiGroupSharedPlugins = Self(key: "ai.group.shared-plugins", english: "Global Plugins")
        static let aiGroupSharedSkills = Self(key: "ai.group.shared-skills", english: "Global Skills")
        static let aiGroupSystem = Self(key: "ai.group.system", english: "System")
        static let aiGroupUnknown = Self(key: "ai.group.unknown", english: "Unknown")
        static let aiProjectAddFolder = Self(key: "ai.project.add-folder", english: "Add Project Folder…")
        static let aiProjectNoApprovedFolders = Self(key: "ai.project.no-approved-folders", english: "No approved project folders")
        static let aiProjectRemoveFolder = Self(key: "ai.project.remove-folder", english: "Remove Project")
        static let aiProjectScanning = Self(key: "ai.project.scanning", english: "Scanning project assets…")
        static let aiUpdateCancel = Self(key: "ai.update.cancel", english: "Cancel Check")
        static let aiUpdateCheckNow = Self(key: "ai.update.check-now", english: "Check for Updates")
        static let aiUpdateCheckSelected = Self(key: "ai.update.check-selected", english: "Check Selected for Updates")
        static let aiUpdateSelected = Self(key: "ai.update.update-selected", english: "Update Selected…")
        static let aiUpdateDeferred = Self(key: "ai.update.deferred", english: "Manual updates arrive in a later step.")
        static let aiUpdateConfirmTitle = Self(key: "ai.update.confirm.title", english: "Update Selected Tools")
        static let aiUpdateConfirmExecutable = Self(key: "ai.update.confirm.executable", english: "Will update")
        static let aiUpdateConfirmSkipped = Self(key: "ai.update.confirm.skipped", english: "Cannot update")
        static let aiUpdateConfirmButton = Self(key: "ai.update.confirm.button", english: "Confirm Update")
        static let aiUpdateConfirmClose = Self(key: "ai.update.confirm.close", english: "Close")
        static let aiUpdateConfirmWarning = Self(key: "ai.update.confirm.warning", english: "Package managers may run each package's own install scripts. SpacePilot runs a fixed command per tool and never uses a shell.")
        static let aiUpdateConfirmVia = Self(key: "ai.update.confirm.via", english: "via")
        static let aiUpdateConfirmRunning = Self(key: "ai.update.confirm.running", english: "Updating…")
        static let aiUpdateSkipUnsupported = Self(key: "ai.update.skip.unsupported", english: "No trusted update source")
        static let aiUpdateSkipCheckOnly = Self(key: "ai.update.skip.check-only", english: "Check only — no automatic update")
        static let aiUpdateSkipNotChecked = Self(key: "ai.update.skip.not-checked", english: "Not checked yet")
        static let aiUpdateSkipAlreadyLatest = Self(key: "ai.update.skip.already-latest", english: "Already up to date")
        static let aiUpdateSkipNoTarget = Self(key: "ai.update.skip.no-target", english: "No target version")
        static let aiUpdateSkipInvalidTarget = Self(key: "ai.update.skip.invalid-target", english: "Invalid target version")
        static let aiUpdateOutcomeSucceeded = Self(key: "ai.update.outcome.succeeded", english: "Updated")
        static let aiUpdateOutcomeManagerUnavailable = Self(key: "ai.update.outcome.manager-unavailable", english: "Manager unavailable")
        static let aiUpdateOutcomeFailed = Self(key: "ai.update.outcome.failed", english: "Failed")
        static let aiUpdateOutcomeTimedOut = Self(key: "ai.update.outcome.timed-out", english: "Timed out")
        static let aiUpdateOutcomeCancelled = Self(key: "ai.update.outcome.cancelled", english: "Cancelled")
        static let aiUpdateOutcomeVersionMismatch = Self(key: "ai.update.outcome.version-mismatch", english: "Version mismatch")
        static let aiUpdatePlanSupported = Self(key: "ai.update.plan.supported", english: "Ready to check")
        static let aiUpdatePlanUnsupported = Self(key: "ai.update.plan.unsupported", english: "No update source")
        static let aiUpdateEvidenceApplication = Self(key: "ai.update.evidence.application", english: "Application bundle")
        static let aiUpdateEvidenceCLI = Self(key: "ai.update.evidence.cli", english: "CLI probe")
        static let aiUpdateEvidenceConflict = Self(key: "ai.update.evidence.conflict", english: "Version conflict")
        static let aiUpdateEvidencePackage = Self(key: "ai.update.evidence.package", english: "Package receipt")
        static let aiUpdateEvidencePlugin = Self(key: "ai.update.evidence.plugin", english: "Plugin manifest")
        static let aiUpdateEvidenceSkill = Self(key: "ai.update.evidence.skill", english: "Skill manifest")
        static let aiUpdateEvidenceUnknown = Self(key: "ai.update.evidence.unknown", english: "No trusted version")
        static let aiUpdateLatest = Self(key: "ai.update.latest", english: "Latest")
        static let aiUpdateReadOnlyFooter = Self(key: "ai.update.read-only-footer", english: "Update checks are read-only. SpacePilot never installs or modifies AI tools in this step.")
        static let aiUpdateSection = Self(key: "ai.update.section", english: "Updates")
        static let aiUpdateStatus = Self(key: "ai.update.status", english: "Update")
        static let aiUpdateStatusAvailable = Self(key: "ai.update.status.available", english: "Update available")
        static let aiUpdateStatusChecking = Self(key: "ai.update.status.checking", english: "Checking…")
        static let aiUpdateStatusFailed = Self(key: "ai.update.status.failed", english: "Check failed")
        static let aiUpdateStatusUnknown = Self(key: "ai.update.status.unknown", english: "Unknown")
        static let aiUpdateStatusUnsupported = Self(key: "ai.update.status.unsupported", english: "Unsupported")
        static let aiUpdateStatusUpToDate = Self(key: "ai.update.status.up-to-date", english: "Up to date")
        static let aiUpdateSummaryAvailable = Self(key: "ai.update.summary.available", english: "Available updates")
        static let aiUpdateSummaryFailed = Self(key: "ai.update.summary.failed", english: "Failed checks")
        static let aiUpdateSummaryUnknown = Self(key: "ai.update.summary.unknown", english: "Unknown")
        static let aiUpdateSummaryUnsupported = Self(key: "ai.update.summary.unsupported", english: "Unsupported")
        static let aiUpdateSummaryUpToDate = Self(key: "ai.update.summary.up-to-date", english: "Up to date")
        static let aiSkillsEmpty = Self(key: "ai.skills.empty", english: "No skills indexed")
        static let aiAppsDiscovered = Self(key: "ai.apps.discovered", english: "Discovered")
        static let aiStateNotScanned = Self(key: "ai.state.not-scanned", english: "Run a scan to discover AI tools.")
        static let aiStateNoResults = Self(key: "ai.state.no-results", english: "No results")
        static let aiSelectApplication = Self(key: "ai.select-application", english: "Select an AI application")
        static let aiStorageBreakdown = Self(key: "ai.storage-breakdown", english: "Space breakdown")
        static let aiTotalIndexedSpace = Self(key: "ai.total-indexed-space", english: "Total indexed space")
        static let application = Self(key: "app.application", english: "Application")
        static let applicationAnalysisCompleted = Self(key: "app.analysis-completed", english: "Last analyzed")
        static let applicationAnalysisInProgress = Self(key: "app.analysis-in-progress", english: "Analyzing related files…")
        static let applicationDiskUsage = Self(key: "app.disk-usage", english: "Disk usage")
        static let applicationLastUsed = Self(key: "app.last-used", english: "Last used")
        static let applicationOnlyHighConfidence = Self(key: "app.only-high-confidence", english: "Only high-confidence related files are preselected.")
        static let applicationRelated = Self(key: "app.related", english: "Related")
        static let applicationReset = Self(key: "app.reset", english: "Reset…")
        static let applicationReviewReset = Self(key: "app.review-reset", english: "Review Reset…")
        static let applicationReviewUninstall = Self(key: "app.review-uninstall", english: "Review Uninstall…")
        static let applicationSearch = Self(key: "app.search-applications", english: "Search applications")
        static let applicationSort = Self(key: "app.sort", english: "Sort applications")
        static let applicationTotalSpace = Self(key: "app.total-space", english: "Total size")
        static let applicationBundleSize = Self(key: "app.bundle-size", english: "App size (Finder)")
        static let applicationUninstall = Self(key: "app.uninstall", english: "Uninstall…")
        static let cacheEmptyDescription = Self(key: "cache.empty-description", english: "No recognized application caches are currently available.")
        static let cacheEmptyTitle = Self(key: "cache.empty-title", english: "No Application Caches")
        static let cacheLimitedCoverage = Self(key: "cache.limited-coverage", english: "Some cache locations could not be read")
        static let cacheNoMatching = Self(key: "cache.no-matching", english: "No Matching Caches")
        static let cacheNoMatchingDescription = Self(key: "cache.no-matching-description", english: "Choose another safety filter or search term.")
        static let cacheReviewSelected = Self(key: "cache.review-selected", english: "Review Selected")
        static let cacheSafetyFilter = Self(key: "cache.safety-filter", english: "Cache safety")
        static let cacheScan = Self(key: "cache.scan", english: "Scan Caches")
        static let cacheSelectSafe = Self(key: "cache.select-safe", english: "Select Safe")
        static let cacheSort = Self(key: "cache.sort", english: "Sort caches")
        static let cacheSortLargest = Self(key: "cache.sort-largest", english: "Largest First")
        static let cacheSortName = Self(key: "cache.sort-name", english: "Name")
        static let cacheTitle = Self(key: "cache.title", english: "Application Caches")
        static let cleanupConfirmSensitive = Self(key: "cleanup.confirm-sensitive", english: "Also move the sensitive conversation, project, or settings data listed above")
        static let cleanupConfirmTrash = Self(key: "cleanup.confirm-trash", english: "I understand these items will be moved to the Trash")
        static let cleanupClearSelection = Self(key: "cleanup.clear-selection", english: "Clear")
        static let cleanupHistoryEmpty = Self(key: "cleanup.history-empty", english: "No cleanup history")
        static let cleanupHistoryEmptyDescription = Self(key: "cleanup.history-empty-description", english: "Verified cleanup operations will appear here.")
        static let cleanupMoveSelectedTrash = Self(key: "cleanup.move-selected-trash", english: "Move Selected to Trash")
        static let cleanupMoveTrash = Self(key: "cleanup.move-trash", english: "Move to Trash")
        static let cleanupMoving = Self(key: "cleanup.moving", english: "Moving…")
        static let cleanupReview = Self(key: "cleanup.review", english: "Review Cleanup")
        static let cleanupReviewDescription = Self(key: "cleanup.review-description", english: "These exact items will be moved to the Trash. You can restore them from the Trash until it is emptied.")
        static let cleanupSelectAll = Self(key: "cleanup.select-all", english: "Select All")
        static let category = Self(key: "common.category", english: "Category")
        static let items = Self(key: "common.items", english: "Items")
        static let name = Self(key: "common.name", english: "Name")
        static let plugin = Self(key: "common.plugin", english: "Plugin")
        static let revealFinder = Self(key: "common.reveal-finder", english: "Reveal in Finder")
        static let searchCurrent = Self(key: "common.search-current", english: "Search current view")
        static let skill = Self(key: "common.skill", english: "Skill")
        static let source = Self(key: "common.source", english: "Source")
        static let overviewAnalyzeMac = Self(key: "overview.analyze-mac", english: "Analyze this Mac")
        static let overviewAnalyzedCategoriesChart = Self(key: "overview.analyzed-categories-chart", english: "Locally analyzed categories")
        static let overviewAnalyzedCategoriesDescription = Self(key: "overview.analyzed-categories-description", english: "These bars cover locally analyzed data, not the whole disk.")
        static let overviewAnalyzedCategoriesEmpty = Self(key: "overview.analyzed-categories-empty", english: "No locally analyzed categories are available yet.")
        static let overviewAnalyzedLocally = Self(key: "overview.analyzed-locally", english: "Analyzed locally")
        static let overviewDiskAvailable = Self(key: "overview.disk-available", english: "Available")
        static let overviewDiskCapacityChart = Self(key: "overview.disk-capacity-chart", english: "Internal disk capacity")
        static let overviewDiskCapacityUnavailableDescription = Self(key: "overview.disk-capacity-unavailable-description", english: "Whole-disk capacity is unavailable. Only locally analyzed data is shown.")
        static let overviewDiskTotal = Self(key: "overview.disk-total", english: "Total capacity")
        static let overviewDiskUsed = Self(key: "overview.disk-used", english: "Used")
        static let overviewInternalDiskUsed = Self(key: "overview.internal-disk-used", english: "Internal disk used")
        static let overviewLimitedCoverage = Self(key: "overview.limited-coverage", english: "Limited coverage")
        static let overviewLimitedCoverageDescription = Self(key: "overview.limited-coverage-description", english: "Some folders could not be read. Results show only verified data.")
        static let overviewNoRecommendations = Self(key: "overview.no-recommendations", english: "No safe cleanup recommendations yet.")
        static let overviewQuickActions = Self(key: "overview.quick-actions", english: "Quick actions")
        static let overviewRecentCleanup = Self(key: "overview.recent-cleanup", english: "Recent cleanup")
        static let overviewRecentAdded = Self(key: "overview.recent-added", english: "Added")
        static let overviewRecentChangesSummary = Self(key: "overview.recent-changes-summary", english: "Changes in the last 7 days")
        static let overviewRecentGrown = Self(key: "overview.recent-grown", english: "Grown")
        static let overviewRecentReleased = Self(key: "overview.recent-released", english: "Released")
        static let overviewRescan = Self(key: "overview.rescan", english: "Rescan")
        static let overviewReviewSafeCleanup = Self(key: "overview.review-safe-cleanup", english: "Review safe cleanup")
        static let overviewSafeRecommendations = Self(key: "overview.safe-recommendations", english: "Safe recommendations")
        static let overviewSpaceDetails = Self(key: "overview.space-details", english: "Space details")
        static let overviewStartScan = Self(key: "overview.start-scan", english: "Start Scan")
        static let overviewStatusAttention = Self(key: "overview.status-attention", english: "Storage is getting tight")
        static let overviewStatusCritical = Self(key: "overview.status-critical", english: "Storage is critically low")
        static let overviewStatusHealthy = Self(key: "overview.status-healthy", english: "Storage looks healthy")
        static let overviewStatusUnknown = Self(key: "overview.status-unknown", english: "Disk status unavailable")
        static let overviewStorageStatus = Self(key: "overview.storage-status", english: "Storage status")
        static let overviewStorageGlance = Self(key: "overview.storage-glance", english: "Storage at a glance")
        static let overviewTopOpportunities = Self(key: "overview.top-opportunities", english: "Top cleanup opportunities")
        static let overviewViewApplications = Self(key: "overview.view-applications", english: "View application storage")
        static let overviewViewHistory = Self(key: "overview.view-history", english: "View history")
        static let overviewViewInstallers = Self(key: "overview.view-installers", english: "View installers")
        static let overviewViewLargestItems = Self(key: "overview.view-largest-items", english: "View largest items")
        static let overviewViewRecentChanges = Self(key: "overview.view-recent-changes", english: "View recent changes")
        static let overviewWorksLocally = Self(key: "overview.works-locally", english: "SpacePilot works locally and indexes metadata only.")
        static let pluginDiagnosticEmptySkill = Self(key: "plugins.diagnostic-empty-skill", english: "A Plugin skill declaration was rejected or empty.")
        static let pluginDiagnosticGeneric = Self(key: "plugins.diagnostic-generic", english: "Plugin discovery reported an issue.")
        static let pluginDiagnosticInvalidManifest = Self(key: "plugins.diagnostic-invalid-manifest", english: "A Plugin manifest could not be read.")
        static let pluginDiagnosticMissingManifest = Self(key: "plugins.diagnostic-missing-manifest", english: "A Plugin manifest could not be found.")
        static let pluginDiagnosticPathInaccessible = Self(key: "plugins.diagnostic-path-inaccessible", english: "A Plugin path could not be accessed.")
        static let scanCancelled = Self(key: "scan.cancelled", english: "Scan cancelled")
        static let settingsDiagnostics = Self(key: "settings.diagnostics", english: "Diagnostics")
        static let settingsDiagnosticsDescription = Self(key: "settings.diagnostics-description", english: "Exported diagnostics contain counts and status metadata, not file paths, conversations, or log contents.")
        static let settingsAppearance = Self(key: "settings.appearance", english: "Appearance")
        static let settingsPresentationMode = Self(key: "settings.presentation-mode", english: "Display style")
        static let settingsPresentationWindow = Self(key: "settings.presentation-window", english: "Full Window")
        static let settingsPresentationDynamicIsland = Self(key: "settings.presentation-dynamic-island", english: "Dynamic Island")
        static let settingsPresentationWindowDescription = Self(key: "settings.presentation-window-description", english: "Show SpacePilot in its standard resizable window.")
        static let settingsPresentationDynamicIslandDescription = Self(key: "settings.presentation-dynamic-island-description", english: "Keep a compact storage status panel at the top of the screen. Click it to expand quick actions.")
        static let dynamicIslandTitle = Self(key: "dynamic-island.title", english: "SpacePilot")
        static let dynamicIslandExpand = Self(key: "dynamic-island.expand", english: "Expand SpacePilot Dynamic Island")
        static let dynamicIslandCollapse = Self(key: "dynamic-island.collapse", english: "Collapse SpacePilot Dynamic Island")
        static let dynamicIslandNoData = Self(key: "dynamic-island.no-data", english: "Ready to analyze storage")
        static let dynamicIslandNoDataDescription = Self(key: "dynamic-island.no-data-description", english: "Run a scan to show available and safely reclaimable space.")
        static let dynamicIslandShowWindow = Self(key: "dynamic-island.show-window", english: "Full Window")
        static let settingsDiskAccess = Self(key: "settings.disk-access", english: "Disk access")
        static let settingsDiskAccessDescription = Self(key: "settings.disk-access-description", english: "Grant Full Disk Access only if you want broader coverage. SpacePilot reports inaccessible folders instead of guessing.")
        static let settingsExportDiagnostics = Self(key: "settings.export-diagnostics", english: "Export Diagnostics…")
        static let settingsOpenDiskAccess = Self(key: "settings.open-disk-access", english: "Open Full Disk Access Settings")
        static let settingsPrivacy = Self(key: "settings.privacy", english: "Privacy")
        static let settingsPrivacyDescription = Self(key: "settings.privacy-description", english: "All analysis stays on this Mac. SpacePilot stores metadata, not conversation or log contents.")
        static let storageAllAnalyzed = Self(key: "storage.all-analyzed", english: "All Analyzed Items")
        static let storageAnalyzedCategories = Self(key: "storage.analyzed-categories", english: "Analyzed Categories")
        static let storageAvailable = Self(key: "storage.available", english: "Available")
        static let storageCategories = Self(key: "storage.categories", english: "Categories")
        static let storageInternalDisk = Self(key: "storage.internal-disk", english: "Internal Disk")
        static let storageLargest = Self(key: "storage.largest", english: "Largest")
        static let storageLargestItems = Self(key: "storage.largest-items", english: "Largest analyzed items")
        static let storageNoMatching = Self(key: "storage.no-matching", english: "No Matching Items")
        static let storageNoMatchingDescription = Self(key: "storage.no-matching-description", english: "Choose another category or display mode.")
        static let storageOldItems = Self(key: "storage.old-items", english: "Not modified in 180+ days")
        static let storageOlder180 = Self(key: "storage.older-180", english: "Older than 180 days")
        static let storageOtherAnalyzed = Self(key: "storage.other-analyzed", english: "Other Analyzed")
        static let storageReviewSafeCleanup = Self(key: "storage.review-safe-cleanup", english: "Review Safe Cleanup")
        static let storageTotalCapacity = Self(key: "storage.total-capacity", english: "Total Capacity")
        static let storageUnattributed = Self(key: "storage.unattributed", english: "Unanalyzed / System")
        static let storageUnattributedDescription = Self(key: "storage.unattributed-description", english: "Used space that is not mapped to readable indexed paths. It can include macOS data, snapshots, purgeable storage, and inaccessible folders.")
        static let storageUsed = Self(key: "storage.used", english: "Used")
        static let storageChangesRecent = Self(key: "storage.changes.recent", english: "Recent Changes")
        static let storageChangesRange = Self(key: "storage.changes.range", english: "Time Range")
        static let storageChanges24Hours = Self(key: "storage.changes.24-hours", english: "24 Hours")
        static let storageChanges7Days = Self(key: "storage.changes.7-days", english: "7 Days")
        static let storageChanges30Days = Self(key: "storage.changes.30-days", english: "30 Days")
        static let storageChangesAll = Self(key: "storage.changes.all", english: "All")
        static let storageChangesAdded = Self(key: "storage.changes.added", english: "Added")
        static let storageChangesGrown = Self(key: "storage.changes.grown", english: "Grown")
        static let storageChangesDeleted = Self(key: "storage.changes.deleted", english: "Deleted")
        static let storageChangesReleased = Self(key: "storage.changes.released", english: "Released")
        static let storageChangesDiskDelta = Self(key: "storage.changes.disk-delta", english: "Available Space Change")
        static let storageChangesItem = Self(key: "storage.changes.item", english: "Changed Item")
        static let storageChangesType = Self(key: "storage.changes.type", english: "Type")
        static let storageChangesTime = Self(key: "storage.changes.time", english: "Observed")
        static let storageChangesSize = Self(key: "storage.changes.size", english: "Change")
        static let storageChangesSafeOnly = Self(key: "storage.changes.safe-only", english: "Safe only")
        static let storageChangesSafety = Self(key: "storage.changes.safety", english: "Cleanability")
        static let storageChangesWaitingBaseline = Self(key: "storage.changes.waiting-baseline", english: "Change Tracking Is Ready")
        static let storageChangesEmpty = Self(key: "storage.changes.empty", english: "No Matching Changes")
        static let storageChangesEmptyDescription = Self(key: "storage.changes.empty-description", english: "Changes of 100 MB or more will appear here; smaller changes are grouped by folder.")
        static let storageChangesCoverageGap = Self(key: "storage.changes.coverage-gap", english: "Some file-system events were unavailable. Totals for this period may be incomplete.")
    }
    static let allKeys: Set<String> = [
        "ui.appReadingData",
        "ui.appContainerPending",
        "ui.appContainerUnavailable",
        "ui.appUpdateSize",
        "ui.appContainerHelp",
        "ui.wxBreakdown",
        "ui.dataLogs",
        "ui.dataExtensions",
        "ui.dataSites",
        "ui.dataProfile",
        "ui.dataLargest",
        "ui.dataChanged",
        "ui.dataDirect",
        "ui.dataDelta",
        "ui.dataNoChange",
        "ui.dataBaseline",
        "ui.dataReview",
        "ui.dataProtect",
        "ui.dataScope",
        "ui.dataStart",
        "ui.dataMissing",
        "ui.dataNote",
        "ui.dataRoot",
        "ui.theme",
        "ui.themeSystem",
        "ui.themeLight",
        "ui.themeDark",
        "ui.fileAnalysis",
        "ui.fileTools",
        "ui.fileBig",
        "ui.fileTwins",
        "ui.fileStart",
        "ui.fileRepeat",
        "ui.filePick",
        "ui.fileLimit",
        "ui.fileLargeHint",
        "ui.fileDuplicateHint",
        "ui.fileKeep",
        "ui.fileRestricted",
        "ui.fileLast",
        "ui.fileCheck",
        "ui.fileRefused",
        "ui.filePartialMove",
        "ui.fileHistoryError",
        "ui.filePersonal",
        "ui.fileMovedNote",
        "ui.fileEstimate",
        "ui.fileChoice",
        "ui.fileNoHits",
        "ui.fileNoFilter",
        "ui.fileCounting",
        "ui.fileChecking",
        "ui.fileStopped",
        "ui.fileBadRoot",
        "ui.fileUnreadable",
        "ui.filePartial",
        "ui.fileCapped",
        "ui.fileIgnored",
        "ui.fileCount",
        "ui.fileGroupCount",
        "ui.fileExtra",
        "ui.fileLogical",
        "ui.filePhysical",
        "ui.fileFilter",
        "ui.fileCopies",
        "ui.fileMore",
        "ui.fileFinish",
        "ui.fileOpen",
        "ui.fileCollapse",
        "ui.fileExpand",
        "ui.wxTitle",
        "ui.wxScope",
        "ui.wxNote",
        "ui.wxStart",
        "ui.wxRead",
        "ui.wxReused",
        "ui.wxAt",
        "ui.wxAttachments",
        "ui.wxVideo",
        "ui.wxFiles",
        "ui.wxImages",
        "ui.wxAudio",
        "ui.wxDatabase",
        "ui.wxCache",
        "ui.wxTemporary",
        "ui.wxOther",
        "ui.wxEmpty",
        "ui.wxMissing",
        "ui.wxRebuild",
        "ui.appAnalysisQueued",
        "ui.appAccessPending",
        "ui.appAnalysisRetry",
        "ui.appAnalysisTimeout",
        "ui.growthUnavailable",
        "ui.growthRecording",
        "ui.growthMore",
        "ui.growthMissing",
        "ui.growthHidden",
        "ui.growthIgnoreNote",
        "ui.growthRestore",
        "ui.growthIgnored",
        "ui.growthIgnore",
        "ui.growthAggregate",
        "ui.growthEstimate",
        "ui.growthFolder",
        "ui.growthProject",
        "ui.growthMatched",
        "ui.growthEmpty",
        "ui.growthPartial",
        "ui.growthGap",
        "ui.growthScope",
        "ui.growthSamples",
        "ui.growthTotal",
        "ui.growthSources",
        "ui.goalLimit",
        "ui.goalHint",
        "ui.goalCovered",
        "ui.goalAfter",
        "ui.goalShort",
        "ui.goalReached",
        "ui.goalSave",
        "ui.goalCustom",
        "ui.goalDefault",
        "ui.changeGoal",
        "ui.spaceGoal",
        "ui.standaloneHint",
        "ui.canReview",
        "ui.requiresQuit",
        "ui.capacityOverlap",
        "ui.cleanupOther",
        "ui.cleanupFootprint",
        "ui.usageBreakdown",
        "ui.dataProtection",
        "ui.scanScope",
        "ui.healthyThreshold",
        "ui.growth",
        "ui.agentStorage",
        "ui.coverageDetails",
        "ui.reviewCount",
        "ui.standaloneCLI",
        "ui.notChecked",
        "ui.cacheHint",
        "ui.allFiles",
        "ui.topSearch",
        "ui.appFilesSearch",
        "ui.topFiles",
        "ui.topApps",
        "ui.lastScan",
        "ui.failedCount",
        "ui.skippedCount",
        "ui.reviewAvailable",
        "ui.incomplete",
        "ui.notMeasured",
        "ui.netChange",
        "ui.appBundles",
        "ui.outsideFilter",
        "ai.agents.collapse",
        "ai.agents.expand",
        "ai.update.select-hint",
        "ai.update.open-app",

        "category.ai-data", "category.application", "category.cache", "category.conversation",
        "category.developer", "category.log", "category.model", "category.personal",
        "category.installer", "category.plugin", "category.skill", "category.system", "category.unclassified",
        "common.cancel", "common.location", "common.management", "common.risk", "common.scan",
        "common.skills", "common.space", "common.version", "nav.applications",
        "nav.cleanup-history", "nav.developer-ai", "nav.overview", "nav.storage",
        "plugins.discovery-failed", "plugins.empty", "plugins.official-handoff", "plugins.title",
        "risk.managed", "risk.rebuildable", "risk.safe", "risk.sensitive", "state.no-data",
        "state.preparing-summary",
        "ai.basic-footprint", "ai.data-items", "ai.deep-analysis", "ai.developer-storage",
        "developer-tools.title", "developer-tools.subtitle", "developer-tools.check-first",
        "developer-tools.scan", "developer-tools.empty", "developer-tools.empty-description",
        "developer-tools.review",
        "developer-tools.cache-name", "developer-tools.device-support-name",
        "developer-tools.xcode-derived-data", "developer-tools.section-caches",
        "developer-tools.section-devices", "developer-tools.section-runtimes",
        "developer-tools.managed-in-xcode", "developer-tools.simulator-runtime-name",
        "developer-tools.simulator-build", "developer-tools.simulator-last-used",
        "developer-tools.simulator-in-use", "developer-tools.simulator-generic",
        "developer-tools.simulator-state-booted", "developer-tools.simulator-state-shutdown",
        "developer-tools.simulator-state-ready",
        "ai.local-footprint", "ai.manage-in", "ai.no-content-indexed", "ai.plugins-managed",
        "ai.privacy", "ai.searching", "ai.section", "ai.select-application",
        "ai.skills-visible", "ai.skills.global-note", "ai.skills.scope-agent",
        "ai.skills.scope-global", "ai.storage-breakdown", "ai.total-indexed-space",
        "ai.duplicate.copies", "ai.duplicate.summary",
        "ai.list.and-more", "ai.section.apps", "ai.section.cli", "ai.section.mcp",
        "ai.group.capabilities", "ai.mcp.empty", "ai.mcp.used-by", "ai.mcp.transport", "ai.mcp.state", "ai.mcp.enabled", "ai.mcp.disabled", "ai.other.empty", "ai.other.kind", "ai.other.install", "ai.other.kind.config-manager", "ai.other.kind.hook-provider", "ai.other.kind.mcp-server", "ai.other.kind.plugin-source", "ai.other.kind.package", "ai.other.install.app", "ai.other.install.mcp", "ai.agent.hooks", "ai.agent.instructions", "ai.agent.mcp", "ai.duplicate.storage",
        "ai.section.other-tools", "ai.overview.apps", "ai.overview.clis",
        "ai.agents.local", "ai.agents.remote", "ai.agents.local-empty", "ai.agents.remote-empty",
        "ai.agents.select", "ai.agent.storage", "ai.agent.not-applicable", "ai.agent.module-empty",
        "ai.agent.form.app", "ai.agent.form.cli", "ai.agent.form.cloud", "ai.agent.form-factors",
        "ai.overview.partial-coverage", "ai.overview.discovering", "ai.overview.discovery-issue",
        "ai.health.section", "ai.health.duplicate", "ai.health.large-footprint",
        "ai.health.symlink",
        "ai.health.unreferenced",
        "ai.config.section", "ai.config.model", "ai.config.reasoning-effort",
        "ai.config.credential", "ai.config.credential-configured", "ai.config.credential-none",
        "ai.cli.executable", "ai.cli.owner", "ai.cli.status", "ai.cli.available",
        "ai.cli.install-source", "ai.cli.install-local",
        "ai.cli.aliases",
        "ai.cli.empty", "ai.group.bundled", "ai.group.empty", "ai.group.global",
        "ai.group.no-items", "ai.group.project", "ai.group.scope", "ai.group.select", "ai.group.system",
        "ai.group.shared-plugins", "ai.group.shared-skills",
        "ai.group.unknown", "ai.project.add-folder", "ai.project.no-approved-folders",
        "ai.project.remove-folder", "ai.project.scanning", "ai.skills.empty", "ai.apps.discovered",
        "ai.project.issue.descriptor-escape", "ai.project.issue.duplicate", "ai.project.issue.invalid-descriptor",
        "ai.project.issue.home-rejected", "ai.project.issue.invalid-payload", "ai.project.issue.missing", "ai.project.issue.no-supported-assets",
        "ai.project.issue.not-directory", "ai.project.issue.overlap", "ai.project.issue.plugin-child-escape",
        "ai.project.issue.root-rejected", "ai.project.issue.symlink-duplicate", "ai.project.issue.tampered",
        "ai.project.issue.unreadable", "ai.update.cancel", "ai.update.check-now",
        "ai.update.check-selected", "ai.update.update-selected", "ai.update.deferred",
        "ai.update.confirm.title", "ai.update.confirm.executable", "ai.update.confirm.skipped",
        "ai.update.confirm.button", "ai.update.confirm.close", "ai.update.confirm.warning",
        "ai.update.confirm.via", "ai.update.confirm.running",
        "ai.update.skip.unsupported", "ai.update.skip.check-only", "ai.update.skip.not-checked",
        "ai.update.skip.already-latest", "ai.update.skip.no-target", "ai.update.skip.invalid-target",
        "ai.update.outcome.succeeded", "ai.update.outcome.manager-unavailable", "ai.update.outcome.failed",
        "ai.update.outcome.timed-out", "ai.update.outcome.cancelled", "ai.update.outcome.version-mismatch",
        "ai.update.plan.supported", "ai.update.plan.unsupported",
        "ai.update.evidence.application", "ai.update.evidence.cli", "ai.update.evidence.conflict",
        "ai.update.evidence.package", "ai.update.evidence.plugin", "ai.update.evidence.skill",
        "ai.update.evidence.unknown", "ai.update.latest", "ai.update.read-only-footer",
        "ai.update.section", "ai.update.status", "ai.update.status.available",
        "ai.update.status.checking", "ai.update.status.failed", "ai.update.status.unknown",
        "ai.update.status.unsupported", "ai.update.status.up-to-date", "ai.update.summary.available",
        "ai.update.summary.failed", "ai.update.summary.unknown", "ai.update.summary.unsupported",
        "ai.update.summary.up-to-date",
        "ai.state.not-scanned", "ai.state.no-results",
        "ai.coverage.permission-denied", "ai.coverage.timeout", "ai.coverage.output-truncated",
        "ai.coverage.invalid-output", "ai.coverage.unavailable", "ai.owner.shared",
        "app.application", "app.analysis-completed", "app.analysis-in-progress",
        "app.association-confidence", "app.last-used",
        "app.evidence.bundle-id", "app.evidence.container-id", "app.evidence.known-rule",
        "app.evidence.name", "app.evidence.signed-helper", "app.only-high-confidence",
        "app.ownership.owned", "app.ownership.possible", "app.ownership.shared",
        "app.bundle-size", "app.disk-usage", "app.related", "app.reset", "app.review-reset", "app.review-uninstall",
        "app.search-applications", "app.sort", "app.total-space",
        "app.uninstall", "cache.empty-description", "cache.empty-title", "cache.filter-all",
        "cache.filter-check", "cache.filter-safe", "cache.limited-coverage", "cache.no-matching",
        "cache.no-matching-description", "cache.review-selected", "cache.row-description",
        "cache.safety-filter", "cache.scan", "cache.select-safe", "cache.sort",
        "cache.sort-largest", "cache.sort-name", "cache.summary", "cache.title",
        "cleanup.clear-selection", "cleanup.confirm-sensitive", "cleanup.confirm-trash",
        "cleanup.history-empty", "cleanup.history-empty-description", "cleanup.move-selected-trash",
        "cleanup.move-trash", "cleanup.moved-count", "cleanup.moving", "cleanup.review",
        "cleanup.review-description", "cleanup.select-all", "cleanup.selected-summary", "cleanup.summary.failed",
        "cleanup.summary.partial", "cleanup.summary.success", "cleanup.verified-space",
        "common.application-name", "common.category", "common.data", "common.item-count",
        "common.items", "common.name",
        "common.plugin", "common.related", "common.reveal-finder", "common.search-current",
        "common.skill", "common.source", "confidence.high", "confidence.low", "confidence.medium",
        "error.quit-before-cache-cleanup", "error.quit-before-uninstall", "error.reset-unavailable", "overview.analyze-mac",
        "overview.analyzed-categories-chart", "overview.analyzed-categories-description",
        "overview.analyzed-categories-empty", "overview.analyzed-locally", "overview.disk-available",
        "overview.disk-capacity-chart", "overview.disk-capacity-unavailable-description",
        "overview.disk-total", "overview.disk-used", "overview.internal-disk-used", "overview.limited-coverage",
        "overview.limited-coverage-description", "overview.no-recommendations", "overview.review-cleanup",
        "overview.quick-actions", "overview.recent-cleanup", "overview.recent-added",
        "overview.recent-changes-summary", "overview.recent-grown", "overview.recent-released",
        "overview.recent-safe-to-clean", "overview.inaccessible-folder-count", "overview.rescan",
        "overview.review-safe-cleanup", "overview.safe-recommendations", "overview.space-details",
        "overview.start-scan", "overview.status-attention", "overview.status-critical",
        "overview.status-healthy", "overview.status-unknown", "overview.storage-status", "overview.storage-glance",
        "overview.top-opportunities", "overview.view-applications", "overview.view-history",
        "overview.view-installers", "overview.view-largest-items", "overview.view-recent-changes",
        "overview.works-locally", "plugins.diagnostic-empty-skill", "plugins.diagnostic-generic",
        "plugins.diagnostic-invalid-manifest", "plugins.diagnostic-missing-manifest",
        "plugins.diagnostic-path-inaccessible",
        "nav.application-caches", "scan.cancelled", "scan.completed", "scan.indexing", "scan.quick-inventory", "scan.ready",
        "scan.targeted-analysis", "settings.appearance", "settings.presentation-mode",
        "settings.presentation-window", "settings.presentation-dynamic-island",
        "settings.presentation-window-description", "settings.presentation-dynamic-island-description",
        "dynamic-island.title", "dynamic-island.expand", "dynamic-island.collapse",
        "dynamic-island.no-data", "dynamic-island.no-data-description", "dynamic-island.show-window",
        "settings.diagnostics", "settings.diagnostics-description",
        "settings.disk-access", "settings.disk-access-description", "settings.export-diagnostics",
        "settings.open-disk-access", "settings.privacy", "settings.privacy-description",
        "skill.scope.plugin", "skill.scope.shared", "skill.scope.system", "skill.status.parent-managed",
        "skill.status.read-only", "skill.status.standalone", "storage.all-analyzed",
        "storage.analyzed-categories", "storage.available", "storage.categories",
        "storage.internal-disk", "storage.largest",
        "storage.largest-items", "storage.no-matching", "storage.no-matching-description",
        "storage.old-items", "storage.older-180", "storage.other-analyzed",
        "storage.review-safe-cleanup", "storage.total-capacity", "storage.unattributed",
        "storage.unattributed-description", "storage.used", "storage.used-of", "storage.visible-items",
        "storage.changes.recent", "storage.changes.range", "storage.changes.24-hours",
        "storage.changes.7-days", "storage.changes.30-days", "storage.changes.all",
        "storage.changes.added", "storage.changes.grown", "storage.changes.deleted",
        "storage.changes.released", "storage.changes.disk-delta", "storage.changes.item",
        "storage.changes.type", "storage.changes.time", "storage.changes.size",
        "storage.changes.safe-only", "storage.changes.safety",
        "storage.changes.waiting-baseline", "storage.changes.empty",
        "storage.changes.empty-description", "storage.changes.coverage-gap",
        "cleanup.outcome.failed", "cleanup.outcome.moved",
        "cleanup.outcome.skipped-changed", "cleanup.outcome.skipped-protected",
        "cleanup.reason.changed-identity", "cleanup.reason.missing-source",
        "cleanup.reason.move-failed", "cleanup.reason.permission-denied",
        "cleanup.reason.protected-path", "cleanup.source-path",
        "explanation.application-bundle", "explanation.application-cache", "explanation.application-name-match",
        "explanation.claude-cache", "explanation.claude-conversation", "explanation.claude-logs",
        "explanation.claude-settings", "explanation.codex-cache", "explanation.codex-configuration",
        "explanation.codex-conversation", "explanation.codex-logs", "explanation.exact-bundle-match",
        "explanation.found-under", "explanation.gradle-cache", "explanation.homebrew-cache",
        "explanation.installer-for-installed-application",
        "explanation.stale-diagnostic",
        "explanation.npm-cache", "explanation.pip-cache", "explanation.recognized-root",
        "explanation.simulator-data", "explanation.xcode-archives", "explanation.xcode-build",
        "cleanup.message.changed", "cleanup.message.moved", "cleanup.message.outside-volume",
        "cleanup.message.refusing-broad", "cleanup.message.refusing-system"
    ]

    private static let resourceBundle: Bundle = {
        guard let appResources = Bundle.main.resourceURL,
              let entries = try? FileManager.default.contentsOfDirectory(
                at: appResources,
                includingPropertiesForKeys: [.isDirectoryKey]
              ) else {
            return .module
        }
        let stagedCandidates = entries.filter {
            $0.pathExtension == "bundle" && $0.lastPathComponent.hasPrefix("SpacePilot_")
        }
        if stagedCandidates.count == 1,
           let stagedBundle = Bundle(url: stagedCandidates[0]) {
            return stagedBundle
        }
        return .module
    }()

    static var availableLocalizations: [String] {
        resourceBundle.localizations.map { identifier in
            canonicalLocalization(identifier)
        }
    }

    static func negotiatedLocalization(preferredLanguages: [String]? = nil) -> String {
        let supported = resourceBundle.localizations
        let preferences = preferredLanguages ?? Locale.preferredLanguages
        let selected = Bundle.preferredLocalizations(
            from: supported,
            forPreferences: preferences
        ).first ?? "en"
        return canonicalLocalization(selected)
    }

    private static func canonicalLocalization(_ identifier: String) -> String {
        identifier.caseInsensitiveCompare("zh-Hans") == .orderedSame ? "zh-Hans" : identifier
    }

    private static func value(
        _ key: String,
        default defaultValue: String,
        locale: Locale?
    ) -> String {
        let localization = locale.map {
            negotiatedLocalization(preferredLanguages: [$0.identifier])
        } ?? negotiatedLocalization()
        guard let path = resourceBundle.path(
            forResource: localization.lowercased(),
            ofType: "lproj"
        ),
              let bundle = Bundle(path: path) else {
            return defaultValue
        }
        return bundle.localizedString(forKey: key, value: defaultValue, table: nil)
    }

    private static func format(
        _ key: String,
        default defaultValue: String,
        locale: Locale?,
        _ arguments: CVarArg...
    ) -> String {
        String(format: value(key, default: defaultValue, locale: locale), locale: locale ?? .current, arguments: arguments)
    }

    static func overview(locale: Locale? = nil) -> String {
        value("nav.overview", default: "Overview", locale: locale)
    }

    static func storage(locale: Locale? = nil) -> String {
        value("nav.storage", default: "Storage", locale: locale)
    }

    static func applications(locale: Locale? = nil) -> String {
        value("nav.applications", default: "Applications", locale: locale)
    }

    static func applicationCaches(locale: Locale? = nil) -> String {
        value("nav.application-caches", default: "Cleanup Center", locale: locale)
    }

    static func developerAI(locale: Locale? = nil) -> String {
        value("nav.developer-ai", default: "Developer & AI", locale: locale)
    }

    static func cleanupHistory(locale: Locale? = nil) -> String {
        value("nav.cleanup-history", default: "Cleanup History", locale: locale)
    }

    static func scan(locale: Locale? = nil) -> String {
        value("common.scan", default: "Scan", locale: locale)
    }

    static func cancel(locale: Locale? = nil) -> String {
        value("common.cancel", default: "Cancel", locale: locale)
    }

    static func space(locale: Locale? = nil) -> String {
        value("common.space", default: "Space", locale: locale)
    }

    static func version(locale: Locale? = nil) -> String {
        value("common.version", default: "Version", locale: locale)
    }

    static func location(locale: Locale? = nil) -> String {
        value("common.location", default: "Location", locale: locale)
    }

    static func risk(locale: Locale? = nil) -> String {
        value("common.risk", default: "Risk", locale: locale)
    }

    static func skills(locale: Locale? = nil) -> String {
        value("common.skills", default: "Skills", locale: locale)
    }

    static func management(locale: Locale? = nil) -> String {
        value("common.management", default: "Management", locale: locale)
    }

    static func preparingSummary(locale: Locale? = nil) -> String {
        value("state.preparing-summary", default: "Preparing summary…", locale: locale)
    }

    static func noData(locale: Locale? = nil) -> String {
        value("state.no-data", default: "Run a scan to see local results.", locale: locale)
    }

    static func plugins(locale: Locale? = nil) -> String {
        value("plugins.title", default: "Plugins", locale: locale)
    }

    static func noPluginsInstalled(locale: Locale? = nil) -> String {
        value("plugins.empty", default: "No Plugins installed", locale: locale)
    }

    static func pluginDiscoveryFailed(locale: Locale? = nil) -> String {
        value("plugins.discovery-failed", default: "Plugin discovery failed", locale: locale)
    }

    static func officialHandoff(locale: Locale? = nil) -> String {
        value("plugins.official-handoff", default: "Official handoff", locale: locale)
    }

    static func riskSafe(locale: Locale? = nil) -> String {
        value("risk.safe", default: "Safe to clean", locale: locale)
    }

    static func riskRebuildable(locale: Locale? = nil) -> String {
        value("risk.rebuildable", default: "Rebuildable", locale: locale)
    }

    static func riskSensitive(locale: Locale? = nil) -> String {
        value("risk.sensitive", default: "Sensitive", locale: locale)
    }

    static func riskManaged(locale: Locale? = nil) -> String {
        value("risk.managed", default: "Provider managed", locale: locale)
    }

    static func categoryApplication(locale: Locale? = nil) -> String {
        value("category.application", default: "Application Data", locale: locale)
    }

    static func categoryInstaller(locale: Locale? = nil) -> String {
        value("category.installer", default: "Installers", locale: locale)
    }

    static func categoryPersonal(locale: Locale? = nil) -> String {
        value("category.personal", default: "Personal Files", locale: locale)
    }

    static func categoryDeveloper(locale: Locale? = nil) -> String {
        value("category.developer", default: "Developer Files", locale: locale)
    }

    static func categoryAIData(locale: Locale? = nil) -> String {
        value("category.ai-data", default: "AI Data", locale: locale)
    }

    static func categoryCache(locale: Locale? = nil) -> String {
        value("category.cache", default: "Caches", locale: locale)
    }

    static func categoryLog(locale: Locale? = nil) -> String {
        value("category.log", default: "Logs", locale: locale)
    }

    static func categoryConversation(locale: Locale? = nil) -> String {
        value("category.conversation", default: "Conversations", locale: locale)
    }

    static func categoryModel(locale: Locale? = nil) -> String {
        value("category.model", default: "Models", locale: locale)
    }

    static func categoryPlugin(locale: Locale? = nil) -> String {
        value("category.plugin", default: "Plugins", locale: locale)
    }

    static func categorySkill(locale: Locale? = nil) -> String {
        value("category.skill", default: "Skills", locale: locale)
    }

    static func categorySystem(locale: Locale? = nil) -> String {
        value("category.system", default: "System", locale: locale)
    }

    static func categoryUnclassified(locale: Locale? = nil) -> String {
        value("category.unclassified", default: "Unclassified", locale: locale)
    }

    static func title(for destination: NavigationDestination, locale: Locale? = nil) -> String {
        switch destination {
        case .overview: overview(locale: locale)
        case .applicationCaches: applicationCaches(locale: locale)
        case .storage: storage(locale: locale)
        case .applications: applications(locale: locale)
        case .developerAI: developerAI(locale: locale)
        case .history: cleanupHistory(locale: locale)
        }
    }

    static func title(for tab: AIApplicationTab, locale: Locale? = nil) -> String {
        switch tab {
        case .overview: overview(locale: locale)
        case .dataStorage: value("common.data", default: "Data & Storage", locale: locale)
        case .plugins: plugins(locale: locale)
        case .skills: skills(locale: locale)
        }
    }

    static func name(for category: ItemCategory, locale: Locale? = nil) -> String {
        switch category {
        case .application: categoryApplication(locale: locale)
        case .installer: categoryInstaller(locale: locale)
        case .personal: categoryPersonal(locale: locale)
        case .developer: categoryDeveloper(locale: locale)
        case .aiData: categoryAIData(locale: locale)
        case .cache: categoryCache(locale: locale)
        case .log: categoryLog(locale: locale)
        case .conversation: categoryConversation(locale: locale)
        case .model: categoryModel(locale: locale)
        case .plugin: categoryPlugin(locale: locale)
        case .skill: categorySkill(locale: locale)
        case .system: categorySystem(locale: locale)
        case .unclassified: categoryUnclassified(locale: locale)
        }
    }

    static func name(for risk: RiskLevel, locale: Locale? = nil) -> String {
        switch risk {
        case .safe: riskSafe(locale: locale)
        case .rebuildable: riskRebuildable(locale: locale)
        case .sensitive: riskSensitive(locale: locale)
        case .managed: riskManaged(locale: locale)
        }
    }

    static func name(for ownership: AssociationOwnership, locale: Locale? = nil) -> String {
        switch ownership {
        case .owned:
            value("app.ownership.owned", default: "Application-owned", locale: locale)
        case .shared:
            value("app.ownership.shared", default: "Shared component", locale: locale)
        case .possible:
            value("app.ownership.possible", default: "Possible association", locale: locale)
        }
    }

    static func name(for scope: SkillScope, locale: Locale? = nil) -> String {
        switch scope {
        case .sharedAgents: value("skill.scope.shared", default: "Shared", locale: locale)
        case .agentSpecific(let agent): agent
        case .pluginProvided: value("skill.scope.plugin", default: "Plugin", locale: locale)
        case .systemManaged: value("skill.scope.system", default: "System", locale: locale)
        }
    }

    static func scopeDetailLabel(_ detail: AIAssetScopeDetail, locale: Locale? = nil) -> String {
        switch detail {
        case .global: text(.aiGroupGlobal, locale: locale)
        case .project(let project): text(.aiGroupProject, locale: locale) + " · " + project.displayName
        case .bundled: text(.aiGroupBundled, locale: locale)
        case .system: text(.aiGroupSystem, locale: locale)
        case .unattributed: text(.aiGroupUnknown, locale: locale)
        }
    }

    static func name(for status: SkillManagementStatus, locale: Locale? = nil) -> String {
        switch status {
        case .standalone: value("skill.status.standalone", default: "Standalone", locale: locale)
        case .parentManaged: value("skill.status.parent-managed", default: "Plugin managed", locale: locale)
        case .systemReadOnly: value("skill.status.read-only", default: "Read only", locale: locale)
        }
    }

    static func name(for failure: AIToolCoverageFailure, locale: Locale? = nil) -> String {
        switch failure {
        case .permissionDenied: value("ai.coverage.permission-denied", default: "Permission denied", locale: locale)
        case .timeout: value("ai.coverage.timeout", default: "Timed out", locale: locale)
        case .outputTruncated: value("ai.coverage.output-truncated", default: "Output truncated", locale: locale)
        case .invalidOutput: value("ai.coverage.invalid-output", default: "Invalid output", locale: locale)
        case .unavailable: value("ai.coverage.unavailable", default: "Unavailable", locale: locale)
        }
    }

    static func name(for source: VersionEvidenceSource, locale: Locale? = nil) -> String {
        switch source {
        case .applicationBundle: value("ai.update.evidence.application", default: "Application bundle", locale: locale)
        case .cliProbe: value("ai.update.evidence.cli", default: "CLI probe", locale: locale)
        case .packageReceipt: value("ai.update.evidence.package", default: "Package receipt", locale: locale)
        case .pluginManifest: value("ai.update.evidence.plugin", default: "Plugin manifest", locale: locale)
        case .skillManifest: value("ai.update.evidence.skill", default: "Skill manifest", locale: locale)
        }
    }

    static func name(for issue: ApprovedProjectRootIssue, locale: Locale? = nil) -> String {
        switch issue {
        case .invalidPayload: value("ai.project.issue.invalid-payload", default: "Project approval settings could not be read.", locale: locale)
        case .tamperedIdentity: value("ai.project.issue.tampered", default: "A project approval entry was ignored because its identity did not match its path.", locale: locale)
        case .missingPath: value("ai.project.issue.missing", default: "An approved project folder no longer exists.", locale: locale)
        case .notDirectory: value("ai.project.issue.not-directory", default: "The selected project path is not a folder.", locale: locale)
        case .unreadableDirectory: value("ai.project.issue.unreadable", default: "A project folder cannot be read.", locale: locale)
        case .filesystemRootRejected: value("ai.project.issue.root-rejected", default: "The filesystem root cannot be approved as a project.", locale: locale)
        case .homeDirectoryRejected: value("ai.project.issue.home-rejected", default: "Choose a project folder, not your home folder.", locale: locale)
        case .duplicateRoot: value("ai.project.issue.duplicate", default: "That project folder is already approved.", locale: locale)
        case .symlinkAliasDuplicate: value("ai.project.issue.symlink-duplicate", default: "That folder points to an already approved project.", locale: locale)
        case .overlappingRoot: value("ai.project.issue.overlap", default: "Parent and child project folders cannot both be approved.", locale: locale)
        }
    }

    static func name(for issue: ProjectAIAssetScanIssue, locale: Locale? = nil) -> String {
        switch issue {
        case .invalidDescriptor: value("ai.project.issue.invalid-descriptor", default: "A fixed project asset path was rejected.", locale: locale)
        case .descriptorEscapesProjectRoot: value("ai.project.issue.descriptor-escape", default: "A project asset path escaped the approved folder.", locale: locale)
        case .pluginChildEscapesProjectRoot: value("ai.project.issue.plugin-child-escape", default: "A plugin folder escaped the approved project.", locale: locale)
        case .projectRootMissing: value("ai.project.issue.missing", default: "An approved project folder no longer exists.", locale: locale)
        case .projectRootNotDirectory: value("ai.project.issue.not-directory", default: "The selected project path is not a folder.", locale: locale)
        case .projectRootUnreadable: value("ai.project.issue.unreadable", default: "A project folder cannot be read.", locale: locale)
        case .noSupportedAssets: value("ai.project.issue.no-supported-assets", default: "No supported project asset locations are defined.", locale: locale)
        }
    }

    static func name(for owner: AIToolOwner, locale: Locale? = nil) -> String {
        switch owner {
        case .shared: value("ai.owner.shared", default: "Shared", locale: locale)
        case .tool(let definitionID): definitionID
        }
    }

    static func name(for evidence: AssociationEvidence, locale: Locale? = nil) -> String {
        switch evidence {
        case .exactBundleIdentifier: value("app.evidence.bundle-id", default: "Bundle identifier", locale: locale)
        case .exactContainerIdentifier: value("app.evidence.container-id", default: "Container identifier", locale: locale)
        case .knownRule: value("app.evidence.known-rule", default: "Known application rule", locale: locale)
        case .signedHelperRelationship: value("app.evidence.signed-helper", default: "Signed helper", locale: locale)
        case .vendorAndNameMatch: value("app.evidence.name", default: "Application name", locale: locale)
        }
    }

    static func name(for confidence: AssociationConfidence, locale: Locale? = nil) -> String {
        switch confidence {
        case .low: value("confidence.low", default: "Low", locale: locale)
        case .medium: value("confidence.medium", default: "Medium", locale: locale)
        case .high: value("confidence.high", default: "High", locale: locale)
        }
    }

    static func association(_ evidence: AssociationEvidence, confidence: AssociationConfidence, locale: Locale? = nil) -> String {
        format(
            "app.association-confidence",
            default: "%@ · %@ confidence",
            locale: locale,
            name(for: evidence, locale: locale),
            name(for: confidence, locale: locale)
        )
    }

    static func name(for summary: CleanupSummary, locale: Locale? = nil) -> String {
        switch summary {
        case .success: value("cleanup.summary.success", default: "Completed", locale: locale)
        case .partialFailure: value("cleanup.summary.partial", default: "Partially completed", locale: locale)
        case .failed: value("cleanup.summary.failed", default: "Not completed", locale: locale)
        }
    }

    static func name(for status: CleanupOutcomeStatus, locale: Locale? = nil) -> String {
        switch status {
        case .movedToTrash: value("cleanup.outcome.moved", default: "Moved to Trash", locale: locale)
        case .skippedChanged: value("cleanup.outcome.skipped-changed", default: "Skipped: changed", locale: locale)
        case .skippedProtected: value("cleanup.outcome.skipped-protected", default: "Skipped: protected", locale: locale)
        case .failed: value("cleanup.outcome.failed", default: "Failed", locale: locale)
        }
    }

    static func scanStatus(for stage: ScanStage?, locale: Locale? = nil) -> String {
        guard let stage else { return value("scan.ready", default: "Ready to scan", locale: locale) }
        return switch stage {
        case .quickInventory: value("scan.quick-inventory", default: "Scanning applications…", locale: locale)
        case .targetedAnalysis: value("scan.targeted-analysis", default: "Analyzing storage and AI data…", locale: locale)
        case .indexing: value("scan.indexing", default: "Saving local metadata index…", locale: locale)
        case .completed: value("scan.completed", default: "Scan complete", locale: locale)
        }
    }

    static func text(_ copy: Copy, locale: Locale? = nil) -> String {
        value(copy.key, default: copy.english, locale: locale)
    }

    static func manageIn(_ application: String, locale: Locale? = nil) -> String {
        format("ai.manage-in", default: "Manage in %@", locale: locale, application)
    }

    /// Summarises duplicate storage: how many Skills are stored more than once,
    /// and how much would be freed by keeping one copy of each.
    static func duplicateSummary(entities: Int, reclaimable: String, locale: Locale? = nil) -> String {
        format("ai.duplicate.summary", default: "%@ items · %@ reclaimable",
               locale: locale, entities.formatted(), reclaimable)
    }

    /// How many physical copies of one Skill exist.
    static func duplicateCopies(_ count: Int, locale: Locale? = nil) -> String {
        format("ai.duplicate.copies", default: "stored %@ times", locale: locale, count.formatted())
    }

    /// Suffix for a truncated list, e.g. "A · B · C +2".
    static func andMore(_ count: Int, locale: Locale? = nil) -> String {
        format("ai.list.and-more", default: " +%@", locale: locale, count.formatted())
    }

    static func skillsVisible(to application: String, locale: Locale? = nil) -> String {
        format("ai.skills-visible", default: "Skills visible to %@", locale: locale, application)
    }

    /// Segment title for the skills this Agent owns by itself.
    static func aiSkillsScopeAgent(_ count: Int, locale: Locale? = nil) -> String {
        format("ai.skills.scope-agent", default: "This Agent (%@)", locale: locale, count.formatted())
    }

    /// Segment title for shared skills that are visible to this Agent but owned
    /// by no single tool.
    static func aiSkillsScopeGlobal(_ count: Int, locale: Locale? = nil) -> String {
        format("ai.skills.scope-global", default: "Global (%@)", locale: locale, count.formatted())
    }

    static func reviewCleanup(_ space: String, locale: Locale? = nil) -> String {
        format("overview.review-cleanup", default: "Review %@ Cleanup", locale: locale, space)
    }

    static func recentSafeToClean(_ space: String, locale: Locale? = nil) -> String {
        format(
            "overview.recent-safe-to-clean",
            default: "%@ from recent changes is safe to clean",
            locale: locale,
            space
        )
    }

    static func inaccessibleFolderCount(_ count: Int, locale: Locale? = nil) -> String {
        format(
            "overview.inaccessible-folder-count",
            default: "%lld inaccessible folders",
            locale: locale,
            Int64(count)
        )
    }

    static func itemCount(_ count: Int, locale: Locale? = nil) -> String {
        format("common.item-count", default: "%lld items", locale: locale, Int64(count))
    }

    static func selectedItems(_ count: Int, space: String, locale: Locale? = nil) -> String {
        format(
            "cleanup.selected-summary",
            default: "%lld selected · %@",
            locale: locale,
            Int64(count),
            space
        )
    }

    static func developerToolName(
        relativePath: String?,
        fallback: String,
        locale: Locale? = nil
    ) -> String {
        guard let relativePath else { return explanation(fallback, locale: locale) }
        if relativePath == "Library/Developer/Xcode/DerivedData" {
            return value(
                "developer-tools.xcode-derived-data",
                default: "Xcode Derived Data",
                locale: locale
            )
        }
        if relativePath.contains("DeviceSupport") {
            let platform = relativePath
                .split(separator: "/").last.map(String.init)?
                .replacingOccurrences(of: " DeviceSupport", with: "") ?? "Xcode"
            return format(
                "developer-tools.device-support-name",
                default: "Xcode %@ Device Support",
                locale: locale,
                platform
            )
        }
        let brands: [(String, String)] = [
            ("Xcode", "Xcode"), ("Homebrew", "Homebrew"),
            (".npm", "npm"), ("pnpm", "pnpm"), ("Yarn", "Yarn"),
            ("yarn", "Yarn"), (".gradle", "Gradle"), (".m2", "Maven"),
            ("pip", "pip"), ("playwright", "Playwright"),
            ("puppeteer", "Puppeteer"), ("CocoaPods", "CocoaPods"),
            ("cocoapods", "CocoaPods"), ("swiftpm", "Swift Package Manager"),
            (".cargo", "Cargo"), ("go-build", "Go"), ("go/pkg", "Go modules"),
            ("deno", "Deno"), (".bun", "Bun")
        ]
        let brand = brands.first { relativePath.localizedCaseInsensitiveContains($0.0) }?.1
        guard let brand else { return explanation(fallback, locale: locale) }
        return format(
            "developer-tools.cache-name",
            default: "%@ Cache",
            locale: locale,
            brand
        )
    }

    static func developerSimulatorRuntimeName(
        platform: String,
        version: String,
        locale: Locale? = nil
    ) -> String {
        format(
            "developer-tools.simulator-runtime-name",
            default: "%@ %@ Runtime",
            locale: locale,
            platform,
            version
        )
    }

    static func developerSimulatorBuild(_ build: String, locale: Locale? = nil) -> String {
        format(
            "developer-tools.simulator-build",
            default: "Build %@",
            locale: locale,
            build
        )
    }

    static func developerSimulatorLastUsed(_ relative: String, locale: Locale? = nil) -> String {
        format(
            "developer-tools.simulator-last-used",
            default: "Last used %@",
            locale: locale,
            relative
        )
    }

    static func developerSimulatorState(_ state: String, locale: Locale? = nil) -> String {
        switch state.lowercased() {
        case "booted":
            return value(
                "developer-tools.simulator-state-booted",
                default: "Booted",
                locale: locale
            )
        case "shutdown":
            return value(
                "developer-tools.simulator-state-shutdown",
                default: "Shut down",
                locale: locale
            )
        case "ready":
            return value(
                "developer-tools.simulator-state-ready",
                default: "Ready",
                locale: locale
            )
        default:
            return state
        }
    }

    static func cacheSummary(_ count: Int, space: String, locale: Locale? = nil) -> String {
        format("cache.summary", default: "%lld apps · %@ of cache", locale: locale, Int64(count), space)
    }

    static func cacheFilterAll(_ count: Int, locale: Locale? = nil) -> String {
        format("cache.filter-all", default: "All %lld", locale: locale, Int64(count))
    }

    static func cacheFilterSafe(_ count: Int, locale: Locale? = nil) -> String {
        format("cache.filter-safe", default: "Safe %lld", locale: locale, Int64(count))
    }

    static func cacheFilterCheck(_ count: Int, locale: Locale? = nil) -> String {
        format("cache.filter-check", default: "Check First %lld", locale: locale, Int64(count))
    }

    static func cacheRowDescription(_ count: Int, locale: Locale? = nil) -> String {
        format("cache.row-description", default: "%lld recognized cache locations", locale: locale, Int64(count))
    }

    static func visibleItems(_ count: Int, locale: Locale? = nil) -> String {
        format("storage.visible-items", default: "%lld visible items", locale: locale, Int64(count))
    }

    static func usedSpace(_ used: String, total: String, locale: Locale? = nil) -> String {
        format("storage.used-of", default: "%@ of %@", locale: locale, used, total)
    }

    static func quitBeforeUninstall(_ application: String, locale: Locale? = nil) -> String {
        format("error.quit-before-uninstall", default: "Quit %@ before uninstalling it.", locale: locale, application)
    }

    static func quitBeforeCacheCleanup(_ applications: String, locale: Locale? = nil) -> String {
        format(
            "error.quit-before-cache-cleanup",
            default: "Quit %@ before cleaning its cache.",
            locale: locale,
            applications
        )
    }

    static func resetUnavailable(_ application: String, locale: Locale? = nil) -> String {
        format("error.reset-unavailable", default: "No high-confidence settings or caches are available to reset for %@.", locale: locale, application)
    }

    static func movedCount(_ count: Int, locale: Locale? = nil) -> String {
        format("cleanup.moved-count", default: "%lld moved", locale: locale, Int64(count))
    }

    static func verifiedSpace(_ space: String, locale: Locale? = nil) -> String {
        format("cleanup.verified-space", default: "Moved to Trash · %@", locale: locale, space)
    }

    static func cleanupSourcePath(locale: Locale? = nil) -> String {
        value("cleanup.source-path", default: "Source path", locale: locale)
    }

    static func explanation(_ source: String, locale: Locale? = nil) -> String {
        let exact: [String: (String, String)] = [
            "Application bundle": ("explanation.application-bundle", "Application bundle"),
            "Application cache that can be regenerated": ("explanation.application-cache", "Application cache that can be regenerated"),
            "Application name match in a known service directory": ("explanation.application-name-match", "Application name match in a known service directory"),
            "Claude project conversation data": ("explanation.claude-conversation", "Claude project conversation data"),
            "Claude diagnostic logs": ("explanation.claude-logs", "Claude diagnostic logs"),
            "Claude rebuildable cache": ("explanation.claude-cache", "Claude rebuildable cache"),
            "Claude settings": ("explanation.claude-settings", "Claude settings"),
            "Codex conversation history": ("explanation.codex-conversation", "Codex conversation history"),
            "Codex diagnostic logs": ("explanation.codex-logs", "Codex diagnostic logs"),
            "Codex rebuildable cache": ("explanation.codex-cache", "Codex rebuildable cache"),
            "Codex configuration": ("explanation.codex-configuration", "Codex configuration"),
            "Diagnostic log or crash report older than 30 days": ("explanation.stale-diagnostic", "Diagnostic log or crash report older than 30 days"),
            "Xcode build products and indexes": ("explanation.xcode-build", "Xcode build products and indexes"),
            "Xcode release archives": ("explanation.xcode-archives", "Xcode release archives"),
            "Simulator runtimes and device data": ("explanation.simulator-data", "Simulator runtimes and device data"),
            "npm download cache": ("explanation.npm-cache", "npm download cache"),
            "Gradle dependency cache": ("explanation.gradle-cache", "Gradle dependency cache"),
            "Homebrew download cache": ("explanation.homebrew-cache", "Homebrew download cache"),
            "Python pip download cache": ("explanation.pip-cache", "Python pip download cache")
        ]
        if let translation = exact[source] {
            return value(translation.0, default: translation.1, locale: locale)
        }
        if source.hasPrefix("Found under ") {
            return format("explanation.found-under", default: "Found under %@", locale: locale, String(source.dropFirst(12)))
        }
        if source.hasPrefix("Exact bundle identifier match: ") {
            return format("explanation.exact-bundle-match", default: "Exact bundle identifier match: %@", locale: locale, String(source.dropFirst(31)))
        }
        let installerPrefix = "Installer for installed application: "
        if source.hasPrefix(installerPrefix) {
            return format(
                "explanation.installer-for-installed-application",
                default: "Installer for installed application: %@",
                locale: locale,
                String(source.dropFirst(installerPrefix.count))
            )
        }
        let recognizedPrefix = "Recognized "
        let recognizedSuffix = " data root; contents were not indexed"
        if source.hasPrefix(recognizedPrefix), source.hasSuffix(recognizedSuffix) {
            let name = source.dropFirst(recognizedPrefix.count).dropLast(recognizedSuffix.count)
            return format("explanation.recognized-root", default: "Recognized %@ data root; contents were not indexed", locale: locale, String(name))
        }
        return source
    }

    static func cleanupOutcomeMessage(
        _ message: String,
        status: CleanupOutcomeStatus,
        locale: Locale? = nil
    ) -> String {
        if status == .movedToTrash, message == "Moved to Trash" {
            return value("cleanup.message.moved", default: "Moved to Trash", locale: locale)
        }
        if status == .skippedChanged, message == "File changed after the scan and was not moved" {
            return value(
                "cleanup.message.changed",
                default: "File changed after the scan and was not moved",
                locale: locale
            )
        }
        guard status == .skippedProtected else { return message }
        let knownPrefixes: [(prefix: String, key: String, fallback: String)] = [
            ("Refusing broad path: ", "cleanup.message.refusing-broad", "Refusing broad path: %@"),
            ("Refusing protected system path: ", "cleanup.message.refusing-system", "Refusing protected system path: %@"),
            ("Path is outside the allowed internal volume: ", "cleanup.message.outside-volume", "Path is outside the allowed internal volume: %@")
        ]
        for known in knownPrefixes where message.hasPrefix(known.prefix) {
            return format(
                known.key,
                default: known.fallback,
                locale: locale,
                String(message.dropFirst(known.prefix.count))
            )
        }
        return message
    }

    static func cleanupOutcomeMessage(
        _ outcome: CleanupOutcome,
        locale: Locale? = nil
    ) -> String {
        guard let reason = outcome.reason else {
            return cleanupOutcomeMessage(outcome.message, status: outcome.status, locale: locale)
        }
        return switch reason {
        case .moved:
            value("cleanup.message.moved", default: "Moved to Trash", locale: locale)
        case .changedIdentity:
            value(
                "cleanup.reason.changed-identity",
                default: "The item changed after the scan and was not moved.",
                locale: locale
            )
        case .missingSource:
            value(
                "cleanup.reason.missing-source",
                default: "The item no longer exists at the source path.",
                locale: locale
            )
        case .protectedPath:
            value(
                "cleanup.reason.protected-path",
                default: "The source path is protected and was not moved.",
                locale: locale
            )
        case .permissionDenied:
            value(
                "cleanup.reason.permission-denied",
                default: "Permission was denied while moving the item to Trash.",
                locale: locale
            )
        case .moveFailed:
            value(
                "cleanup.reason.move-failed",
                default: "The item could not be moved to Trash.",
                locale: locale
            )
        }
    }
}
