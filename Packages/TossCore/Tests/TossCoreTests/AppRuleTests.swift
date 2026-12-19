import Foundation
import Testing
@testable import TossCore

struct AppRuleTests {
    @Test func suggestsAppsNotOpenedInMonthsBiggestFirst() async throws {
        let sandbox = try Sandbox()
        try sandbox.app("Old Editor", id: "com.example.editor", bytes: 2_000)
        try sandbox.app("Big Game", id: "com.example.game", bytes: 9_000, appStore: true)
        try sandbox.app("Chess", id: "com.apple.Chess") // Apple's own apps stay
        try sandbox.app("Toss", id: "com.example.Toss") // and so does Toss
        try sandbox.file("Applications/Vendor/Suite Helper.app/Contents/MacOS/x") // no Info.plist: skipped

        var context = try sandbox.context(now: .now.addingTimeInterval(200 * 86_400))
        context.protectedBundleIdentifiers = ["com.example.Toss"]
        let unused = try #require(try await AppRule().run(in: context).finding("apps.unused"))

        #expect(unused.items.map(\.name) == ["Big Game", "Old Editor"])
        #expect(unused.confidence == .review)
        #expect(unused.title == "Not opened in 6 months")
        #expect(unused.items[0].detail?.contains("App Store") == true)
        #expect(unused.items[1].detail?.contains("App Store") == false)
    }

    @Test func leavesRecentAppsAlone() async throws {
        let sandbox = try Sandbox()
        try sandbox.app("New App", id: "com.example.new")
        #expect(try await AppRule().run(in: sandbox.context()).isEmpty)
    }

    @Test func findsAppsInVendorFolders() throws {
        let sandbox = try Sandbox()
        try sandbox.file("Applications/Vendor/Suite.app/Contents/MacOS/x")
        try sandbox.file("Applications/Top.app/Contents/MacOS/x")
        let names = Set(AppRule.appBundles(in: [sandbox.applications]).map(\.lastPathComponent))
        #expect(names == ["Suite.app", "Top.app"])
    }
}
