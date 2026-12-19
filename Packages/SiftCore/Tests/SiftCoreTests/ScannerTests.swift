import Foundation
import Testing
@testable import SiftCore

struct ScannerTests {
    struct FixedRule: Rule {
        var category: CleanupCategory
        var findings: [Finding]
        func run(in context: ScanContext) async throws -> [Finding] { findings }
    }

    struct FailingRule: Rule {
        let category = CleanupCategory.archives
        func run(in context: ScanContext) async throws -> [Finding] {
            throw CocoaError(.fileReadNoPermission)
        }
    }

    static func item(_ path: String, _ size: Int64) -> FileItem {
        FileItem(url: URL(filePath: path), size: size)
    }

    let installers = Finding(
        id: "a", category: .installers, title: "A", reason: "", confidence: .review,
        items: [item("/tmp/a1", 10), item("/tmp/a2", 20)]
    )
    let caches = Finding(
        id: "b", category: .devCaches, title: "B", reason: "", confidence: .safe,
        items: [item("/tmp/b1", 5)]
    )

    @Test func sortsByCategoryAndKeepsWorkingWhenARuleFails() async throws {
        let scanner = CleanupScanner(rules: [
            FixedRule(category: .devCaches, findings: [caches]),
            FailingRule(),
            FixedRule(category: .installers, findings: [installers]),
        ])
        let report = await scanner.scan(try Sandbox().context())

        #expect(report.findings.map(\.id) == ["a", "b"])
        #expect(report.totalSize == 35)
        #expect(report.issues.count == 1)
        #expect(report.issues.first?.isPermissionDenied == true)
    }

    @Test func leavesOutIgnoredItems() async throws {
        var ignoreList = IgnoreList()
        ignoreList.insert([URL(filePath: "/tmp/a1"), URL(filePath: "/tmp/b1")])

        let scanner = CleanupScanner(rules: [
            FixedRule(category: .installers, findings: [installers]),
            FixedRule(category: .devCaches, findings: [caches]),
        ])
        let report = await scanner.scan(try Sandbox().context(), ignoring: ignoreList)

        #expect(report.findings.map(\.id) == ["a"])
        #expect(report.findings.first?.items.map(\.url.path) == ["/tmp/a2"])
    }

    @Test func removingDropsEmptyFindings() {
        let report = ScanReport(findings: [installers, caches], issues: [])
        let after = report.removing([URL(filePath: "/tmp/b1"), URL(filePath: "/tmp/a1")])
        #expect(after.findings.map(\.id) == ["a"])
        #expect(after.totalSize(in: .installers) == 20)
    }

    @Test func ignoreListSurvivesARoundTrip() throws {
        let sandbox = try Sandbox()
        let file = sandbox.root.appending(path: "Support/ignored.json")
        var list = IgnoreList()
        list.insert([URL(filePath: "/tmp/x")])
        try list.save(to: file)
        #expect(IgnoreList.load(from: file) == list)
        #expect(IgnoreList.load(from: sandbox.root.appending(path: "missing.json")) == IgnoreList())
    }
}
