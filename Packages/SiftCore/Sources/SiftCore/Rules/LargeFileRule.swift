import Foundation

/// Big files in personal folders that haven't been opened for months, grouped by kind.
public struct LargeFileRule: Rule {
    public let category = CleanupCategory.largeFiles

    public init() {}

    public func run(in context: ScanContext) async throws -> [Finding] {
        let roots = [context.downloads, context.desktop, context.documents, context.movies]
        var byKind: [MediaKind: [FileItem]] = [:]

        for url in try FS.walkFiles(in: roots) {
            guard FS.fileSize(url) >= context.largeFileThreshold, !isCoveredElsewhere(url, context: context) else { continue }
            guard let lastUsed = FS.lastActivity(url), context.now.timeIntervalSince(lastUsed) > context.inactiveAfter else {
                continue
            }
            let item = FileItem(
                url: url,
                size: FS.allocatedSize(of: url),
                detail: "\(url.deletingLastPathComponent().lastPathComponent) · last used \(Describe.relative(lastUsed, to: context.now))"
            )
            byKind[MediaKind(url: url), default: []].append(item)
        }

        let groups: [(MediaKind, String)] = [
            (.video, "Videos"),
            (.diskImage, "Disk images"),
            (.archive, "Archives"),
            (.image, "Images"),
            (.document, "Documents"),
            (.other, "Other files"),
        ]
        return groups.compactMap { kind, title in
            guard let items = byKind[kind], !items.isEmpty else { return nil }
            return Finding(
                id: "largeFiles.\(kind.rawValue)",
                category: category,
                title: title,
                reason: "Not opened in over 3 months.",
                confidence: .review,
                items: items.sorted { $0.size > $1.size }
            )
        }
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
