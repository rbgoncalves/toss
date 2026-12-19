import Foundation
import Testing
@testable import TossCore

struct NameKeyTests {
    @Test(arguments: [
        ("Firefox 120.0.dmg", "firefox"),
        ("Slack-4.41.105-macOS.dmg", "slack"),
        ("googlechrome.dmg", "googlechrome"),
        ("Install Docker.dmg", "docker"),
        ("Docker-arm64.dmg", "docker"),
        ("VLC-3.0.20-universal.dmg", "vlc"),
        ("Microsoft_Word_16.80_Installer.pkg", "microsoftword"),
        ("Obsidian-v1.5.3.dmg", "obsidian"),
    ])
    func installerKey(fileName: String, expected: String) {
        #expect(NameKey.installer(fileName) == expected)
    }

    @Test func appKeyKeepsOnlyLettersAndDigits() {
        #expect(NameKey.app("Google Chrome") == "googlechrome")
        #expect(NameKey.app("zoom.us") == "zoomus")
    }
}

struct InstalledAppsTests {
    let apps = InstalledApps(appNames: ["Firefox", "Google Chrome", "zoom.us", "Visual Studio Code", "Docker"])

    @Test func matchesByName() {
        #expect(apps.match(installerFileName: "Firefox 120.0.dmg") == "Firefox")
        #expect(apps.match(installerFileName: "googlechrome.dmg") == "Google Chrome")
        #expect(apps.match(installerFileName: "Install Docker.dmg") == "Docker")
    }

    @Test func matchesByPrefix() {
        #expect(apps.match(installerFileName: "Zoom.pkg") == "zoom.us")
    }

    @Test func doesNotMatchUnrelatedNames() {
        #expect(apps.match(installerFileName: "Spotify.dmg") == nil)
        #expect(apps.match(installerFileName: "1.2.3.dmg") == nil)
    }
}

struct InstallerRuleTests {
    @Test func splitsInstalledFromNotInstalled() async throws {
        let sandbox = try Sandbox()
        try sandbox.folder("Applications/Firefox.app")
        try sandbox.folder("Applications/Utilities/Docker.app")
        try sandbox.file("Downloads/Firefox 120.0.dmg")
        try sandbox.file("Downloads/Docker-arm64.dmg")
        try sandbox.file("Downloads/Spotify.dmg")
        try sandbox.file("Downloads/notes.txt")

        let findings = try await InstallerRule().run(in: sandbox.context())

        let installed = try #require(findings.finding("installers.installed"))
        #expect(Set(installed.items.map(\.name)) == ["Firefox 120.0.dmg", "Docker-arm64.dmg"])
        #expect(installed.confidence == .safe)
        #expect(installed.items.allSatisfy { $0.size > 0 })

        let notInstalled = try #require(findings.finding("installers.notInstalled"))
        #expect(notInstalled.items.map(\.name) == ["Spotify.dmg"])
        #expect(notInstalled.confidence == .review)
    }

    @Test func returnsNothingForEmptyDownloads() async throws {
        let sandbox = try Sandbox()
        #expect(try await InstallerRule().run(in: sandbox.context()).isEmpty)
    }
}
