import Foundation

/// Something that stopped a rule from finishing, such as a folder it may not read.
public struct ScanIssue: Hashable, Sendable {
    public var category: CleanupCategory
    public var message: String
    /// True when macOS refused access. The fix is Full Disk Access or a privacy prompt.
    public var isPermissionDenied: Bool
}

public struct ScanReport: Sendable {
    public var findings: [Finding]
    public var issues: [ScanIssue]

    public static let empty = ScanReport(findings: [], issues: [])

    public init(findings: [Finding], issues: [ScanIssue]) {
        self.findings = findings
        self.issues = issues
    }

    public func findings(in category: CleanupCategory) -> [Finding] {
        findings.filter { $0.category == category }
    }

    public func totalSize(in category: CleanupCategory) -> Int64 {
        findings(in: category).flatMap(\.items).totalSize
    }

    public var totalSize: Int64 {
        findings.flatMap(\.items).totalSize
    }

    /// Space that could be freed, split into safe and worth a look, with each file counted once:
    /// a photo can be both an old image and a duplicate. A file that's safe anywhere counts as safe.
    /// The Trash isn't counted.
    public var freeableSize: (safe: Int64, review: Int64) {
        var safe: [URL: Int64] = [:], review: [URL: Int64] = [:]
        for finding in findings where finding.category != .trash {
            for item in finding.items {
                if finding.confidence == .safe { safe[item.url] = item.size } else { review[item.url] = item.size }
            }
        }
        let reviewOnly = review.filter { safe[$0.key] == nil }
        return (safe.values.reduce(0, +), reviewOnly.values.reduce(0, +))
    }

    /// The report without these items, e.g. after they were moved to the Trash.
    public func removing(_ urls: Set<URL>) -> ScanReport {
        var copy = self
        copy.findings = findings.compactMap { finding in
            var finding = finding
            finding.items.removeAll { urls.contains($0.url) }
            return finding.items.isEmpty ? nil : finding
        }
        return copy
    }
}

/// What one rule produced.
public struct RuleOutcome: Sendable {
    public var category: CleanupCategory
    public var findings: [Finding]
    public var issue: ScanIssue?
}

public struct CleanupScanner: Sendable {
    public var rules: [any Rule]

    public static var defaultRules: [any Rule] {
        [
            ScreenshotRule(), ImageRule(), LargeFileRule(), DuplicateRule(),
            InstallerRule(), ArchiveRule(), AppRule(), DevCacheRule(),
            PhotoLibraryRule(.libraryScreenshots), PhotoLibraryRule(.librarySimilar), PhotoLibraryRule(.libraryVideos),
            TrashRule(),
        ]
    }

    public init(rules: [any Rule] = CleanupScanner.defaultRules) {
        self.rules = rules
    }

    /// Runs every rule in parallel and delivers each one's result as soon as it's ready,
    /// so quick groups show up while slow ones (duplicates, large files) keep going.
    public func outcomes(_ context: ScanContext, ignoring ignoreList: IgnoreList = IgnoreList()) -> AsyncStream<RuleOutcome> {
        let rules = self.rules
        return AsyncStream { continuation in
            let task = Task {
                await withTaskGroup(of: RuleOutcome.self) { group in
                    for rule in rules {
                        group.addTask { await Self.run(rule, in: context, ignoring: ignoreList) }
                    }
                    for await outcome in group {
                        continuation.yield(outcome)
                    }
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    /// Runs every rule and waits for all of them.
    public func scan(_ context: ScanContext, ignoring ignoreList: IgnoreList = IgnoreList()) async -> ScanReport {
        var findings: [Finding] = []
        var issues: [ScanIssue] = []
        for await outcome in outcomes(context, ignoring: ignoreList) {
            findings += outcome.findings
            if let issue = outcome.issue { issues.append(issue) }
        }
        return ScanReport(findings: Self.sorted(findings), issues: issues)
    }

    /// Category order, then safe before review, then biggest first.
    public static func sorted(_ findings: [Finding]) -> [Finding] {
        let order = Dictionary(uniqueKeysWithValues: CleanupCategory.allCases.enumerated().map { ($1, $0) })
        return findings.sorted {
            if $0.category != $1.category { return order[$0.category]! < order[$1.category]! }
            if $0.confidence != $1.confidence { return $0.confidence == .safe }
            return $0.totalSize > $1.totalSize
        }
    }

    static func run(_ rule: any Rule, in context: ScanContext, ignoring ignoreList: IgnoreList) async -> RuleOutcome {
        do {
            let findings = try await rule.run(in: context).compactMap(ignoreList.applied(to:))
            return RuleOutcome(category: rule.category, findings: findings, issue: nil)
        } catch {
            return RuleOutcome(category: rule.category, findings: [], issue: ScanIssue(
                category: rule.category,
                message: error.localizedDescription,
                isPermissionDenied: isPermissionError(error)
            ))
        }
    }

    static func isPermissionError(_ error: any Error) -> Bool {
        let nsError = error as NSError
        if nsError.domain == NSCocoaErrorDomain, nsError.code == NSFileReadNoPermissionError { return true }
        if nsError.domain == NSPOSIXErrorDomain, [Int(EPERM), Int(EACCES)].contains(nsError.code) { return true }
        if let underlying = nsError.userInfo[NSUnderlyingErrorKey] as? NSError {
            return isPermissionError(underlying)
        }
        return false
    }
}
