import Foundation

/// Archives in Downloads that were already extracted, or that sat untouched for a while.
public struct ArchiveRule: Rule {
    public let category = CleanupCategory.archives
    /// Longest first, so ".tar.gz" wins over ".gz".
    static let suffixes = [".tar.gz", ".tar.bz2", ".tar.xz", ".tgz", ".zip", ".tar", ".rar", ".7z", ".gz", ".bz2", ".xz"]

    public init() {}

    public func run(in context: ScanContext) async throws -> [Finding] {
        var extracted: [FileItem] = []
        var stale: [FileItem] = []

        for url in try FS.childrenIfExists(of: context.downloads) where !FS.isDirectory(url) {
            guard let base = Self.baseName(of: url.lastPathComponent) else { continue }
            let folder = url.deletingLastPathComponent()

            if let output = [base, base + ".app"]
                .map({ folder.appending(path: $0) })
                .first(where: FS.exists)
            {
                extracted.append(FileItem(
                    url: url,
                    size: FS.allocatedSize(of: url),
                    detail: "Extracted to \(output.lastPathComponent)"
                ))
            } else if let added = FS.firstSeen(url),
                      context.now.timeIntervalSince(added) > context.staleDownloadAfter
            {
                stale.append(FileItem(
                    url: url,
                    size: FS.allocatedSize(of: url),
                    detail: "Downloaded \(Describe.relative(added, to: context.now)), never extracted"
                ))
            }
        }

        return [
            Finding(
                id: "archives.extracted",
                category: category,
                title: "Already extracted",
                reason: "Its contents sit next to it in Downloads.",
                confidence: .safe,
                items: extracted
            ),
            Finding(
                id: "archives.stale",
                category: category,
                title: "Old and never extracted",
                reason: "Downloaded over \(Describe.period(context.staleDownloadAfter)) ago and never opened up.",
                confidence: .review,
                items: stale
            ),
        ].filter { !$0.items.isEmpty }
    }

    /// "Foo.tar.gz" → "Foo"; nil when the name is not an archive.
    static func baseName(of fileName: String) -> String? {
        let lower = fileName.lowercased()
        guard let suffix = suffixes.first(where: { lower.hasSuffix($0) }) else { return nil }
        let base = String(fileName.dropLast(suffix.count))
        return base.isEmpty ? nil : base
    }
}
