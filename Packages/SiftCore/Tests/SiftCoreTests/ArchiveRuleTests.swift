import Foundation
import Testing
@testable import SiftCore

struct ArchiveRuleTests {
    @Test(arguments: [
        ("Foo.zip", "Foo"),
        ("data.tar.gz", "data"),
        ("Thing.TGZ", "Thing"),
        ("photo.png", nil),
        (".zip", nil),
    ] as [(String, String?)])
    func baseName(fileName: String, expected: String?) {
        #expect(ArchiveRule.baseName(of: fileName) == expected)
    }

    @Test func findsExtractedAndStaleArchives() async throws {
        let sandbox = try Sandbox()
        try sandbox.file("Downloads/Fonts.zip")
        try sandbox.folder("Downloads/Fonts")
        try sandbox.file("Downloads/Tool.zip")
        try sandbox.folder("Downloads/Tool.app")
        try sandbox.file("Downloads/Untouched.tar.gz")

        // Two months from now, the untouched archive counts as stale.
        let context = try sandbox.context(now: .now.addingTimeInterval(60 * 86_400))
        let findings = try await ArchiveRule().run(in: context)

        let extracted = try #require(findings.finding("archives.extracted"))
        #expect(Set(extracted.items.map(\.name)) == ["Fonts.zip", "Tool.zip"])

        let stale = try #require(findings.finding("archives.stale"))
        #expect(stale.items.map(\.name) == ["Untouched.tar.gz"])
    }

    @Test func leavesRecentArchivesAlone() async throws {
        let sandbox = try Sandbox()
        try sandbox.file("Downloads/Fresh.zip")
        #expect(try await ArchiveRule().run(in: sandbox.context()).isEmpty)
    }
}
