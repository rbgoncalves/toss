import CryptoKit
import Foundation

/// Copies: files with byte-for-byte identical contents, photos that look nearly the same,
/// and attachments Mail saved when they were opened. One of each is always kept and never listed.
public struct DuplicateRule: Rule {
    public let category = CleanupCategory.duplicates
    /// Small files aren't worth the hashing time or the decision.
    var minimumSize: Int64 = 512 * 1024

    public init() {}

    public func run(in context: ScanContext) async throws -> [Finding] {
        let roots = [context.downloads, context.desktop, context.documents, context.pictures, context.movies]
        let files = try FS.walkFiles(in: roots)

        let bySize = Dictionary(grouping: files) { FS.fileSize($0) }
            .filter { $0.key >= minimumSize && $0.value.count > 1 }

        var copies: [FileItem] = []
        for (_, sameSize) in bySize {
            // Cheap pass on the first 64 KB, then a full hash only where those agree.
            for candidates in Self.group(sameSize, by: { Self.hash($0, limit: 64 * 1024) }) {
                for identical in Self.group(candidates, by: { Self.hash($0, limit: nil) }) {
                    let keeper = Self.keeper(of: identical, context: context)
                    for url in identical where url != keeper {
                        copies.append(FileItem(
                            url: url,
                            size: FS.allocatedSize(of: url),
                            detail: Self.detail(keeper: keeper),
                            keptCopy: keeper
                        ))
                    }
                }
            }
        }

        let listed = Set(copies.map(\.url))
        let photos = files.filter { MediaKind(url: $0) == .image && !listed.contains($0) }
        let similar = await SimilarPhotos.copies(among: photos, context: context)

        return [
            Finding(
                id: "duplicates.exact",
                category: category,
                title: "Exact copies",
                reason: "Identical contents. The copy outside Downloads, or the oldest one, stays.",
                confidence: .safe,
                items: copies.sorted { $0.size > $1.size }
            ),
            Finding(
                id: "duplicates.similar",
                category: category,
                title: "Similar photos",
                reason: "Shots that look nearly the same, taken minutes apart. The sharpest of each set stays.",
                confidence: .review,
                items: similar
            ),
            Finding(
                id: "duplicates.mail",
                category: category,
                title: "Attachments Mail saved",
                reason: "Copies Mail made when you opened attachments. The originals stay in your email.",
                confidence: .safe,
                items: Self.mailDownloads(in: context)
            ),
        ].filter { !$0.items.isEmpty }
    }

    /// Everything in Mail Downloads. It needs Full Disk Access; without it there's simply nothing to list.
    static func mailDownloads(in context: ScanContext) -> [FileItem] {
        let folders = (try? FS.childrenIfExists(of: context.mailDownloads)) ?? []
        return folders.flatMap { folder -> [URL] in
            FS.isDirectory(folder) && !FS.isPackage(folder) ? ((try? FS.children(of: folder)) ?? []) : [folder]
        }
        .filter { !$0.lastPathComponent.hasPrefix(".") }
        .map { url in
            FileItem(
                url: url,
                size: FS.allocatedSize(of: url),
                detail: FS.firstSeen(url).map { "Opened from Mail \(Describe.relative($0, to: context.now))" } ?? "Opened from Mail"
            )
        }
        .sorted { $0.size > $1.size }
    }

    /// "Same as Invoice.pdf in Documents"
    public static func detail(keeper: URL) -> String {
        "Same as \(keeper.lastPathComponent) in \(keeper.deletingLastPathComponent().lastPathComponent)"
    }

    /// Groups of two or more URLs that share a key.
    static func group(_ urls: [URL], by key: (URL) -> String?) -> [[URL]] {
        Dictionary(grouping: urls.compactMap { url in key(url).map { ($0, url) } }, by: \.0)
            .values
            .map { $0.map(\.1) }
            .filter { $0.count > 1 }
    }

    /// The copy to keep: not in Downloads, then without a "copy" or "(1)" style name, then the oldest.
    static func keeper(of urls: [URL], context: ScanContext) -> URL {
        if let preferred = urls.first(where: { context.preferredKeepers.contains($0.standardizedFileURL) }) {
            return preferred
        }
        let downloads = context.downloads.standardizedFileURL.path
        func score(_ url: URL) -> (Int, Int, Date) {
            let inDownloads = url.standardizedFileURL.path.hasPrefix(downloads) ? 1 : 0
            let name = url.deletingPathExtension().lastPathComponent.lowercased()
            let looksLikeCopy = name.hasSuffix(" copy") || name.range(of: #"[ (]\d+\)?$"#, options: .regularExpression) != nil ? 1 : 0
            return (inDownloads, looksLikeCopy, FS.firstSeen(url) ?? .distantFuture)
        }
        return urls.min { score($0) < score($1) }!
    }

    static func hash(_ url: URL, limit: Int?) -> String? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        var hasher = SHA256()
        var remaining = limit ?? .max
        while remaining > 0 {
            guard let chunk = try? handle.read(upToCount: min(1 << 20, remaining)), !chunk.isEmpty else { break }
            hasher.update(data: chunk)
            remaining -= chunk.count
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }
}
