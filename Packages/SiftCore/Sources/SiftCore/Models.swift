import Foundation

/// A top-level group in the sidebar. Each rule fills exactly one category.
public enum CleanupCategory: String, CaseIterable, Codable, Sendable, Identifiable {
    case screenshots
    case images
    case largeFiles
    case duplicates
    case installers
    case archives
    case devCaches

    public enum Section: String, CaseIterable, Sendable {
        case files = "Files"
        case developer = "Developer"
    }

    public var section: Section {
        self == .devCaches ? .developer : .files
    }

    /// Items are pictures or videos, so they're shown as thumbnails.
    public var isVisual: Bool {
        self == .screenshots || self == .images
    }

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .screenshots: "Screenshots"
        case .images: "Photos and images"
        case .largeFiles: "Large files"
        case .duplicates: "Duplicates"
        case .installers: "Installers"
        case .archives: "Archives"
        case .devCaches: "Developer caches"
        }
    }

    public var summary: String {
        switch self {
        case .screenshots: "Screenshots and screen recordings on your Desktop"
        case .images: "Loose photos and images in Downloads and on the Desktop"
        case .largeFiles: "Big files you haven't opened in months"
        case .duplicates: "Files with identical contents in more than one place"
        case .installers: "Disk images and packages in Downloads"
        case .archives: "Zip and tar files in Downloads"
        case .devCaches: "Build output, package caches and dependencies"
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
        case .devCaches: "hammer"
        }
    }
}

/// How sure Sift is that a finding can go.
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

    public var id: URL { url }
    public var name: String { url.lastPathComponent }

    public init(url: URL, size: Int64, detail: String? = nil) {
        self.url = url
        self.size = size
        self.detail = detail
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
