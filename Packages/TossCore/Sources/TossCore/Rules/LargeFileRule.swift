import Foundation

/// Big files in personal folders that haven't been opened for a while, in one list.
public struct LargeFileRule: Rule {
    public let category = CleanupCategory.largeFiles

    public init() {}

    public func run(in context: ScanContext) async throws -> [Finding] {
        let roots = [context.downloads, context.desktop, context.documents, context.movies]
        var items: [FileItem] = []

        for url in try FS.walkFiles(in: roots) {
            guard FS.fileSize(url) >= context.largeFileThreshold, !isCoveredElsewhere(url, context: context) else { continue }
            guard let lastUsed = FS.lastActivity(url), context.now.timeIntervalSince(lastUsed) > context.inactiveAfter else {
                continue
            }
            items.append(FileItem(
                url: url,
                size: FS.allocatedSize(of: url),
                detail: "\(MediaKind(url: url).title) · last used \(Describe.relative(lastUsed, to: context.now))"
            ))
        }

        // One list, biggest first: splitting by kind made lots of one-file groups.
        guard !items.isEmpty else { return [] }
        return [Finding(
            id: "largeFiles.unused",
            category: category,
            title: "Not opened in \(Describe.period(context.inactiveAfter))",
            reason: "Big files you haven't used in a while. Biggest first.",
            confidence: .review,
            items: items.sorted { $0.size > $1.size }
        )]
    }

    /// Installers and archives at the top of Downloads already have their own groups.
    private func isCoveredElsewhere(_ url: URL, context: ScanContext) -> Bool {
        guard url.deletingLastPathComponent().standardizedFileURL == context.downloads.standardizedFileURL else {
            return false
        }
        let kind = MediaKind(url: url)
        return kind == .diskImage || kind == .archive
    }
}
