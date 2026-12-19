import Foundation

/// `.dmg` and `.pkg` files in Downloads, split by whether the app they install is already present.
public struct InstallerRule: Rule {
    public let category = CleanupCategory.installers
    static let extensions: Set<String> = ["dmg", "pkg", "mpkg"]

    public init() {}

    public func run(in context: ScanContext) async throws -> [Finding] {
        let installers = try FS.childrenIfExists(of: context.downloads)
            .filter { Self.extensions.contains($0.pathExtension.lowercased()) }
        let macOS = Self.macOSInstallers(in: context)
        guard !installers.isEmpty || !macOS.isEmpty else { return [] }

        let apps = InstalledApps(folders: context.applicationFolders)
        var installed: [FileItem] = []
        var notInstalled: [FileItem] = []

        for url in installers {
            let size = FS.allocatedSize(of: url)
            if let app = apps.match(installerFileName: url.lastPathComponent) {
                installed.append(FileItem(url: url, size: size, detail: "Matches \(app)"))
            } else {
                notInstalled.append(FileItem(url: url, size: size, detail: Self.usage(of: url, now: context.now)))
            }
        }

        return [
            Finding(
                id: "installers.macOS",
                category: category,
                title: "macOS installers",
                reason: "For a macOS you already have or have moved past. The App Store has it if you ever need it again.",
                confidence: .safe,
                items: macOS
            ),
            Finding(
                id: "installers.installed",
                category: category,
                title: "Apps already installed",
                reason: "A matching app is in your Applications folder.",
                confidence: .safe,
                items: installed
            ),
            Finding(
                id: "installers.notInstalled",
                category: category,
                title: "Not installed",
                reason: "No matching app found. Check before removing.",
                confidence: .review,
                items: notInstalled
            ),
        ].filter { !$0.items.isEmpty }
    }

    /// macOS names and their version numbers, for "Install macOS Ventura.app" and the like.
    static let macOSVersions: [String: Int] = [
        "yosemite": 10, "el capitan": 10, "sierra": 10, "high sierra": 10, "mojave": 10, "catalina": 10,
        "big sur": 11, "monterey": 12, "ventura": 13, "sonoma": 14, "sequoia": 15, "tahoe": 26,
    ]

    /// "Install macOS …" apps for the running version or an older one. A newer one is kept: it's an upgrade waiting.
    static func macOSInstallers(in context: ScanContext) -> [FileItem] {
        AppRule.appBundles(in: context.applicationFolders).compactMap { app in
            let name = app.deletingPathExtension().lastPathComponent
            guard name.lowercased().hasPrefix("install macos ") || name.lowercased().hasPrefix("install os x ") else { return nil }
            let release = name.lowercased()
                .replacingOccurrences(of: "install macos ", with: "")
                .replacingOccurrences(of: "install os x ", with: "")
            guard let version = macOSVersions[release], version <= context.systemMajorVersion else { return nil }
            let same = version == context.systemMajorVersion
            return FileItem(
                url: app,
                size: FS.allocatedSize(of: app),
                detail: same ? "The macOS this Mac runs" : "Older than the macOS this Mac runs",
                title: name
            )
        }
        .sorted { $0.size > $1.size }
    }

    static func usage(of url: URL, now: Date) -> String {
        let added = FS.firstSeen(url)
        let opened = FS.openedDate(url).map { "Opened \(Describe.relative($0, to: now))" } ?? "Never opened"
        guard let added else { return opened }
        return "\(opened) · downloaded \(Describe.relative(added, to: now))"
    }
}

/// Apps found in the Applications folders, matched against installer file names.
public struct InstalledApps: Sendable {
    struct App: Sendable {
        var name: String
        var key: String
    }

    let apps: [App]

    public init(appNames: [String]) {
        apps = appNames.map { App(name: $0, key: NameKey.app($0)) }.filter { !$0.key.isEmpty }
    }

    /// Reads `.app` bundles at the top of each folder and one level down (e.g. `Utilities`, vendor folders).
    public init(folders: [URL]) {
        var names: [String] = []
        for folder in folders {
            for child in (try? FS.children(of: folder)) ?? [] {
                if child.pathExtension == "app" {
                    names.append(child.deletingPathExtension().lastPathComponent)
                } else if FS.isDirectory(child) {
                    for nested in (try? FS.children(of: child)) ?? [] where nested.pathExtension == "app" {
                        names.append(nested.deletingPathExtension().lastPathComponent)
                    }
                }
            }
        }
        self.init(appNames: names)
    }

    /// The installed app this installer is for, if any.
    public func match(installerFileName: String) -> String? {
        let key = NameKey.installer(installerFileName)
        guard !key.isEmpty else { return nil }
        if let exact = apps.first(where: { $0.key == key }) { return exact.name }
        // "zoom" → "zoom.us", "visualstudiocode" ← "visualstudiocodeinsiders" etc.
        if key.count >= 4, let app = apps.first(where: { $0.key.hasPrefix(key) }) { return app.name }
        if let app = apps.first(where: { $0.key.count >= 4 && key.hasPrefix($0.key) }) { return app.name }
        return nil
    }
}

/// Turns app and installer names into comparable keys: lowercase letters and digits only.
enum NameKey {
    /// Words that say how something is packaged, not what it is.
    static let noise: Set<String> = [
        "install", "installer", "setup", "mac", "macos", "osx", "os", "darwin", "universal",
        "arm", "arm64", "aarch64", "x64", "x86", "intel", "apple", "silicon", "applesilicon",
        "latest", "release", "stable", "signed", "dmg", "pkg",
    ]

    static func app(_ name: String) -> String {
        name.lowercased().filter { $0.isLetter || $0.isNumber }
    }

    /// "Slack-4.41.105-macOS.dmg" → "slack", "Install Docker.dmg" → "docker".
    static func installer(_ fileName: String) -> String {
        let base = (fileName as NSString).deletingPathExtension
        let tokens = base.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map { $0.lowercased() }

        var kept: [String] = []
        for token in tokens {
            let isVersion = token.first?.isNumber == true
                || (token.hasPrefix("v") && token.dropFirst().first?.isNumber == true)
            if isVersion { break }
            if noise.contains(token) {
                if kept.isEmpty { continue } else { break }
            }
            kept.append(token)
        }
        return kept.joined()
    }
}
