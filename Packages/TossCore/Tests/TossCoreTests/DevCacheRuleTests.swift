import Foundation
import Testing
@testable import TossCore

struct DevCacheRuleTests {
    @Test func reportsKnownCacheLocationsThatExist() async throws {
        let sandbox = try Sandbox()
        try sandbox.file("Library/Developer/Xcode/DerivedData/App-abc/Build/out.o", bytes: 10_000)
        try sandbox.folder("Library/Caches/Homebrew") // empty: not worth showing

        let findings = try await DevCacheRule().run(in: sandbox.context())

        let derivedData = try #require(findings.finding("devCaches.derivedData"))
        #expect(derivedData.confidence == .safe)
        #expect(derivedData.totalSize >= 10_000)
        #expect(findings.finding("devCaches.homebrew") == nil)
    }

    @Test func findsDependenciesOnlyInInactiveProjects() async throws {
        let sandbox = try Sandbox()
        let now = Date.now.addingTimeInterval(200 * 86_400)

        try sandbox.file("Developer/old-site/package.json")
        try sandbox.file("Developer/old-site/node_modules/left-pad/index.js")
        try sandbox.file("Developer/clients/acme/api/package.json")
        try sandbox.file("Developer/clients/acme/api/node_modules/express/index.js")
        try sandbox.file("Developer/old-script/.venv/pyvenv.cfg")
        try sandbox.file("Developer/old-script/requirements.txt")

        try sandbox.file("Developer/active-app/package.json", modified: now)
        try sandbox.file("Developer/active-app/node_modules/react/index.js")

        let findings = try await DevCacheRule().run(in: sandbox.context(now: now))

        let nodeModules = try #require(findings.finding("devCaches.nodeModules"))
        #expect(Set(nodeModules.items.map { $0.url.deletingLastPathComponent().lastPathComponent }) == ["old-site", "api"])

        let environments = try #require(findings.finding("devCaches.pythonEnvironments"))
        #expect(environments.items.map(\.name) == [".venv"])
        #expect(environments.confidence == .review)
    }

    @Test func doesNotDescendIntoNodeModules() throws {
        let sandbox = try Sandbox()
        try sandbox.file("Developer/site/package.json")
        try sandbox.file("Developer/site/node_modules/pkg/node_modules/dep/index.js")

        let found = DevCacheRule.dependencyFolders(in: [sandbox.projects])
        #expect(found.count == 1)
    }

    @Test func skipsProjectsWithNoActivityMarkers() async throws {
        let sandbox = try Sandbox()
        try sandbox.file("Developer/mystery/node_modules/x/index.js")
        let context = try sandbox.context(now: .now.addingTimeInterval(200 * 86_400))
        #expect(try await DevCacheRule().run(in: context).finding("devCaches.nodeModules") == nil)
    }

    @Test func findsBuildOutputOnlyNextToItsManifest() async throws {
        let sandbox = try Sandbox()
        let now = Date.now.addingTimeInterval(200 * 86_400)

        try sandbox.file("Developer/old-crate/Cargo.toml")
        try sandbox.file("Developer/old-crate/target/debug/app", bytes: 4_000)
        try sandbox.file("Developer/OldKit/Package.swift")
        try sandbox.file("Developer/OldKit/.build/debug/OldKit.o", bytes: 2_000)
        // A "build" folder with no Gradle file next to it is someone's own folder.
        try sandbox.file("Developer/notes/README.md")
        try sandbox.file("Developer/notes/build/keep-me.txt")
        try sandbox.file("Developer/notes/.git/index")
        // Recent work is left alone.
        try sandbox.file("Developer/live-crate/Cargo.toml", modified: now)
        try sandbox.file("Developer/live-crate/target/debug/app")

        let findings = try await DevCacheRule().run(in: sandbox.context(now: now))

        let build = try #require(findings.finding("devCaches.buildOutput"))
        #expect(Set(build.items.map { $0.url.deletingLastPathComponent().lastPathComponent }) == ["old-crate", "OldKit"])
        #expect(build.items.contains { $0.detail?.contains("Rust") == true })
    }

    @Test func reportsNewerToolCaches() async throws {
        let sandbox = try Sandbox()
        try sandbox.file("Library/Caches/ms-playwright/chromium-1/chrome", bytes: 5_000)
        try sandbox.file(".cargo/registry/cache/serde.crate", bytes: 5_000)

        let findings = try await DevCacheRule().run(in: sandbox.context())

        #expect(findings.finding("devCaches.playwright") != nil)
        #expect(findings.finding("devCaches.cargo") != nil)
    }
}
