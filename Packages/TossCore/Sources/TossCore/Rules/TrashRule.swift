import Foundation

/// What's sitting in the Trash. Moving a file there frees no space until it's deleted from it.
public struct TrashRule: Rule {
    public let category = CleanupCategory.trash

    public init() {}

    public func run(in context: ScanContext) async throws -> [Finding] {
        // Finder's own bookkeeping files aren't something you trashed.
        let bookkeeping: Set<String> = [".DS_Store", ".localized"]
        let items = try FS.childrenIfExists(of: context.trash)
            .filter { !bookkeeping.contains($0.lastPathComponent) }
            .map { url in
            let size = FS.isDirectory(url) ? FS.allocatedSize(of: url) : FS.fileSize(url)
            let trashedOn = FS.dateAdded(url) ?? FS.modificationDate(url)
            return FileItem(url: url, size: size, detail: trashedOn.map { "Trashed \(Describe.relative($0, to: context.now))" })
        }
        guard !items.isEmpty else { return [] }
        return [Finding(
            id: "trash.items",
            category: category,
            title: "In the Trash",
            reason: "Deleting them frees the space. This can't be undone.",
            confidence: .review,
            items: items.sorted { $0.size > $1.size }
        )]
    }
}
