import Foundation
import UniformTypeIdentifiers

/// File kinds the media rules care about, decided by extension so tests don't depend on Spotlight.
enum MediaKind: String, Sendable {
    case image, video, diskImage, archive, document, other

    var title: String {
        switch self {
        case .image: "Image"
        case .video: "Video"
        case .diskImage: "Disk image"
        case .archive: "Archive"
        case .document: "Document"
        case .other: "File"
        }
    }

    init(url: URL) {
        let ext = url.pathExtension.lowercased()
        guard let type = UTType(filenameExtension: ext) else { self = .other; return }
        if type.conforms(to: .image) {
            self = .image
        } else if type.conforms(to: .movie) || type.conforms(to: .video) {
            self = .video
        } else if type.conforms(to: .diskImage) || InstallerRule.extensions.contains(ext) {
            self = .diskImage
        } else if type.conforms(to: .archive) || ArchiveRule.baseName(of: url.lastPathComponent) != nil {
            self = .archive
        } else if type.conforms(to: .pdf) || type.conforms(to: .presentation)
                    || type.conforms(to: .spreadsheet) || type.conforms(to: .text) {
            self = .document
        } else {
            self = .other
        }
    }
}
