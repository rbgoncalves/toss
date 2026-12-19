import Foundation
import Observation
import SwiftUI
import os
import SiftCore

@Observable
final class AppModel {
    enum Phase: Equatable {
        case idle, scanning, ready
    }

    /// A short message in the action bar after something was done.
    struct Notice: Equatable {
        var message: String
        var canUndo: Bool
    }

    private(set) var phase: Phase = .idle
    private(set) var report = ScanReport.empty
    /// Categories whose rule hasn't reported yet in the running scan.
    private(set) var pendingCategories: Set<CleanupCategory> = []
    var selectedCategory: CleanupCategory? = .screenshots
    private(set) var checked: Set<URL> = []
    private(set) var notice: Notice?
    /// The category open in the one-by-one review deck.
    var reviewCategory: CleanupCategory?
    /// The file shown in Quick Look.
    var previewURL: URL?
    private var lastTrashed: [Trasher.TrashedItem] = []

    private var ignoreList: IgnoreList
    private let scanner = CleanupScanner()
    private let logger = Logger(subsystem: "Sift", category: "AppModel")

    /// Set with the launch argument `-SiftHome <folder>` to scan a stand-in home folder instead of yours.
    /// `Scripts/make-demo-home.sh` builds one full of fake clutter.
    let demoHome: URL? = UserDefaults.standard.string(forKey: "SiftHome").map {
        URL(filePath: ($0 as NSString).expandingTildeInPath, directoryHint: .isDirectory)
    }

    init() {
        ignoreList = demoHome == nil ? IgnoreList.load(from: AppPaths.ignoreList) : IgnoreList()
    }

    var isScanning: Bool { phase == .scanning }
    var canUndo: Bool { !lastTrashed.isEmpty }
    var totalSize: Int64 { report.totalSize }

    func findings(in category: CleanupCategory) -> [Finding] {
        report.findings(in: category)
    }

    func size(of category: CleanupCategory) -> Int64 {
        report.totalSize(in: category)
    }

    func itemCount(in category: CleanupCategory) -> Int {
        findings(in: category).flatMap(\.items).count
    }

    func isPending(_ category: CleanupCategory) -> Bool {
        pendingCategories.contains(category)
    }

    func permissionIssue(in category: CleanupCategory) -> ScanIssue? {
        report.issues.first { $0.category == category && $0.isPermissionDenied }
    }

    // MARK: Scanning

    func scan() async {
        guard phase != .scanning else { return }
        phase = .scanning
        report = .empty
        checked = []
        pendingCategories = Set(CleanupCategory.allCases)

        var context = ScanContext.live(home: demoHome)
        let largeFileMB = UserDefaults.standard.integer(forKey: "SiftLargeFileMB")
        if largeFileMB > 0 { context.largeFileThreshold = Int64(largeFileMB) * 1_000_000 }

        for await outcome in scanner.outcomes(context, ignoring: ignoreList) {
            report.findings = CleanupScanner.sorted(report.findings + outcome.findings)
            if let issue = outcome.issue { report.issues.append(issue) }
            // Safe findings start selected, so the common case is one click.
            checked.formUnion(outcome.findings.filter { $0.confidence == .safe }.flatMap { $0.items.map(\.url) })
            pendingCategories.remove(outcome.category)
        }
        phase = .ready
    }

    // MARK: Selection

    func isChecked(_ item: FileItem) -> Bool {
        checked.contains(item.url)
    }

    func setChecked(_ item: FileItem, _ isOn: Bool) {
        if isOn { checked.insert(item.url) } else { checked.remove(item.url) }
        notice = nil
    }

    func isCheckedBinding(_ item: FileItem) -> Binding<Bool> {
        Binding(get: { self.isChecked(item) }, set: { self.setChecked(item, $0) })
    }

    func checkedItems(in category: CleanupCategory) -> [FileItem] {
        findings(in: category).flatMap(\.items).filter(isChecked)
    }

    // MARK: Actions

    func moveCheckedToTrash(in category: CleanupCategory) async {
        await trash(checkedItems(in: category))
    }

    func trash(_ items: [FileItem]) async {
        guard !items.isEmpty else { return }
        let urls = items.map(\.url)

        let result = await Task.detached { Trasher.moveToTrash(urls) }.value
        let moved = Set(result.trashed.map(\.original))
        let movedSize = items.filter { moved.contains($0.url) }.totalSize
        report = report.removing(moved)
        checked.subtract(moved)
        lastTrashed = result.trashed

        var message = "Moved \(Self.count(moved.count)) to the Trash. Empty it to free \(movedSize.formatted(.byteCount(style: .file)))."
        if let failure = result.failures.first {
            logger.error("Could not trash \(failure.url.path, privacy: .private): \(failure.message)")
            message += " \(Self.count(result.failures.count)) couldn't be moved."
        }
        notice = Notice(message: message, canUndo: !moved.isEmpty)
    }

    func undoLastTrash() async {
        let items = lastTrashed
        guard !items.isEmpty else { return }
        lastTrashed = []

        let failures = await Task.detached { Trasher.restore(items) }.value
        for failure in failures {
            logger.error("Could not restore \(failure.url.path, privacy: .private): \(failure.message)")
        }
        await scan()
        let restored = items.count - failures.count
        notice = Notice(
            message: failures.isEmpty
                ? "Put back \(Self.count(restored))."
                : "Put back \(Self.count(restored)). \(Self.count(failures.count)) couldn't be restored.",
            canUndo: false
        )
    }

    /// Hides the checked items from this and future scans.
    func keepChecked(in category: CleanupCategory) {
        let items = checkedItems(in: category)
        keep(items)
        notice = Notice(message: "\(Self.count(items.count)) won't be suggested again.", canUndo: false)
    }

    private func keep(_ items: [FileItem]) {
        let urls = items.map(\.url)
        guard !urls.isEmpty else { return }
        ignoreList.insert(urls)
        if demoHome == nil {
            do {
                try ignoreList.save(to: AppPaths.ignoreList)
            } catch {
                logger.error("Could not save the ignore list: \(error.localizedDescription)")
            }
        }
        report = report.removing(Set(urls))
        checked.subtract(urls)
    }

    /// Forgets every Keep choice, so those items can be suggested again.
    func showHiddenItems() async {
        ignoreList.removeAll()
        if demoHome == nil {
            try? FileManager.default.removeItem(at: AppPaths.ignoreList)
        }
        await scan()
    }

    // MARK: One-by-one review

    /// Everything in the category, in the order it's listed.
    func reviewItems(in category: CleanupCategory) -> [FileItem] {
        findings(in: category).flatMap(\.items)
    }

    /// Applies the decisions from the review deck in one go.
    func applyReview(trash trashItems: [FileItem], keep keepItems: [FileItem]) async {
        keep(keepItems)
        if trashItems.isEmpty {
            notice = Notice(message: "\(Self.count(keepItems.count)) won't be suggested again.", canUndo: false)
        } else {
            await trash(trashItems)
        }
    }

    static func count(_ n: Int) -> String {
        n == 1 ? "1 item" : "\(n) items"
    }
}

enum AppPaths {
    static var supportFolder: URL {
        URL.applicationSupportDirectory.appending(path: "Sift", directoryHint: .isDirectory)
    }

    static var ignoreList: URL {
        supportFolder.appending(path: "ignored.json")
    }
}
