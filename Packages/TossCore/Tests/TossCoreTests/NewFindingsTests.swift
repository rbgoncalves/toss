import Foundation
import Testing
@testable import TossCore

struct MacOSInstallerTests {
    @Test func suggestsInstallersForThisMacOSOrOlderOnly() async throws {
        let sandbox = try Sandbox()
        try sandbox.app("Install macOS Ventura", id: "com.apple.InstallAssistant.macOSVentura", bytes: 9_000)
        try sandbox.app("Install macOS Sequoia", id: "com.apple.InstallAssistant.macOSSequoia")
        try sandbox.app("Install macOS Tahoe", id: "com.apple.InstallAssistant.macOSTahoe") // an upgrade waiting
        var context = try sandbox.context()
        context.systemMajorVersion = 15

        let installers = try #require(try await InstallerRule().run(in: context).finding("installers.macOS"))
        #expect(installers.items.map(\.name) == ["Install macOS Ventura", "Install macOS Sequoia"])
        #expect(installers.confidence == .safe)
        #expect(installers.items[1].detail == "The macOS this Mac runs")
    }
}

struct DeviceBackupTests {
    @Test func suggestsBackupsNotUpdatedInMonths() async throws {
        let sandbox = try Sandbox()
        let now = Date.now
        try sandbox.deviceBackup("00008101-OLD", device: "Sam's iPhone", lastBackup: now.addingTimeInterval(-400 * 86_400))
        try sandbox.deviceBackup("00008101-NEW", device: "Sam's iPad", lastBackup: now.addingTimeInterval(-3 * 86_400))

        let backups = try #require(try await LargeFileRule().run(in: sandbox.context(now: now)).finding("largeFiles.deviceBackups"))
        #expect(backups.items.map(\.name) == ["Sam's iPhone backup"])
        #expect(backups.confidence == .review)
        #expect(backups.items[0].detail == "Last backed up 1 year ago")
    }
}

struct MailDownloadTests {
    @Test func listsAttachmentsMailSaved() async throws {
        let sandbox = try Sandbox()
        try sandbox.file("Library/Containers/com.apple.mail/Data/Library/Mail Downloads/4F1C/Contract.pdf", bytes: 3_000)
        try sandbox.file("Library/Containers/com.apple.mail/Data/Library/Mail Downloads/9A2B/photo.jpg", bytes: 6_000)

        let mail = try #require(try await DuplicateRule().run(in: sandbox.context()).finding("duplicates.mail"))
        #expect(mail.items.map(\.name) == ["photo.jpg", "Contract.pdf"])
        #expect(mail.confidence == .safe)
    }
}

struct SimilarPhotoTests {
    @Test func keepsTheLargestTakeOfABurst() async throws {
        let sandbox = try Sandbox()
        let shot = Date.now.addingTimeInterval(-90 * 86_400)
        try sandbox.photo("Pictures/Trip/IMG_1.jpg", scene: 0, take: 0, modified: shot)
        try sandbox.photo("Pictures/Trip/IMG_2.jpg", scene: 0, take: 1, width: 960, modified: shot.addingTimeInterval(2))
        try sandbox.photo("Pictures/Trip/IMG_3.jpg", scene: 0, take: 2, modified: shot.addingTimeInterval(4))
        try sandbox.photo("Pictures/Trip/IMG_4.jpg", scene: 1, modified: shot.addingTimeInterval(6)) // another scene

        let similar = try #require(try await DuplicateRule().run(in: sandbox.context()).finding("duplicates.similar"))
        #expect(Set(similar.items.map(\.name)) == ["IMG_1.jpg", "IMG_3.jpg"])
        #expect(similar.items.allSatisfy { $0.keptCopy?.lastPathComponent == "IMG_2.jpg" })
        #expect(similar.confidence == .review)
    }

    @Test func keepsTheSharpestTakeOverABiggerBlurryOne() async throws {
        let sandbox = try Sandbox()
        let shot = Date.now.addingTimeInterval(-90 * 86_400)
        try sandbox.photo("Pictures/IMG_1.jpg", scene: 0, take: 1, width: 2000, blur: 3.2, modified: shot)
        try sandbox.photo("Pictures/IMG_2.jpg", scene: 0, take: 1, width: 1800, modified: shot.addingTimeInterval(2))

        let similar = try #require(try await DuplicateRule().run(in: sandbox.context()).finding("duplicates.similar"))
        #expect(similar.items.map(\.name) == ["IMG_1.jpg"])
        #expect(similar.items[0].keptCopy?.lastPathComponent == "IMG_2.jpg")
    }

    @Test func ignoresLookalikesTakenHoursApart() async throws {
        let sandbox = try Sandbox()
        let shot = Date.now.addingTimeInterval(-90 * 86_400)
        try sandbox.photo("Pictures/IMG_1.jpg", scene: 0, modified: shot)
        try sandbox.photo("Pictures/IMG_2.jpg", scene: 0, take: 1, modified: shot.addingTimeInterval(3 * 3600))

        #expect(try await DuplicateRule().run(in: sandbox.context()).finding("duplicates.similar") == nil)
    }
}

struct FreeableSizeTests {
    @Test func countsAFileInTwoGroupsOnce() {
        let photo = FileItem(url: URL(filePath: "/tmp/IMG_1.jpg"), size: 100)
        let other = FileItem(url: URL(filePath: "/tmp/IMG_2.jpg"), size: 40)
        let cache = FileItem(url: URL(filePath: "/tmp/cache"), size: 7)
        let report = ScanReport(findings: [
            Finding(id: "images.downloads", category: .images, title: "", reason: "", confidence: .review, items: [photo, other]),
            Finding(id: "duplicates.exact", category: .duplicates, title: "", reason: "", confidence: .safe, items: [photo]),
            Finding(id: "trash.items", category: .trash, title: "", reason: "", confidence: .safe, items: [cache]),
        ], issues: [])

        #expect(report.freeableSize.safe == 100) // safe as a duplicate, so not also worth a look
        #expect(report.freeableSize.review == 40)
    }
}
