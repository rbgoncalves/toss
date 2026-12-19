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
        return [
            Finding(
                id: "largeFiles.unused",
                category: category,
                title: "Not opened in \(Describe.period(context.inactiveAfter))",
                reason: "Big files you haven't used in a while. Biggest first.",
                confidence: .review,
                items: items.sorted { $0.size > $1.size }
            ),
            Finding(
                id: "largeFiles.deviceBackups",
                category: category,
                title: "iPhone and iPad backups",
                reason: "Local backups made by Finder. Not needed if the device backs up to iCloud, or if it's gone.",
                confidence: .review,
                items: Self.deviceBackups(in: context)
            ),
        ].filter { !$0.items.isEmpty }
    }

    /// Finder backups not updated in a while. A recent one may be the only backup, so it's left alone.
    /// The folder needs Full Disk Access; without it there's simply nothing to list.
    static func deviceBackups(in context: ScanContext) -> [FileItem] {
        let backups = (try? FS.childrenIfExists(of: context.deviceBackups)) ?? []
        return backups.compactMap { backup in
            guard FS.isDirectory(backup) else { return nil }
            let info = (try? Data(contentsOf: backup.appending(path: "Info.plist")))
                .flatMap { try? PropertyListSerialization.propertyList(from: $0, format: nil) as? [String: Any] } ?? [:]
            guard let last = info["Last Backup Date"] as? Date ?? FS.modificationDate(backup),
                  context.now.timeIntervalSince(last) > context.inactiveAfter else { return nil }
            let device = info["Device Name"] as? String ?? info["Display Name"] as? String
            return FileItem(
                url: backup,
                size: FS.allocatedSize(of: backup),
                detail: "Last backed up \(Describe.relative(last, to: context.now))",
                title: device.map { "\($0) backup" } ?? "Device backup"
            )
        }
        .sorted { $0.size > $1.size }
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
