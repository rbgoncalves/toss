import Foundation

/// A top-level group in the sidebar. Each rule fills exactly one category.
public enum CleanupCategory: String, CaseIterable, Codable, Sendable, Identifiable {
    case screenshots
    case images
    case largeFiles
    case duplicates
    case installers
    case archives
    case apps
    case devCaches
    case libraryScreenshots
    case librarySimilar
    case libraryVideos
    case trash

    public enum Section: String, CaseIterable, Sendable {
        case files = "Files"
        case developer = "Developer"
        case photos = "Photos library"
        case trash = "Trash"
    }

    public var section: Section {
        switch self {
        case .devCaches: .developer
        case .libraryScreenshots, .librarySimilar, .libraryVideos: .photos
        case .trash: .trash
        default: .files
        }
    }

    /// Items here are already in the Trash: the only way forward is deleting them for good.
    public var deletesPermanently: Bool {
        self == .trash
    }

    /// Items are pictures or videos, so they're shown as thumbnails.
    public var isVisual: Bool {
        self == .screenshots || self == .images || section == .photos
    }

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .screenshots: "Screenshots"
        case .images: "Images"
        case .largeFiles: "Large files"
        case .duplicates: "Duplicates"
        case .installers: "Installers"
        case .archives: "Archives"
        case .apps: "Apps"
        case .devCaches: "Dev caches"
        case .libraryScreenshots: "Screenshots"
        case .librarySimilar: "Similar shots"
        case .libraryVideos: "Large videos"
        case .trash: "Trash"
        }
    }

    public var summary: String {
        switch self {
        case .screenshots: "Screenshots and screen recordings on your Desktop"
        case .images: "Loose photos and images in Downloads and on the Desktop"
        case .largeFiles: "Big files you haven't opened in months"
        case .duplicates: "Files you have more than once, and photos that look the same"
        case .installers: "Installers for apps and macOS you already have"
        case .archives: "Zip and tar files in Downloads"
        case .apps: "Apps you haven't opened in a long time"
        case .devCaches: "Build output, package caches and dependencies"
        case .libraryScreenshots: "Old screenshots in your Photos library"
        case .librarySimilar: "Photos in your library that look the same"
        case .libraryVideos: "The biggest videos in your Photos library"
        case .trash: "Moving files to the Trash frees nothing until they're deleted from it"
        }
    }

    /// SF Symbol name.
    public var systemImage: String {
        switch self {
        case .screenshots: "camera.viewfinder"
        case .images: "photo.on.rectangle"
        case .largeFiles: "externaldrive"
        case .duplicates: "square.on.square"
        case .installers: "shippingbox"
        case .archives: "doc.zipper"
        case .apps: "square.grid.2x2"
        case .devCaches: "hammer"
        case .libraryScreenshots: "camera.viewfinder"
        case .librarySimilar: "square.stack"
        case .libraryVideos: "video"
        case .trash: "trash"
        }
    }
}

/// How sure Toss is that a finding can go.
public enum Confidence: String, Codable, Sendable {
    /// Redundant or rebuildable. Selected for removal by default.
    case safe
    /// Probably clutter, but a person should look first. Not selected by default.
    case review
}

/// One file or folder that a rule suggests removing.
public struct FileItem: Hashable, Sendable, Identifiable {
    public var url: URL
    /// Allocated size on disk, in bytes.
    public var size: Int64
    /// Why this particular item was flagged, e.g. "Matches Firefox".
    public var detail: String?
    /// For a duplicate: the identical copy that stays.
    public var keptCopy: URL?
    /// A friendlier name than the file's own, e.g. "npm cache" for `~/.npm/_cacache`.
    public var title: String?

    public var id: URL { url }
    public var name: String { title ?? url.lastPathComponent }

    public init(url: URL, size: Int64, detail: String? = nil, keptCopy: URL? = nil, title: String? = nil) {
        self.url = url
        self.size = size
        self.detail = detail
        self.keptCopy = keptCopy
        self.title = title
    }
}

/// A sub-group inside a category that shares one reason, and is acted on in bulk.
public struct Finding: Hashable, Sendable, Identifiable {
    /// Stable across scans, e.g. "installers.installed".
    public var id: String
    public var category: CleanupCategory
    public var title: String
    public var reason: String
    public var confidence: Confidence
    public var items: [FileItem]

    public var totalSize: Int64 { items.totalSize }

    public init(
        id: String,
        category: CleanupCategory,
        title: String,
        reason: String,
        confidence: Confidence,
        items: [FileItem]
    ) {
        self.id = id
        self.category = category
        self.title = title
        self.reason = reason
        self.confidence = confidence
        self.items = items
    }
}

extension Collection<FileItem> {
    public var totalSize: Int64 { reduce(0) { $0 + $1.size } }
}
