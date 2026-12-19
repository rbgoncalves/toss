import Foundation
import Testing
@testable import TossCore

/// Two months from now, so files created during the test count as old.
private let later = Date.now.addingTimeInterval(60 * 86_400)

struct ScreenshotRuleTests {
    @Test func findsOldScreenshotsAndRecordingsOnTheDesktop() async throws {
        let sandbox = try Sandbox()
        try sandbox.file("Desktop/Screenshot 2024-01-10 at 10.12.33.png")
        try sandbox.file("Desktop/Screen Shot 2021-05-02 at 09.00.00.png")
        try sandbox.file("Desktop/Screen Recording 2024-02-01 at 09.00.00.mov")
        try sandbox.file("Desktop/holiday.png")

        let findings = try await ScreenshotRule().run(in: sandbox.context(now: later))

        let stills = try #require(findings.finding("screenshots.old"))
        #expect(stills.items.count == 2)
        let recordings = try #require(findings.finding("screenshots.recordings"))
        #expect(recordings.items.map(\.name) == ["Screen Recording 2024-02-01 at 09.00.00.mov"])
    }

    @Test func leavesRecentScreenshotsAlone() async throws {
        let sandbox = try Sandbox()
        try sandbox.file("Desktop/Screenshot 2026-12-19 at 10.00.00.png")
        #expect(try await ScreenshotRule().run(in: sandbox.context()).isEmpty)
    }

    @Test func toleratesAMissingDesktop() async throws {
        #expect(try await ScreenshotRule().run(in: Sandbox().context()).isEmpty)
    }
}

struct ImageRuleTests {
    @Test func findsOldImagesButNotScreenshots() async throws {
        let sandbox = try Sandbox()
        try sandbox.file("Downloads/meme.jpg")
        try sandbox.file("Downloads/IMG_2041.HEIC")
        try sandbox.file("Downloads/notes.pdf")
        try sandbox.file("Desktop/inspiration.png")
        try sandbox.file("Desktop/Screenshot 2024-01-10 at 10.12.33.png")

        let findings = try await ImageRule().run(in: sandbox.context(now: later))

        #expect(findings.finding("images.downloads")?.items.map(\.name) == ["IMG_2041.HEIC", "meme.jpg"])
        #expect(findings.finding("images.desktop")?.items.map(\.name) == ["inspiration.png"])
    }
}

struct LargeFileRuleTests {
    @Test func listsBigUnusedFilesTogetherBiggestFirst() async throws {
        let sandbox = try Sandbox()
        try sandbox.file("Movies/Old Export.mov", bytes: 3_000)
        try sandbox.file("Documents/Backups/VM.dmg", bytes: 3_000)
        try sandbox.file("Documents/dataset.csv", bytes: 3_000)
        try sandbox.file("Documents/small.mov", bytes: 100)
        try sandbox.file("Downloads/Installer.dmg", bytes: 3_000) // belongs to Installers
        try sandbox.file("Documents/node_modules/big.bin", bytes: 3_000) // never walked

        var context = try sandbox.context(now: Date.now.addingTimeInterval(200 * 86_400))
        context.largeFileThreshold = 2_000
        let findings = try await LargeFileRule().run(in: context)

        let unused = try #require(findings.finding("largeFiles.unused"))
        #expect(findings.count == 1)
        #expect(unused.items.count == 3)
        #expect(unused.title == "Not opened in 3 months")
        #expect(unused.items.contains { $0.detail?.hasPrefix("Video") == true })
    }

    @Test func skipsRecentlyUsedFiles() async throws {
        let sandbox = try Sandbox()
        try sandbox.file("Movies/New Export.mov", bytes: 3_000)
        var context = try sandbox.context()
        context.largeFileThreshold = 2_000
        #expect(try await LargeFileRule().run(in: context).isEmpty)
    }
}

struct DuplicateRuleTests {
    @Test func listsEveryCopyButTheKeeper() async throws {
        let sandbox = try Sandbox()
        try sandbox.randomFile("Documents/Invoice.pdf", bytes: 600_000)
        try sandbox.copy("Documents/Invoice.pdf", to: "Downloads/Invoice (1).pdf")
        try sandbox.copy("Documents/Invoice.pdf", to: "Desktop/Invoice copy.pdf")
        try sandbox.randomFile("Documents/Other.pdf", bytes: 600_000)

        let findings = try await DuplicateRule().run(in: sandbox.context())

        let copies = try #require(findings.finding("duplicates.exact"))
        #expect(Set(copies.items.map(\.name)) == ["Invoice (1).pdf", "Invoice copy.pdf"])
        #expect(copies.items.allSatisfy { $0.detail == "Same as Invoice.pdf in Documents" })
        #expect(copies.items.allSatisfy { $0.keptCopy?.lastPathComponent == "Invoice.pdf" })
    }

    @Test func keepsTheCopyThePersonPreferred() async throws {
        let sandbox = try Sandbox()
        try sandbox.randomFile("Documents/Invoice.pdf", bytes: 600_000)
        let download = sandbox.root.appending(path: "Downloads/Invoice (1).pdf")
        try sandbox.copy("Documents/Invoice.pdf", to: "Downloads/Invoice (1).pdf")

        var context = try sandbox.context()
        context.preferredKeepers = [download.standardizedFileURL]
        let copies = try #require(try await DuplicateRule().run(in: context).finding("duplicates.exact"))

        #expect(copies.items.map(\.name) == ["Invoice.pdf"])
    }

    @Test func ignoresSameSizeFilesWithDifferentContents() async throws {
        let sandbox = try Sandbox()
        try sandbox.randomFile("Documents/a.bin", bytes: 600_000)
        try sandbox.randomFile("Documents/b.bin", bytes: 600_000)
        #expect(try await DuplicateRule().run(in: sandbox.context()).isEmpty)
    }

    @Test func neverLooksInsideBundles() async throws {
        let sandbox = try Sandbox()
        try sandbox.randomFile("Pictures/Photos Library.photoslibrary/originals/a.jpg", bytes: 600_000)
        try sandbox.copy("Pictures/Photos Library.photoslibrary/originals/a.jpg", to: "Pictures/Photos Library.photoslibrary/originals/b.jpg")
        #expect(try await DuplicateRule().run(in: sandbox.context()).isEmpty)
    }
}

struct DescribeTests {
    @Test func periodsReadNaturally() {
        #expect(Describe.period(7 * 86_400) == "7 days")
        #expect(Describe.period(30 * 86_400) == "a month")
        #expect(Describe.period(90 * 86_400) == "3 months")
        #expect(Describe.period(365 * 86_400) == "a year")
    }
}
