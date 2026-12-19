import CoreGraphics
import Foundation
import ImageIO

/// One photo or video in a Photos library.
public struct LibraryAsset: Hashable, Sendable {
    public enum Kind: Sendable {
        case photo, screenshot, video
    }

    /// A `photos-library:` address for an asset Photos manages, or a file URL for a stand-in library.
    public var url: URL
    public var kind: Kind
    public var created: Date
    public var pixels: Int
    public var isFavorite: Bool

    public init(url: URL, kind: Kind, created: Date, pixels: Int, isFavorite: Bool = false) {
        self.url = url
        self.kind = kind
        self.created = created
        self.pixels = pixels
        self.isFavorite = isFavorite
    }
}

/// Where the photos and videos come from: Photos, through PhotoKit, in the app;
/// a plain folder in the demo and in tests.
public protocol PhotoLibrary: Sendable {
    /// Everything in the library, without file names or sizes, which are slower to get.
    func assets() async throws -> [LibraryAsset]
    /// The original's file name and size, looked up only for the items Toss lists.
    func file(of asset: LibraryAsset) async -> (name: String, size: Int64)
    /// A small version of a photo, for comparing it with others. Nil when it isn't on this Mac.
    func image(of asset: LibraryAsset, maxPixelSize: Int) async -> CGImage?
}

extension URL {
    public static let libraryAssetScheme = "photos-library"

    /// The address of an asset Photos manages, from its local identifier.
    public init(libraryAsset identifier: String) {
        var components = URLComponents()
        components.scheme = Self.libraryAssetScheme
        components.path = identifier
        self = components.url!
    }

    /// The local identifier, when this is the address of an asset Photos manages.
    public var libraryAssetIdentifier: String? {
        scheme == Self.libraryAssetScheme ? URLComponents(url: self, resolvingAgainstBaseURL: false)?.path : nil
    }
}

/// A folder that stands in for a Photos library: the demo's, and the tests'.
/// Screenshots are told apart by name, like the files Toss finds elsewhere.
public struct FolderPhotoLibrary: PhotoLibrary {
    public var folder: URL
    /// Kept by Toss in a stand-in library: here no file is ever really removed, only moved aside.
    public var recentlyDeleted: URL { folder.appending(path: ".Recently Deleted", directoryHint: .isDirectory) }

    public init(folder: URL) {
        self.folder = folder
    }

    public func assets() async throws -> [LibraryAsset] {
        guard let walker = FileManager.default.enumerator(
            at: folder, includingPropertiesForKeys: [.isRegularFileKey], options: [.skipsHiddenFiles]
        ) else { return [] }
        return walker.compactMap { $0 as? URL }.compactMap { url in
            let kind: LibraryAsset.Kind
            switch MediaKind(url: url) {
            case .image: kind = ScreenshotRule.isScreenCapture(url) ? .screenshot : .photo
            case .video: kind = .video
            default: return nil
            }
            return LibraryAsset(
                url: url,
                kind: kind,
                created: kind == .video ? FS.modificationDate(url) ?? .distantPast : SimilarPhotos.captureDate(url),
                pixels: kind == .video ? 0 : SimilarPhotos.pixels(url),
                // In a stand-in library, a favorite is a file with "favorite" in its name.
                isFavorite: url.lastPathComponent.localizedCaseInsensitiveContains("favorite")
            )
        }
    }

    public func file(of asset: LibraryAsset) async -> (name: String, size: Int64) {
        (asset.url.lastPathComponent, FS.allocatedSize(of: asset.url))
    }

    public func image(of asset: LibraryAsset, maxPixelSize: Int) async -> CGImage? {
        SimilarPhotos.smallImage(asset.url)
    }
}
