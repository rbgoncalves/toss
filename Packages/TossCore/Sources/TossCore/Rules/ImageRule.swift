import Foundation

/// Loose photos and images (not screenshots) left in Downloads or on the Desktop.
public struct ImageRule: Rule {
    public let category = CleanupCategory.images

    public init() {}

    public func run(in context: ScanContext) async throws -> [Finding] {
        let places: [(id: String, title: String, folder: URL)] = [
            ("images.downloads", "Images in Downloads", context.downloads),
            ("images.desktop", "Images on the Desktop", context.desktop),
        ]

        return try places.compactMap { place in
            let items = try FS.childrenIfExists(of: place.folder)
                .filter { !FS.isDirectory($0) && MediaKind(url: $0) == .image && !ScreenshotRule.isScreenCapture($0) }
                .compactMap { url -> FileItem? in
                    guard let added = FS.firstSeen(url),
                          context.now.timeIntervalSince(added) > context.staleDownloadAfter
                    else { return nil }
                    return FileItem(url: url, size: FS.allocatedSize(of: url), detail: "Added \(Describe.relative(added, to: context.now))")
                }
                .sorted { $0.name < $1.name }

            guard !items.isEmpty else { return nil }
            return Finding(
                id: place.id,
                category: category,
                title: place.title,
                reason: "Saved over \(Describe.period(context.staleDownloadAfter)) ago and left here. Keep the ones that matter.",
                confidence: .review,
                items: items
            )
        }
    }
}
