import Foundation

/// Screenshots and screen recordings that have been sitting around for a while.
public struct ScreenshotRule: Rule {
    public let category = CleanupCategory.screenshots
    /// Names macOS and popular tools give screen captures.
    static let namePrefixes = ["Screenshot ", "Screen Shot ", "Screen Recording ", "CleanShot ", "Capture d’écran "]

    public init() {}

    public func run(in context: ScanContext) async throws -> [Finding] {
        var folders = [context.desktop]
        if let folder = context.screenshotFolder, folder.standardizedFileURL != context.desktop.standardizedFileURL {
            folders.append(folder)
        }

        var stills: [FileItem] = []
        var recordings: [FileItem] = []

        for folder in folders {
            for url in try FS.childrenIfExists(of: folder) where !FS.isDirectory(url) && Self.isScreenCapture(url) {
                let kind = MediaKind(url: url)
                guard kind == .image || kind == .video,
                      let taken = FS.firstSeen(url),
                      context.now.timeIntervalSince(taken) > (kind == .video ? 7 * 86_400 : context.staleDownloadAfter)
                else { continue }

                let item = FileItem(url: url, size: FS.allocatedSize(of: url), detail: "Taken \(Describe.relative(taken, to: context.now))")
                if kind == .video { recordings.append(item) } else { stills.append(item) }
            }
        }

        return [
            Finding(
                id: "screenshots.old",
                category: category,
                title: "Screenshots older than \(Describe.period(context.staleDownloadAfter))",
                reason: "Most screenshots are only needed for a moment.",
                confidence: .review,
                items: stills.sorted { $0.name < $1.name }
            ),
            Finding(
                id: "screenshots.recordings",
                category: category,
                title: "Screen recordings",
                reason: "Recordings older than a week. They tend to be large.",
                confidence: .review,
                items: recordings.sorted { $0.size > $1.size }
            ),
        ].filter { !$0.items.isEmpty }
    }

    static func isScreenCapture(_ url: URL) -> Bool {
        let name = url.lastPathComponent
        return namePrefixes.contains(where: name.hasPrefix) || Spotlight.isScreenCapture(url)
    }
}
