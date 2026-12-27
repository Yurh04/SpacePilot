import Foundation
import XCTest
@testable import SpacePilotCore

final class ApplicationDetailAnalyzerTests: XCTestCase {
    func testAppDataBreakdownMatchesOnlyMainContainerAndPreservesSensitiveRisk() async throws {
        let bundle = AppDataProfile.weChat.rawValue
        let root = "Library/Containers/" + bundle
        let home = try TemporaryTree(files: [
            root + "/Data/Documents/xwechat_files/account/msg/video/clip": 16384,
            root + "/Data/Documents/xwechat_files/account/db_storage/db": 8192,
            "Library/Caches/" + bundle + "/outside": 32768
        ])
        let built = try TestAppBuilder.make(name: "Renamed", bundleID: bundle, version: "4", executableBytes: 16)
        let app = ApplicationRecord(name: "Renamed", bundleIdentifier: bundle, version: "4",
                                    url: built.appURL, executableURL: nil, allocatedSize: 16)
        let identity = ApplicationIdentity(applicationID: app.id, mainBundleIdentifier: bundle,
                                           componentBundleIdentifiers: [], teamIdentifier: nil, applicationGroups: [])
        let analyzer = ApplicationDetailAnalyzer(
            identityReader: FixedApplicationIdentityReader(identity: identity),
            spotlightFinder: SpotlightApplicationCandidateFinder(query: FixedSpotlightCandidateQuery(urls: [])),
            volatileFinder: ApplicationVolatileArtifactFinder(temporaryDirectory: home.url.appending(path: "Temporary/T"))
        )
        let index = AppDirectoryIndex()
        let result = try await analyzer.analyze(application: app, homeDirectory: home.url,
                                                containerPolicy: .refresh, appDataIndex: index)
        let report = try XCTUnwrap(result.appDataBreakdown)
        let item = try XCTUnwrap(result.items.first { $0.url.path.hasSuffix(root) })
        XCTAssertEqual(report.total, item.allocatedSize)
        XCTAssertEqual(item.logicalSize, 24576)
        XCTAssertEqual(item.risk, .sensitive)
        XCTAssertNil(report.allocated[.cache])
        XCTAssertGreaterThan(report.allocated[.video] ?? 0, 0)
        XCTAssertGreaterThan(report.allocated[.database] ?? 0, 0)
        XCTAssertFalse(result.items.contains { $0.url.path.contains("/xwechat_files/") })
    }

    func testXcodeDeveloperDataIsIncludedWithoutClaimingSharedSimulatorStorage() async throws {
        let home = try TemporaryTree(files: [
            "Library/Developer/Xcode/iOS DeviceSupport/Device/Symbols/data": 101,
            "Library/Developer/Xcode/DerivedData/Project/Build/App.app/binary": 103,
            "Library/Developer/Xcode/Archives/Release.xcarchive/data": 107,
            "Library/Developer/Xcode/UserData/CodeSnippets/snippet": 109,
            "Library/Developer/CoreSimulator/Devices/data": 211,
            "Library/Developer/OtherTool/data": 223
        ])
        let built = try TestAppBuilder.make(
            name: "Renamed Xcode", bundleID: "com.apple.dt.Xcode",
            version: "26.6", executableBytes: 16
        )
        let application = ApplicationRecord(
            name: "Renamed Xcode", bundleIdentifier: "com.apple.dt.Xcode",
            version: "26.6", url: built.appURL, executableURL: nil,
            allocatedSize: 16
        )
        let identity = ApplicationIdentity(
            applicationID: application.id, mainBundleIdentifier: "com.apple.dt.Xcode",
            componentBundleIdentifiers: [], teamIdentifier: "59GAB85EFG",
            applicationGroups: []
        )
        let analyzer = ApplicationDetailAnalyzer(
            identityReader: FixedApplicationIdentityReader(identity: identity),
            spotlightFinder: SpotlightApplicationCandidateFinder(
                query: FixedSpotlightCandidateQuery(urls: [])
            ),
            volatileFinder: ApplicationVolatileArtifactFinder(
                temporaryDirectory: home.url.appending(path: "Temporary/T")
            )
        )
        let result = try await analyzer.analyze(application: application, homeDirectory: home.url)
        XCTAssertGreaterThan(result.applicationLogicalSize ?? 0, 16)
        XCTAssertEqual(Set(result.items.map { $0.url.lastPathComponent }),
                       ["iOS DeviceSupport", "DerivedData", "Archives", "UserData"])
        XCTAssertEqual(result.items.reduce(Int64(0)) { $0 + $1.logicalSize }, 420)
        let pairs = result.associations.compactMap { association in
            result.items.first { $0.id == association.itemID }.map {
                ApplicationAssociationProjection(association: association, item: $0)
            }
        }
        let projection = ApplicationProjection(
            application: application, totalSize: 0, associations: pairs
        )
        XCTAssertEqual(Set(ApplicationUninstallPlanner().resetItems(for: projection)
            .map { $0.url.lastPathComponent }), ["DerivedData", "iOS DeviceSupport"])
        for item in result.items {
            XCTAssertGreaterThan(item.allocatedSize, 0)
            XCTAssertEqual(item.category, .developer)
            let association = try XCTUnwrap(result.associations.first { $0.itemID == item.id })
            XCTAssertEqual(association.confidence, .high)
            XCTAssertEqual(association.evidence, .knownRule)
            XCTAssertEqual(association.ownership, .owned)
            let risk: RiskLevel = ["Archives", "UserData"].contains(item.url.lastPathComponent)
                ? .sensitive : .rebuildable
            XCTAssertEqual(item.risk, risk)
            XCTAssertEqual(association.risk, risk)
        }
    }

    func testLinksIndexedCodexDataToMatchingChatGPTApplicationAsShared()
        async throws
    {
        let home = try TemporaryTree(files: [:])
        let built = try TestAppBuilder.make(
            name: "ChatGPT",
            bundleID: "com.openai.codex",
            version: "1.0",
            executableBytes: 16
        )
        let application = ApplicationRecord(
            name: "ChatGPT",
            bundleIdentifier: "com.openai.codex",
            version: "1.0",
            url: built.appURL,
            executableURL: nil,
            allocatedSize: 16
        )
        let codexData = ScannedItem(
            url: home.url.appending(path: ".codex/sessions"),
            logicalSize: 2_000,
            allocatedSize: 2_000,
            category: .conversation,
            risk: .sensitive,
            ownerID: UUID(),
            explanation: "Codex conversation history"
        )
        let codex = AIApplicationRecord(
            name: "Codex",
            bundleIdentifier: "com.openai.codex",
            applicationURL: application.url,
            rootURLs: [home.url.appending(path: ".codex")],
            itemIDs: [codexData.id],
            pluginIDs: [],
            skillIDs: [],
            applicationAllocatedSize: 0,
            supportLevel: .deep
        )
        let analyzer = ApplicationDetailAnalyzer(
            spotlightFinder: SpotlightApplicationCandidateFinder(
                query: FixedSpotlightCandidateQuery(urls: [])
            ),
            knowledgeBase: ApplicationAssociationKnowledgeBase(
                schemaVersion: 1,
                contentVersion: "test",
                rules: []
            )
        )

        let result = try await analyzer.analyze(
            application: application,
            homeDirectory: home.url,
            indexedItems: [codexData],
            indexedAIApplications: [codex]
        )

        let association = try XCTUnwrap(result.associations.first {
            $0.itemID == codexData.id
        })
        XCTAssertEqual(association.evidence, .knownRule)
        XCTAssertEqual(association.confidence, .high)
        XCTAssertEqual(association.ownership, .shared)
        XCTAssertEqual(association.risk, .sensitive)
        XCTAssertFalse(result.items.contains { $0.id == codexData.id })
    }

    func testKnowledgeRuleAndProductFamilyDoNotDuplicateTheSamePath()
        async throws
    {
        let home = try TemporaryTree(files: [
            ".claude/settings.json": 31
        ])
        let built = try TestAppBuilder.make(
            name: "Claude",
            bundleID: "com.anthropic.claudefordesktop",
            version: "1.0",
            executableBytes: 16
        )
        let application = ApplicationRecord(
            name: "Claude",
            bundleIdentifier: "com.anthropic.claudefordesktop",
            version: "1.0",
            url: built.appURL,
            executableURL: nil,
            allocatedSize: 16
        )
        let claudeRoot = home.url.appending(
            path: ".claude",
            directoryHint: .isDirectory
        )
        let indexedClaude = ScannedItem(
            url: claudeRoot,
            logicalSize: 31,
            allocatedSize: 31,
            category: .aiData,
            risk: .sensitive,
            explanation: "Claude data"
        )
        let aiApplication = AIApplicationRecord(
            name: "Claude",
            bundleIdentifier: application.bundleIdentifier,
            applicationURL: application.url,
            rootURLs: [claudeRoot],
            itemIDs: [indexedClaude.id],
            pluginIDs: [],
            skillIDs: [],
            applicationAllocatedSize: 0,
            supportLevel: .deep
        )
        let knowledgeBase = ApplicationAssociationKnowledgeBase(
            schemaVersion: 1,
            contentVersion: "test",
            rules: [
                ApplicationAssociationKnowledgeRule(
                    id: "claude.v1",
                    match: ApplicationAssociationKnowledgeMatch(
                        bundleIdentifiers: [
                            "com.anthropic.claudefordesktop"
                        ]
                    ),
                    paths: [
                        ApplicationAssociationPathRule(
                            scope: .homeDirectory,
                            template: ".claude",
                            category: .aiData,
                            risk: .sensitive,
                            confidence: .high,
                            ownership: .shared
                        )
                    ]
                )
            ]
        )
        let analyzer = ApplicationDetailAnalyzer(
            spotlightFinder: SpotlightApplicationCandidateFinder(
                query: FixedSpotlightCandidateQuery(urls: [])
            ),
            knowledgeBase: knowledgeBase
        )

        let result = try await analyzer.analyze(
            application: application,
            homeDirectory: home.url,
            indexedItems: [indexedClaude],
            indexedAIApplications: [aiApplication]
        )
        let itemsByID = Dictionary(
            uniqueKeysWithValues: (result.items + [indexedClaude]).map {
                ($0.id, $0)
            }
        )
        let matchingAssociations = result.associations.filter {
            itemsByID[$0.itemID]?.url.standardizedFileURL
                == claudeRoot.standardizedFileURL
        }

        XCTAssertEqual(matchingAssociations.count, 1)
        XCTAssertEqual(matchingAssociations.first?.evidence, .knownRule)
        XCTAssertEqual(matchingAssociations.first?.ownership, .shared)
    }

    func testUsesSpotlightForDeepCandidateWithoutRescanningApplicationList()
        async throws
    {
        let home = try TemporaryTree(files: [
            "Library/Application Support/Vendor/Nested/com.example.Example/state.db": 73
        ])
        let applications = home.url.appending(
            path: "Applications",
            directoryHint: .isDirectory
        )
        let built = try TestAppBuilder.make(
            in: applications,
            name: "Example",
            bundleID: "com.example.Example",
            version: "1.0",
            executableBytes: 16
        )
        let deepCandidate = home.url.appending(
            path: "Library/Application Support/Vendor/Nested/com.example.Example",
            directoryHint: .isDirectory
        )
        let application = ApplicationRecord(
            name: "Example",
            bundleIdentifier: "com.example.Example",
            version: "1.0",
            url: built.appURL,
            executableURL: built.appURL.appending(path: "Contents/MacOS/Example"),
            allocatedSize: 16
        )
        let analyzer = ApplicationDetailAnalyzer(
            spotlightFinder: SpotlightApplicationCandidateFinder(
                query: FixedSpotlightCandidateQuery(urls: [deepCandidate]),
                includesFuzzyNameMatch: false
            ),
            knowledgeBase: ApplicationAssociationKnowledgeBase(
                schemaVersion: 1,
                contentVersion: "test",
                rules: []
            )
        )

        let result = try await analyzer.analyze(
            application: application,
            homeDirectory: home.url
        )

        let item = try XCTUnwrap(result.items.first {
            $0.url.standardizedFileURL == deepCandidate.standardizedFileURL
        })
        let association = try XCTUnwrap(result.associations.first {
            $0.itemID == item.id
        })
        XCTAssertEqual(association.evidence, .exactBundleIdentifier)
        XCTAssertEqual(association.confidence, .high)
        XCTAssertEqual(association.ownership, .owned)
    }

    func testFuzzySpotlightCandidateIsPossibleAndSensitive() async throws {
        let home = try TemporaryTree(files: [
            "Library/Application Support/Example Legacy/state.db": 31
        ])
        let built = try TestAppBuilder.make(
            name: "Example",
            bundleID: "com.example.Example",
            version: "1.0",
            executableBytes: 16
        )
        let candidate = home.url.appending(
            path: "Library/Application Support/Example Legacy",
            directoryHint: .isDirectory
        )
        let application = ApplicationRecord(
            name: "Example",
            bundleIdentifier: "com.example.Example",
            version: "1.0",
            url: built.appURL,
            executableURL: nil,
            allocatedSize: 16
        )
        let analyzer = ApplicationDetailAnalyzer(
            spotlightFinder: SpotlightApplicationCandidateFinder(
                query: NameOnlySpotlightCandidateQuery(url: candidate)
            ),
            knowledgeBase: ApplicationAssociationKnowledgeBase(
                schemaVersion: 1,
                contentVersion: "test",
                rules: []
            )
        )

        let result = try await analyzer.analyze(
            application: application,
            homeDirectory: home.url
        )
        let item = try XCTUnwrap(result.items.first {
            $0.url.standardizedFileURL == candidate.standardizedFileURL
        })
        let association = try XCTUnwrap(result.associations.first {
            $0.itemID == item.id
        })
        XCTAssertEqual(item.risk, .sensitive)
        XCTAssertEqual(association.confidence, .low)
        XCTAssertEqual(association.ownership, .possible)
    }

    func testKnowledgeParentReplacesNarrowerStandardCandidates() async throws {
        let home = try TemporaryTree(files: [
            "Library/Application Support/Vendor/com.example.Example/state.db": 31
        ])
        let built = try TestAppBuilder.make(
            name: "Example",
            bundleID: "com.example.Example",
            version: "1.0",
            executableBytes: 16
        )
        let application = ApplicationRecord(
            name: "Example",
            bundleIdentifier: "com.example.Example",
            version: "1.0",
            url: built.appURL,
            executableURL: nil,
            allocatedSize: 16
        )
        let knowledgeBase = ApplicationAssociationKnowledgeBase(
            schemaVersion: 1,
            contentVersion: "test",
            rules: [
                ApplicationAssociationKnowledgeRule(
                    id: "vendor.shared-root.v1",
                    match: ApplicationAssociationKnowledgeMatch(
                        bundleIdentifiers: ["com.example.Example"]
                    ),
                    paths: [
                        ApplicationAssociationPathRule(
                            scope: .homeDirectory,
                            template: "Library/Application Support/Vendor",
                            category: .application,
                            risk: .rebuildable,
                            confidence: .medium,
                            ownership: .shared
                        )
                    ]
                )
            ]
        )
        let analyzer = ApplicationDetailAnalyzer(
            spotlightFinder: SpotlightApplicationCandidateFinder(
                query: FixedSpotlightCandidateQuery(urls: [])
            ),
            knowledgeBase: knowledgeBase
        )

        let result = try await analyzer.analyze(
            application: application,
            homeDirectory: home.url
        )
        let expectedRoot = home.url.appending(
            path: "Library/Application Support/Vendor",
            directoryHint: .isDirectory
        ).standardizedFileURL
        let item = try XCTUnwrap(result.items.first {
            $0.url.standardizedFileURL == expectedRoot
        })
        XCTAssertFalse(result.items.contains {
            $0.url.path.hasSuffix("Vendor/com.example.Example")
        })
        let association = try XCTUnwrap(result.associations.first {
            $0.itemID == item.id
        })
        XCTAssertEqual(association.evidence, .knownRule)
        XCTAssertEqual(association.confidence, .medium)
        XCTAssertEqual(association.ownership, .shared)
    }

    func testHigherConfidenceKnowledgeRuleReplacesSameStandardPath()
        async throws
    {
        let home = try TemporaryTree(files: [
            "Library/Application Support/Doubao/state.db": 31
        ])
        let built = try TestAppBuilder.make(
            name: "Doubao",
            bundleID: "com.bot.pc.doubao",
            version: "1.0",
            executableBytes: 16
        )
        let application = ApplicationRecord(
            name: "Doubao",
            bundleIdentifier: "com.bot.pc.doubao",
            version: "1.0",
            url: built.appURL,
            executableURL: nil,
            allocatedSize: 16
        )
        let knowledgeBase = ApplicationAssociationKnowledgeBase(
            schemaVersion: 1,
            contentVersion: "test",
            rules: [
                ApplicationAssociationKnowledgeRule(
                    id: "doubao.v1",
                    match: ApplicationAssociationKnowledgeMatch(
                        bundleIdentifiers: ["com.bot.pc.doubao"]
                    ),
                    paths: [
                        ApplicationAssociationPathRule(
                            scope: .homeDirectory,
                            template: "Library/Application Support/Doubao",
                            category: .application,
                            risk: .sensitive,
                            confidence: .high,
                            ownership: .owned
                        )
                    ]
                )
            ]
        )
        let analyzer = ApplicationDetailAnalyzer(
            spotlightFinder: SpotlightApplicationCandidateFinder(
                query: FixedSpotlightCandidateQuery(urls: [])
            ),
            knowledgeBase: knowledgeBase
        )

        let result = try await analyzer.analyze(
            application: application,
            homeDirectory: home.url
        )
        let expectedPath = home.url.appending(
            path: "Library/Application Support/Doubao",
            directoryHint: .isDirectory
        ).standardizedFileURL
        let matchingItems = result.items.filter {
            $0.url.standardizedFileURL == expectedPath
        }
        let item = try XCTUnwrap(matchingItems.first)
        let association = try XCTUnwrap(result.associations.first {
            $0.itemID == item.id
        })

        XCTAssertEqual(matchingItems.count, 1)
        XCTAssertEqual(item.risk, .sensitive)
        XCTAssertEqual(association.evidence, .knownRule)
        XCTAssertEqual(association.confidence, .high)
        XCTAssertEqual(association.ownership, .owned)
    }

    func testCombinesChromeProductDataAndUserTemporaryArtifacts()
        async throws
    {
        let home = try TemporaryTree(files: [
            "Library/Application Support/Google/Chrome/Default/History": 31,
            "Library/Caches/Google/Chrome/cache.bin": 32,
            "UserTemporary/X/com.google.Chrome.code_sign_clone/Chrome.app/file": 33
        ])
        let built = try TestAppBuilder.make(
            name: "Google Chrome",
            bundleID: "com.google.Chrome",
            version: "1.0",
            executableBytes: 16
        )
        let application = ApplicationRecord(
            name: "Google Chrome",
            bundleIdentifier: "com.google.Chrome",
            version: "1.0",
            url: built.appURL,
            executableURL: nil,
            allocatedSize: 16
        )
        let identity = ApplicationIdentity(
            applicationID: application.id,
            mainBundleIdentifier: "com.google.Chrome",
            componentBundleIdentifiers: [],
            teamIdentifier: "EQHXZ8M8AV",
            applicationGroups: []
        )
        let analyzer = ApplicationDetailAnalyzer(
            identityReader: FixedApplicationIdentityReader(identity: identity),
            spotlightFinder: SpotlightApplicationCandidateFinder(
                query: FixedSpotlightCandidateQuery(urls: [])
            ),
            volatileFinder: ApplicationVolatileArtifactFinder(
                temporaryDirectory: home.url.appending(
                    path: "UserTemporary/T",
                    directoryHint: .isDirectory
                )
            )
        )

        let manual = try await analyzer.analyze(application: application, homeDirectory: home.url,
                                                containerPolicy: .refresh, appDataIndex: AppDirectoryIndex())
        XCTAssertGreaterThan(manual.appDataBreakdown?.allocated[.profile] ?? 0, 0)
        XCTAssertNil(manual.appDataBreakdown?.allocated[.cache])
        let result = try await analyzer.analyze(
            application: application,
            homeDirectory: home.url
        )
        let paths = Set(result.items.map { $0.url.standardizedFileURL.path })
        let support = home.url.appending(
            path: "Library/Application Support/Google/Chrome"
        ).standardizedFileURL.path
        let cache = home.url.appending(
            path: "Library/Caches/Google/Chrome"
        ).standardizedFileURL.path
        let temporary = home.url.appending(
            path: "UserTemporary/X/com.google.Chrome.code_sign_clone"
        ).standardizedFileURL.path

        XCTAssertTrue(paths.contains(support))
        XCTAssertTrue(paths.contains(cache))
        XCTAssertTrue(paths.contains(temporary))
        XCTAssertFalse(paths.contains {
            $0.hasSuffix("Library/Application Support/Google")
        })
        let itemsByID = Dictionary(
            uniqueKeysWithValues: result.items.map { ($0.id, $0) }
        )
        let temporaryAssociation = try XCTUnwrap(
            result.associations.first {
                itemsByID[$0.itemID]?.url.standardizedFileURL.path
                    == temporary
            }
        )
        XCTAssertEqual(temporaryAssociation.confidence, .high)
        XCTAssertEqual(temporaryAssociation.ownership, .owned)
        XCTAssertEqual(temporaryAssociation.risk, .rebuildable)
    }
}

private struct FixedApplicationIdentityReader: ApplicationIdentityReading {
    let identity: ApplicationIdentity

    func read(application: ApplicationRecord) throws -> ApplicationIdentity {
        identity
    }
}

private struct FixedSpotlightCandidateQuery:
    SpotlightApplicationCandidateQuerying
{
    let urls: [URL]

    func urls(
        matching query: SpotlightApplicationCandidateQuery,
        in scopes: [URL],
        limit: Int
    ) async throws -> [URL] {
        Array(urls.prefix(limit))
    }
}

private struct NameOnlySpotlightCandidateQuery:
    SpotlightApplicationCandidateQuerying
{
    let url: URL

    func urls(
        matching query: SpotlightApplicationCandidateQuery,
        in scopes: [URL],
        limit: Int
    ) async throws -> [URL] {
        guard case .nameFragment = query, limit > 0 else { return [] }
        return [url]
    }
}
