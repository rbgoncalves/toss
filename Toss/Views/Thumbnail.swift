import AppKit
import QuickLookThumbnailing
import SwiftUI

/// A Quick Look thumbnail of a file, falling back to its Finder icon.
struct Thumbnail: View {
    let url: URL
    /// Longest side, in points.
    var size: CGFloat = 64
    var contentMode: ContentMode = .fit

    @State private var image: NSImage?
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        Group {
            if let image {
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: contentMode)
            } else {
                Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .padding(size > 100 ? size * 0.15 : 0)
            }
        }
        .task(id: url) {
            image = await ThumbnailCache.shared.image(for: url, size: size, scale: displayScale)
        }
    }
}

final class ThumbnailCache {
    static let shared = ThumbnailCache()
    private let cache = NSCache<NSString, NSImage>()

    func image(for url: URL, size: CGFloat, scale: CGFloat) async -> NSImage? {
        let key = "\(url.path)#\(Int(size * scale))" as NSString
        if let cached = cache.object(forKey: key) { return cached }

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
