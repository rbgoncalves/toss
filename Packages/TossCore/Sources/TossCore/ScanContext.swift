import Foundation

/// Everything a rule needs to know about the machine. Tests and the demo mode build one around a fake home folder.
public struct ScanContext: Sendable {
    public var home: URL
    public var downloads: URL
    public var desktop: URL
    public var documents: URL
    public var pictures: URL
    public var movies: URL
    /// The user's Trash. Demo homes have their own, so testing never touches the real one.
    public var trash: URL
    /// Where macOS saves screenshots, when it isn't the Desktop.
    public var screenshotFolder: URL?
    public var applicationFolders: [URL]
    /// Folders searched for code projects (for stale `node_modules` and virtualenvs).
    public var projectRoots: [URL]
    public var now: Date
    /// A project or file with no activity for this long counts as inactive.
    public var inactiveAfter: TimeInterval = 90 * 86_400
    /// Downloads, screenshots and images are suggested once they are this old.
    public var staleDownloadAfter: TimeInterval = 30 * 86_400
    /// Duplicates the person chose to keep over the copy Toss would have kept.
    public var preferredKeepers: Set<URL> = []
    /// Files at least this big (in bytes) count as large.
    public var largeFileThreshold: Int64 = 200_000_000
    /// Apps not opened for this long are suggested.
    public var unusedAppAfter: TimeInterval = 180 * 86_400
    /// Apps never suggested, such as Toss itself.
    public var protectedBundleIdentifiers: Set<String> = []
    /// The macOS major version running, e.g. 15. Installers for it or older are no longer needed.
    public var systemMajorVersion = ProcessInfo.processInfo.operatingSystemVersion.majorVersion
    /// The Photos library, once the person connected it. Nil until then: Toss doesn't look.
    public var photoLibrary: (any PhotoLibrary)?

    /// Where Finder keeps local iPhone and iPad backups.
    public var deviceBackups: URL {
        home.appending(path: "Library/Application Support/MobileSync/Backup", directoryHint: .isDirectory)
    }

    /// Where Mail puts a copy of each attachment you open. The original stays in the message.
    public var mailDownloads: URL {
        home.appending(path: "Library/Containers/com.apple.mail/Data/Library/Mail Downloads", directoryHint: .isDirectory)
    }

    public init(
        home: URL,
        applicationFolders: [URL],
        projectRoots: [URL],
        screenshotFolder: URL? = nil,
        now: Date = .now
    ) {
        self.home = home
        downloads = home.appending(path: "Downloads", directoryHint: .isDirectory)
        desktop = home.appending(path: "Desktop", directoryHint: .isDirectory)
        documents = home.appending(path: "Documents", directoryHint: .isDirectory)
        pictures = home.appending(path: "Pictures", directoryHint: .isDirectory)
        movies = home.appending(path: "Movies", directoryHint: .isDirectory)
        trash = home.appending(path: ".Trash", directoryHint: .isDirectory)
        self.screenshotFolder = screenshotFolder
        self.applicationFolders = applicationFolders
        self.projectRoots = projectRoots
        self.now = now
    }

    /// The current user's real folders, or, with `home`, a stand-in home folder such as the demo one.
    public static func live(home customHome: URL? = nil, now: Date = .now) -> ScanContext {
        let home = customHome ?? FileManager.default.homeDirectoryForCurrentUser
        let projectFolderNames = [
            "Developer", "Projects", "Code", "src", "dev", "repos", "git", "workspace",
            "Documents/GitHub", "Documents/Projects", "Documents/Code",
        ]
        var seen = Set<String>()
        let projectRoots = projectFolderNames
            .map { home.appending(path: $0, directoryHint: .isDirectory) }
            .filter { FS.isDirectory($0) }
            // APFS is case-insensitive by default, so "Code" and "code" are one folder.
            .filter { seen.insert($0.resolvingSymlinksInPath().path.lowercased()).inserted }

        guard customHome == nil else {
            return ScanContext(
                home: home,
                applicationFolders: [home.appending(path: "Applications", directoryHint: .isDirectory)],
                projectRoots: projectRoots,
                now: now
            )
        }
        return ScanContext(
            home: home,
            applicationFolders: [
                URL(filePath: "/Applications", directoryHint: .isDirectory),
                home.appending(path: "Applications", directoryHint: .isDirectory),
            ],
            projectRoots: projectRoots,
            screenshotFolder: systemScreenshotFolder(),
            now: now
        )
    }

    /// The folder set in the Screenshot app's Options, if it isn't the Desktop.
    static func systemScreenshotFolder() -> URL? {
        guard let path = UserDefaults(suiteName: "com.apple.screencapture")?.string(forKey: "location") else {
            return nil
        }
        let url = URL(filePath: (path as NSString).expandingTildeInPath, directoryHint: .isDirectory)
        return FS.isDirectory(url) ? url : nil
    }
}
