import AppKit
import QuickLookThumbnailing
import SwiftUI
import TossCore

/// A Quick Look thumbnail of a file, falling back to its Finder icon.
/// A cached thumbnail shows at once. Otherwise the space stays empty while it loads and the result
/// fades in, so the generic icon never flashes before the real picture.
struct Thumbnail: View {
    let url: URL
    /// Longest side, in points.
    var size: CGFloat = 64
    var contentMode: ContentMode = .fit

    @State private var loaded: NSImage?
    @State private var failed = false
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        let image = loaded ?? ThumbnailCache.shared.cachedImage(for: url, size: size, scale: displayScale)
        Group {
            if let image {
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: contentMode)
            } else if failed {
                Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .padding(size > 100 ? size * 0.15 : 0)
            } else {
                Color.clear
            }
        }
        .transition(.opacity)
        .task(id: url) {
            guard ThumbnailCache.shared.cachedImage(for: url, size: size, scale: displayScale) == nil else { return }
            let result = await ThumbnailCache.shared.image(for: url, size: size, scale: displayScale)
            Motion.animate(.easeOut(duration: 0.15)) {
                loaded = result
                failed = result == nil
            }
        }
    }
}

final class ThumbnailCache {
    static let shared = ThumbnailCache()
    private let cache = NSCache<NSString, NSImage>()

    private func key(_ url: URL, _ size: CGFloat, _ scale: CGFloat) -> NSString {
        "\(url.path)#\(Int(size * scale))" as NSString
    }

    /// Only what's already loaded, without waiting.
    func cachedImage(for url: URL, size: CGFloat, scale: CGFloat) -> NSImage? {
        cache.object(forKey: key(url, size, scale))
    }

    func image(for url: URL, size: CGFloat, scale: CGFloat) async -> NSImage? {
        let key = key(url, size, scale)
        if let cached = cache.object(forKey: key) { return cached }

        // An item in the Photos library: Photos makes the picture, from what's on this Mac or iCloud.
        if url.libraryAssetIdentifier != nil {
            guard let cgImage = await PhotoKitLibrary.image(at: url, maxPixelSize: Int(size * scale), downloading: true) else { return nil }
            let image = NSImage(cgImage: cgImage, size: NSSize(width: CGFloat(cgImage.width) / scale, height: CGFloat(cgImage.height) / scale))
            cache.setObject(image, forKey: key)
            return image
        }

        let request = QLThumbnailGenerator.Request(
            fileAt: url,
            size: CGSize(width: size, height: size),
            scale: scale,
            representationTypes: .thumbnail
        )
        let cgImage: CGImage? = await withCheckedContinuation { continuation in
            QLThumbnailGenerator.shared.generateBestRepresentation(for: request) { representation, _ in
                continuation.resume(returning: representation?.cgImage)
            }
        }
        guard let cgImage else { return nil }
        let image = NSImage(cgImage: cgImage, size: NSSize(width: CGFloat(cgImage.width) / scale, height: CGFloat(cgImage.height) / scale))
        cache.setObject(image, forKey: key)
        return image
    }
}
