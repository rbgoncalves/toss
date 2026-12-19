import AppKit
import Foundation
import Observation
import os
import SwiftUI
import TossCore

@Observable
final class AppModel {
    enum Phase: Equatable {
        case idle, scanning, ready
    }

    /// A short message in the floating bar after something was done.
    struct Notice: Equatable {
        var message: String
        var canUndo: Bool
    }

    /// What ⌘Z puts back.
    private enum LastAction {
        case trashed([Trasher.TrashedItem])
        case kept([URL])
    }

    /// Whether Toss may look in the Photos library. It only asks when the person clicks Connect.
    enum LibraryAccess: Equatable {
        case notConnected, connected, denied
    }

    private(set) var phase: Phase = .idle
    private(set) var libraryAccess: LibraryAccess = .notConnected
    private(set) var report = ScanReport.empty
    /// Categories whose rule hasn't reported yet in the running scan.
    private(set) var pendingCategories: Set<CleanupCategory> = []
    /// Nothing is chosen until the first scan says which group is biggest.
    private(set) var selectedCategory: CleanupCategory?
    private(set) var checked: Set<URL> = []
    private(set) var notice: Notice?
    /// What the Keep or toss deck is going through, while it's open.
    var review: ReviewScope?
    /// The file shown in Quick Look.
    var previewURL: URL?
    /// The file under the pointer.
    var hoveredURL: URL?
    /// The item the arrow keys are on.
    private(set) var focusedURL: URL?
    /// Items waiting for the person to confirm they should be deleted for good.
    var pendingDeletion: [FileItem] = []
    private var lastAction: LastAction?
    /// Groups opened or closed by hand. The rest follow `startsExpanded`.
    private var expansion: [Finding.ID: Bool] = [:]
    /// Duplicates the person chose to keep instead of the copy Toss picked. Remembered for this session.
    private var preferredKeepers: Set<URL> = []
    private var personChoseCategory = false

    private var ignoreList: IgnoreList
    private let scanner = CleanupScanner()
    private let logger = Logger(subsystem: "Toss", category: "AppModel")

    /// Set with the launch argument `-TossHome <folder>` to scan a stand-in home folder instead of yours.
    /// `Scripts/make-demo-home.sh` builds one full of fake clutter.
    let demoHome: URL? = UserDefaults.standard.string(forKey: "TossHome").map {
        URL(filePath: ($0 as NSString).expandingTildeInPath, directoryHint: .isDirectory)
    }

    /// In demo mode "the Trash" is a folder inside the demo home, so testing never touches the real one.
    private var trashFolder: URL? {
        demoHome?.appending(path: ".Trash", directoryHint: .isDirectory)
    }

    private var home: URL { demoHome ?? URL.homeDirectory }

    /// In demo mode the Photos library is a folder of pictures in the demo home.
    private var demoLibrary: FolderPhotoLibrary? {
        demoHome.map { FolderPhotoLibrary(folder: $0.appending(path: "Pictures/Photos Library.photoslibrary", directoryHint: .isDirectory)) }
    }

    init() {
        Preferences.registerDefaults()
        ignoreList = demoHome == nil ? IgnoreList.load(from: AppPaths.ignoreList) : IgnoreList()
        // Access given before is remembered by macOS. The demo starts unconnected, to show the flow.
        if demoHome == nil {
            libraryAccess = PhotoKitLibrary.isAuthorized ? .connected : PhotoKitLibrary.isDenied ? .denied : .notConnected
        }
    }

    var isScanning: Bool { phase == .scanning }
    var canUndo: Bool { lastAction != nil }
    var keptCount: Int { ignoreList.paths.count }

    var undoTitle: String {
        if case .kept = lastAction { return "Undo Keep" }
        return "Undo Move to Trash"
    }

    func findings(in category: CleanupCategory) -> [Finding] {
        report.findings(in: category)
    }

    func size(of category: CleanupCategory) -> Int64 {
        report.totalSize(in: category)
    }

    /// What can go without much thought: redundant or rebuildable. The Trash isn't counted.
    var safeSize: Int64 { report.freeableSize.safe }

    /// Probably clutter, but worth a look first. The Trash isn't counted.
    var reviewSize: Int64 { report.freeableSize.review }

    func isPending(_ category: CleanupCategory) -> Bool {
        pendingCategories.contains(category)
    }

    func permissionIssue(in category: CleanupCategory) -> ScanIssue? {
        report.issues.first { $0.category == category && $0.isPermissionDenied }
    }

    func select(_ category: CleanupCategory) {
        personChoseCategory = true
        guard category != selectedCategory else { return }
        selectedCategory = category
        focusedURL = nil
    }

    /// "~/Downloads", relative to the home folder being scanned, or "Photos library".
    func folder(of url: URL) -> String {
        if isInLibrary(url) { return "Photos library" }
        let folder = url.deletingLastPathComponent().standardizedFileURL.path
        let homePath = home.standardizedFileURL.path
        return folder.hasPrefix(homePath) ? "~" + folder.dropFirst(homePath.count) : folder
    }

    // MARK: Scanning

    /// Rescans. A scan already running is left alone, unless `force` (settings changed mid-scan).
    func scan(force: Bool = false) async {
        if phase == .scanning {
            guard force else { return }
            scanTask?.cancel()
        }
        let task = Task { await runScan() }
        scanTask = task
        await task.value
    }

    @ObservationIgnored private var scanTask: Task<Void, Never>?

    // MARK: Rescanning by itself

    @ObservationIgnored private var watcher: FolderWatcher?
    @ObservationIgnored private var lastScan = Date.distantPast
    /// Something changed since the last scan.
    @ObservationIgnored private var isStale = false
    /// Changes Toss made itself (moving to the Trash, putting back) don't call for a rescan.
    @ObservationIgnored private var quietUntil = Date.distantPast
    @ObservationIgnored private var pendingRescan: Task<Void, Never>?

    /// Starts watching the folders Toss looks in, so results stay current without a Rescan button.
    func startWatching() {
        guard watcher == nil else { return }
        let context = makeContext()
        let folders = [context.downloads, context.desktop, context.documents, context.pictures, context.movies, context.trash]
            + context.applicationFolders + context.projectRoots + [context.screenshotFolder].compactMap { $0 }
        watcher = FolderWatcher(folders: folders) { [weak self] in self?.filesChanged() }
    }

    private func filesChanged() {
        guard Date.now > quietUntil else { return }
        isStale = true
        rescanSoon()
    }

    /// Coming back to Toss: rescan if something changed, or if the results are old
    /// (the Photos library and app use aren't watched).
    func appBecameActive() {
        if isStale || Date.now.timeIntervalSince(lastScan) > 15 * 60 { rescanSoon(after: 0) }
    }

    /// Waits for things to settle, then rescans, but only while Toss is in front and the person isn't in the
    /// middle of something (the Keep or toss deck, a confirmation). Otherwise it waits for the next chance.
    private func rescanSoon(after delay: TimeInterval = 3) {
        pendingRescan?.cancel()
        pendingRescan = Task {
            try? await Task.sleep(for: .seconds(delay))
            guard !Task.isCancelled, phase != .idle, NSApp.isActive, review == nil, pendingDeletion.isEmpty else { return }
            isStale = false
            await scan()
        }
    }

    /// Toss is about to change files itself.
    private func quiet() {
        quietUntil = .now.addingTimeInterval(5)
    }

    /// The previous results stay on screen while a rescan runs. Each category is swapped
    /// in place as its rule reports, so nothing blinks.
    private func runScan() async {
        phase = .scanning
        pendingCategories = Set(CleanupCategory.allCases)

        for await outcome in scanner.outcomes(makeContext(), ignoring: ignoreList) {
            if Task.isCancelled { return }
            Motion.animate {
                replace(outcome.category, with: outcome.findings, issue: outcome.issue)
                pendingCategories.remove(outcome.category)
            }
        }
        // A newer scan took over: leave its state alone.
        guard !Task.isCancelled else { return }
        // Keep the selection, minus anything that's no longer suggested.
        let urls = Set(report.findings.flatMap { $0.items.map(\.url) })
        checked.formIntersection(urls)
        if let focusedURL, !urls.contains(focusedURL) { self.focusedURL = nil }
        if !personChoseCategory { selectedCategory = biggestCategory }
        lastScan = .now
        phase = .ready
    }

    /// Where the most space is, so the app opens on the biggest win.
    private var biggestCategory: CleanupCategory {
        CleanupCategory.allCases
            .filter { $0 != .trash }
            .max { size(of: $0) < size(of: $1) }
            .flatMap { size(of: $0) > 0 ? $0 : nil } ?? .screenshots
    }

    private func replace(_ category: CleanupCategory, with findings: [Finding], issue: ScanIssue?) {
        report.findings = CleanupScanner.sorted(report.findings.filter { $0.category != category } + findings)
        report.issues = report.issues.filter { $0.category != category } + [issue].compactMap { $0 }
    }

    private func makeContext() -> ScanContext {
        var context = ScanContext.live(home: demoHome)
        context.staleDownloadAfter = TimeInterval(max(Preferences.staleDays, 1)) * 86_400
        context.inactiveAfter = TimeInterval(max(Preferences.inactiveDays, 1)) * 86_400
        context.largeFileThreshold = Int64(max(Preferences.largeFileMB, 1)) * 1_000_000
        context.preferredKeepers = preferredKeepers
        if libraryAccess == .connected {
            context.photoLibrary = demoLibrary ?? PhotoKitLibrary()
        }
        // Never suggest Toss itself, or an app that's open right now.
        context.protectedBundleIdentifiers = Set(
            ([Bundle.main.bundleIdentifier] + NSWorkspace.shared.runningApplications.map(\.bundleIdentifier)).compactMap { $0 }
        )
        return context
    }

    /// Runs one category's rule again, e.g. the Trash after something was moved into it.
    private func refresh(_ category: CleanupCategory) async {
        let rules = CleanupScanner.defaultRules.filter { $0.category == category }
        let fresh = await CleanupScanner(rules: rules).scan(makeContext(), ignoring: ignoreList)
        Motion.animate {
            replace(category, with: fresh.findings, issue: fresh.issues.first)
        }
    }

    // MARK: Groups

    func isExpanded(_ finding: Finding) -> Bool {
        expansion[finding.id] ?? startsExpanded(finding)
    }

    func setExpanded(_ finding: Finding, _ isExpanded: Bool) {
        Motion.animate(.snappy(duration: 0.2)) { expansion[finding.id] = isExpanded }
    }

    /// Small groups, and a group that's alone, start open: there's little to hide.
    private func startsExpanded(_ finding: Finding) -> Bool {
        findings(in: finding.category).count == 1 || finding.items.count <= 3
    }

    // MARK: Selection

    /// The item last clicked, so shift-click can select the range up to it.
    @ObservationIgnored private var anchor: (finding: Finding.ID, index: Int)?

    func isChecked(_ item: FileItem) -> Bool {
        checked.contains(item.url)
    }

    func state(of finding: Finding) -> CheckMark.State {
        let count = finding.items.count(where: isChecked)
        if count == 0 { return .off }
        return count == finding.items.count ? .on : .mixed
    }

    /// Ticks the whole group, or clears it when it's already fully ticked.
    func toggle(_ finding: Finding) {
        let urls = finding.items.map(\.url)
        if state(of: finding) == .on { checked.subtract(urls) } else { checked.formUnion(urls) }
        anchor = nil
        notice = nil
    }

    /// Toggles one item. With `extendingSelection` (shift-click), everything between the last
    /// clicked item and this one takes the last clicked item's state.
    func toggle(_ item: FileItem, in finding: Finding, extendingSelection: Bool = false) {
        guard let index = finding.items.firstIndex(of: item) else { return }
        if extendingSelection, let anchor, anchor.finding == finding.id, anchor.index < finding.items.count {
            let isOn = isChecked(finding.items[anchor.index])
            for item in finding.items[min(anchor.index, index)...max(anchor.index, index)] {
                set(item, isOn)
            }
        } else {
            set(item, !isChecked(item))
            anchor = (finding.id, index)
        }
        focusedURL = item.url
        notice = nil
    }

    func checkedItems(in category: CleanupCategory) -> [FileItem] {
        findings(in: category).flatMap(\.items).filter(isChecked)
    }

    func isEverythingChecked(in category: CleanupCategory) -> Bool {
        let items = findings(in: category).flatMap(\.items)
        return !items.isEmpty && items.allSatisfy(isChecked)
    }

    /// True when the group mixes safe suggestions with ones worth a look.
    func hasSafeAndReview(in category: CleanupCategory) -> Bool {
        let levels = Set(findings(in: category).map(\.confidence))
        return levels.count > 1
    }

    func checkAll(in category: CleanupCategory) {
        checked.formUnion(findings(in: category).flatMap { $0.items.map(\.url) })
        notice = nil
    }

    func checkSafe(in category: CleanupCategory) {
        checked.formUnion(findings(in: category).filter { $0.confidence == .safe }.flatMap { $0.items.map(\.url) })
        notice = nil
    }

    func uncheckAll(in category: CleanupCategory) {
        checked.subtract(findings(in: category).flatMap { $0.items.map(\.url) })
        notice = nil
    }

    func hover(_ url: URL, _ isHovering: Bool) {
        if isHovering { hoveredURL = url } else if hoveredURL == url { hoveredURL = nil }
    }

    private func set(_ item: FileItem, _ isOn: Bool) {
        if isOn { checked.insert(item.url) } else { checked.remove(item.url) }
    }

    // MARK: Keyboard

    /// Moves the keyboard focus to the next or previous item, opening its group if needed.
    func moveFocus(by delta: Int) {
        guard let category = selectedCategory else { return }
        let items = findings(in: category).flatMap { finding in finding.items.map { (finding, $0) } }
        guard !items.isEmpty else { return }
        let current = items.firstIndex { $0.1.url == focusedURL }
        let next = current.map { min(max($0 + delta, 0), items.count - 1) } ?? (delta > 0 ? 0 : items.count - 1)
        let (finding, item) = items[next]
        if !isExpanded(finding) { setExpanded(finding, true) }
        focusedURL = item.url
    }

    func toggleFocused() {
        guard let category = selectedCategory, let focusedURL,
              let finding = findings(in: category).first(where: { $0.items.contains { $0.url == focusedURL } }),
              let item = finding.items.first(where: { $0.url == focusedURL })
        else { return }
        toggle(item, in: finding)
    }

    func clearFocus() {
        focusedURL = nil
    }

    /// Space previews the focused item, or else the one under the pointer, like Finder.
    var quickLookTarget: URL? { focusedURL ?? hoveredURL }

    // MARK: Duplicates

    /// Swaps which copy stays: this one is kept, and the copy that was kept goes on the list instead.
    func keepThisCopy(_ item: FileItem, in finding: Finding) {
        guard let oldKeeper = item.keptCopy,
              let index = report.findings.firstIndex(where: { $0.id == finding.id })
        else { return }
        preferredKeepers.remove(oldKeeper.standardizedFileURL)
        preferredKeepers.insert(item.url.standardizedFileURL)
        let detail = item.detail?.hasPrefix("Looks like") == true ? SimilarPhotos.detail(keeper:) : DuplicateRule.detail(keeper:)

        var items = report.findings[index].items
        for i in items.indices where items[i].keptCopy == oldKeeper {
            if items[i].url == item.url {
                items[i] = FileItem(url: oldKeeper, size: item.size, detail: detail(item.url), keptCopy: item.url)
            } else {
                items[i].keptCopy = item.url
                items[i].detail = detail(item.url)
            }
        }
        Motion.animate { report.findings[index].items = items }
        checked.remove(item.url)
        if focusedURL == item.url { focusedURL = oldKeeper }
        notice = Notice(message: "Keeping \(item.name) instead.", canUndo: false)
    }

    // MARK: Actions

    /// True when the selected items would be deleted for good rather than moved to the Trash.
    func deletesPermanently(in category: CleanupCategory) -> Bool {
        // Photos keeps removed items in Recently Deleted, whatever the setting.
        category != .photoLibrary && (category.deletesPermanently || Preferences.deleteImmediately)
    }

    func moveCheckedToTrash(in category: CleanupCategory) async {
        await trash(checkedItems(in: category))
    }

    func trash(_ items: [FileItem]) async {
        guard !items.isEmpty else { return }
        let (fromLibrary, files) = splitByLibrary(items)
        let libraryMessage = await removeFromLibrary(fromLibrary)
        guard !files.isEmpty else {
            if let libraryMessage { notice = Notice(message: libraryMessage, canUndo: false) }
            return
        }
        let urls = files.map(\.url)

        let trashFolder = trashFolder
        quiet()
        let result = await Task.detached { Trasher.moveToTrash(urls, trash: trashFolder) }.value
        let moved = Set(result.trashed.map(\.original))
        let movedSize = files.filter { moved.contains($0.url) }.totalSize
        Motion.animate {
            report = report.removing(moved)
            checked.subtract(moved)
        }
        lastAction = moved.isEmpty ? nil : .trashed(result.trashed)

        var message = "Moved \(Self.count(moved.count)) to the Trash. Delete them there to free \(movedSize.formatted(.byteCount(style: .file)))."
        if let failure = result.failures.first {
            logger.error("Could not trash \(failure.url.path, privacy: .private): \(failure.message)")
            message += " \(Self.count(result.failures.count)) couldn't be moved."
        }
        notice = Notice(message: [libraryMessage, message].compactMap { $0 }.joined(separator: " "), canUndo: !moved.isEmpty)
        await refresh(.trash)
    }

    /// Only items sitting directly in the Trash may ever be deleted for good.
    private func isInTrash(_ url: URL) -> Bool {
        let trash = trashFolder ?? URL.homeDirectory.appending(path: ".Trash", directoryHint: .isDirectory)
        return url.deletingLastPathComponent().resolvingSymlinksInPath().path == trash.resolvingSymlinksInPath().path
    }

    /// Asks for confirmation before deleting the checked items for good.
    func requestDeletion(in category: CleanupCategory) {
        guard deletesPermanently(in: category) else { return }
        pendingDeletion = checkedItems(in: category)
    }

    /// Deletes for good the items the person just confirmed.
    func delete(_ allItems: [FileItem]) async {
        pendingDeletion = []
        // Photos items are never deleted for good by Toss: they go to Recently Deleted.
        let (fromLibrary, items) = splitByLibrary(allItems)
        let libraryMessage = await removeFromLibrary(fromLibrary)
        if items.isEmpty, let libraryMessage { notice = Notice(message: libraryMessage, canUndo: false) }
        // Outside the Trash, only when the person chose "Delete immediately" in Settings.
        guard !items.isEmpty, Preferences.deleteImmediately || items.allSatisfy({ isInTrash($0.url) }) else { return }
        let urls = items.map(\.url)

        quiet()
        let failures = await Task.detached { Trasher.deletePermanently(urls) }.value
        let failed = Set(failures.map(\.url))
        let deleted = Set(urls).subtracting(failed)
        Motion.animate {
            report = report.removing(deleted)
            checked.subtract(deleted)
        }
        // Whatever was just deleted can't be put back any more.
        if case .trashed(let trashed) = lastAction {
            let remaining = trashed.filter { !($0.trashed.map(deleted.contains) ?? false) }
            lastAction = remaining.isEmpty ? nil : .trashed(remaining)
        }

        let freed = items.filter { deleted.contains($0.url) }.totalSize
        if demoHome == nil { Preferences.freedBytes += freed }
        var message = [libraryMessage, "Deleted \(Self.count(deleted.count)) and freed \(freed.formatted(.byteCount(style: .file)))."]
            .compactMap { $0 }.joined(separator: " ")
        if let failure = failures.first {
            logger.error("Could not delete \(failure.url.path, privacy: .private): \(failure.message)")
            message += " \(Self.count(failures.count)) couldn't be deleted."
        }
        notice = Notice(message: message, canUndo: false)
    }

    /// Puts back what was last trashed or kept.
    func undo() async {
        guard let action = lastAction else { return }
        lastAction = nil

        switch action {
        case .trashed(let items):
            quiet()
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
        case .kept(let urls):
            ignoreList.remove(urls)
            saveIgnoreList()
            await scan()
            notice = Notice(message: "\(Self.count(urls.count)) will be suggested again.", canUndo: false)
        }
    }

    /// Hides the checked items from this and future scans.
    func keepChecked(in category: CleanupCategory) {
        let items = checkedItems(in: category)
        keep(items)
        notice = Notice(message: "\(Self.count(items.count)) won't be suggested again.", canUndo: !items.isEmpty)
    }

    private func keep(_ items: [FileItem]) {
        let urls = items.map(\.url)
        guard !urls.isEmpty else { return }
        ignoreList.insert(urls)
        saveIgnoreList()
        Motion.animate {
            report = report.removing(Set(urls))
            checked.subtract(urls)
        }
        lastAction = .kept(urls)
    }

    private func saveIgnoreList() {
        guard demoHome == nil else { return }
        do {
            try ignoreList.save(to: AppPaths.ignoreList)
        } catch {
            logger.error("Could not save the ignore list: \(error.localizedDescription)")
        }
    }

    /// Forgets every Keep choice, so those items can be suggested again.
    func showKeptItems() async {
        ignoreList.removeAll()
        if demoHome == nil {
            try? FileManager.default.removeItem(at: AppPaths.ignoreList)
        }
        await scan()
    }

    // MARK: Photos library

    /// Asks macOS for access the first time, then looks in the library.
    func connectPhotoLibrary() async {
        if demoHome == nil {
            libraryAccess = await PhotoKitLibrary.requestAccess() ? .connected : .denied
        } else {
            libraryAccess = .connected
        }
        guard libraryAccess == .connected else { return }
        select(.photoLibrary)
        pendingCategories.insert(.photoLibrary)
        await refresh(.photoLibrary)
        pendingCategories.remove(.photoLibrary)
    }

    /// True for an item listed from the Photos library, which Photos removes rather than the Trash.
    func isInLibrary(_ url: URL) -> Bool {
        url.libraryAssetIdentifier != nil
            || report.findings.contains { $0.category == .photoLibrary && $0.items.contains { $0.url == url } }
    }

    private func splitByLibrary(_ items: [FileItem]) -> (library: [FileItem], files: [FileItem]) {
        let library = Set(report.findings.filter { $0.category == .photoLibrary }.flatMap { $0.items.map(\.url) })
        let isLibrary = { (item: FileItem) in library.contains(item.url) || item.url.libraryAssetIdentifier != nil }
        return (items.filter(isLibrary), items.filter { !isLibrary($0) })
    }

    /// Moves items to Recently Deleted in Photos, after Photos' own confirmation.
    /// Returns what to tell the person, or nil when nothing was removed (or there was nothing to remove).
    private func removeFromLibrary(_ items: [FileItem]) async -> String? {
        guard !items.isEmpty else { return nil }
        let urls = items.map(\.url)
        var removed: Set<URL> = []
        if let demoLibrary {
            // The demo's stand-in for Recently Deleted: a hidden folder in its library.
            let recentlyDeleted = demoLibrary.recentlyDeleted
            quiet()
            removed = Set(await Task.detached { Trasher.moveToTrash(urls, trash: recentlyDeleted) }.value.trashed.map(\.original))
        } else {
            do {
                try await PhotoKitLibrary.delete(urls)
                removed = Set(urls)
            } catch {
                // Most often the person chose Don't Delete in Photos' confirmation.
                logger.info("Photos didn't remove \(urls.count) items: \(error.localizedDescription)")
            }
        }
        guard !removed.isEmpty else { return nil }
        Motion.animate {
            report = report.removing(removed)
            checked.subtract(removed)
        }
        return "Moved \(Self.count(removed.count)) to Recently Deleted in Photos. It keeps them for 30 days."
    }

    // MARK: Quick Look

    /// Opens Quick Look on an item, or closes it with nil. Photos items are fetched from Photos first.
    func preview(_ url: URL?) {
        Task { previewURL = await Self.previewable(url) }
    }

    /// A file Quick Look can open for this item.
    static func previewable(_ url: URL?) async -> URL? {
        guard let url else { return nil }
        return url.libraryAssetIdentifier == nil ? url : await PhotoKitLibrary.previewFile(for: url)
    }

    // MARK: Keep or toss

    /// One category in the order it's listed, or everything worth a look across categories, biggest first.
    /// Safe groups stay out of the everything deck: "Select safe" handles them in one go.
    func deckItems(for scope: ReviewScope) -> [DeckItem] {
        switch scope {
        case .category(let category):
            return findings(in: category).flatMap(DeckItem.all)
        case .everything:
            return report.findings
                .filter { $0.confidence == .review && !$0.category.deletesPermanently }
                .flatMap(DeckItem.all)
                // A file listed in two groups gets one card, from the first group.
                .reduce(into: [DeckItem]()) { cards, card in
                    if !cards.contains(where: { $0.id == card.id }) { cards.append(card) }
                }
                .sorted { $0.item.size > $1.item.size }
        }
    }

    /// The group a deck can go on to after this one: the next one in the sidebar with something in it.
    func nextReviewCategory(after category: CleanupCategory) -> CleanupCategory? {
        let all = CleanupCategory.allCases.filter { !$0.deletesPermanently }
        guard let index = all.firstIndex(of: category) else { return nil }
        return (all[(index + 1)...] + all[..<index]).first { !findings(in: $0).isEmpty }
    }

    /// How many items the everything deck would show.
    var worthALookCount: Int {
        Set(report.findings.filter { $0.confidence == .review && !$0.category.deletesPermanently }.flatMap { $0.items.map(\.url) }).count
    }

    /// Applies the decisions from the deck in one go. Kept items aren't suggested again.
    func applyReview(trash trashItems: [FileItem], keep keepItems: [FileItem]) async {
        keep(keepItems)
        if trashItems.isEmpty {
            notice = Notice(message: "\(Self.count(keepItems.count)) won't be suggested again.", canUndo: !keepItems.isEmpty)
        } else if Preferences.deleteImmediately {
            // The deck's summary was the confirmation.
            await delete(trashItems)
        } else {
            await trash(trashItems)
        }
    }

    static func count(_ n: Int) -> String {
        n == 1 ? "1 item" : "\(n) items"
    }
}

/// What the Keep or toss deck goes through.
enum ReviewScope: Hashable, Identifiable {
    case category(CleanupCategory)
    /// Everything worth a look, from every category.
    case everything

    var id: Self { self }
}

/// A card in the deck: the item, and where it was found, so a mixed deck can say so.
struct DeckItem: Identifiable {
    let item: FileItem
    let category: CleanupCategory
    let group: String

    var id: URL { item.url }

    static func all(in finding: Finding) -> [DeckItem] {
        finding.items.map { DeckItem(item: $0, category: finding.category, group: finding.title) }
    }
}

/// Animations that step aside when "Reduce motion" is on in System Settings.
enum Motion {
    static var reduced: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    static func animate<Result>(_ animation: Animation = .snappy(duration: 0.3), _ body: () throws -> Result) rethrows -> Result {
        try withAnimation(reduced ? nil : animation, body)
    }
}

enum AppPaths {
    static var supportFolder: URL {
        URL.applicationSupportDirectory.appending(path: "Toss", directoryHint: .isDirectory)
    }

    static var ignoreList: URL {
        supportFolder.appending(path: "ignored.json")
    }
}
