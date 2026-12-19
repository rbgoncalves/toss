import Foundation

/// Apps nobody has opened in a long time. Only the app itself is suggested: its settings stay,
/// so reinstalling it later picks up where you left off.
public struct AppRule: Rule {
    public let category = CleanupCategory.apps

    public init() {}

    public func run(in context: ScanContext) async throws -> [Finding] {
        var items: [FileItem] = []

        for app in Self.appBundles(in: context.applicationFolders) {
            let info = Self.info(of: app)
            guard let id = info.bundleIdentifier,
                  !id.hasPrefix("com.apple."),
                  !context.protectedBundleIdentifiers.contains(id),
                  let lastUsed = FS.lastActivity(app),
                  context.now.timeIntervalSince(lastUsed) > context.unusedAppAfter
            else { continue }

            let opened = FS.openedDate(app) == nil
                ? "Not opened since it was installed \(Describe.relative(lastUsed, to: context.now))"
                : "Last opened \(Describe.relative(lastUsed, to: context.now))"
            let source = Self.isFromAppStore(app) ? "App Store: download it again any time" : nil
            items.append(FileItem(
                url: app,
                size: FS.allocatedSize(of: app),
                detail: [opened, source].compactMap { $0 }.joined(separator: " · "),
                title: info.name ?? app.deletingPathExtension().lastPathComponent
            ))
        }

        guard !items.isEmpty else { return [] }
        return [Finding(
            id: "apps.unused",
            category: category,
            title: "Not opened in \(Describe.period(context.unusedAppAfter))",
            reason: "Only the app goes. Its settings stay, so reinstalling it picks up where you left off.",
            confidence: .review,
            items: items.sorted { $0.size > $1.size }
        )]
    }

    /// `.app` bundles at the top of each folder and one level down (vendor folders such as `Adobe`).
    static func appBundles(in folders: [URL]) -> [URL] {
        var apps: [URL] = []
        for folder in folders {
            for child in (try? FS.children(of: folder)) ?? [] {
                if child.pathExtension == "app" {
                    apps.append(child)
                } else if FS.isDirectory(child), !FS.isSymbolicLink(child) {
                    apps += ((try? FS.children(of: child)) ?? []).filter { $0.pathExtension == "app" }
                }
            }
        }
        return apps
    }

    static func info(of app: URL) -> (bundleIdentifier: String?, name: String?) {
        let plist = app.appending(path: "Contents/Info.plist")
        guard let data = try? Data(contentsOf: plist),
              let info = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        else { return (nil, nil) }
        let name = (info["CFBundleDisplayName"] as? String) ?? (info["CFBundleName"] as? String)
        return (info["CFBundleIdentifier"] as? String, name)
    }

    static func isFromAppStore(_ app: URL) -> Bool {
        FS.exists(app.appending(path: "Contents/_MASReceipt/receipt"))
    }
}
