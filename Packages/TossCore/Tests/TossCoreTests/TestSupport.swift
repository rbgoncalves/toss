import CoreGraphics
import Foundation
import ImageIO
@testable import TossCore

/// A throwaway folder tree that looks like a home folder.
final class Sandbox {
    let root: URL

    init() throws {
        root = FileManager.default.temporaryDirectory
            .appending(path: "TossTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    deinit {
        try? FileManager.default.removeItem(at: root)
    }

    var downloads: URL { root.appending(path: "Downloads", directoryHint: .isDirectory) }
    var applications: URL { root.appending(path: "Applications", directoryHint: .isDirectory) }
    var projects: URL { root.appending(path: "Developer", directoryHint: .isDirectory) }

    @discardableResult
    func file(_ path: String, bytes: Int = 64, modified: Date? = nil) throws -> URL {
        let url = root.appending(path: path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(repeating: 0, count: bytes).write(to: url)
        if let modified {
            try FileManager.default.setAttributes([.modificationDate: modified], ofItemAtPath: url.path)
        }
        return url
    }

    @discardableResult
    func folder(_ path: String) throws -> URL {
        let url = root.appending(path: path, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    func context(now: Date = .now) throws -> ScanContext {
        try folder("Downloads")
        return ScanContext(home: root, applicationFolders: [applications], projectRoots: [projects], now: now)
    }

    /// A file with random contents, so unrelated files never look like duplicates.
    @discardableResult
    func randomFile(_ path: String, bytes: Int, modified: Date? = nil) throws -> URL {
        let url = try file(path, bytes: 0)
        try Data((0..<bytes).map { _ in UInt8.random(in: 0...255) }).write(to: url)
        if let modified {
            try FileManager.default.setAttributes([.modificationDate: modified], ofItemAtPath: url.path)
        }
        return url
    }

    func copy(_ from: String, to: String) throws {
        let target = root.appending(path: to)
        try FileManager.default.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: root.appending(path: from), to: target)
    }
}

extension Array where Element == Finding {
    func finding(_ id: String) -> Finding? { first { $0.id == id } }
}

extension Sandbox {
    /// A minimal app bundle with an Info.plist, in the sandbox's Applications folder.
    @discardableResult
    func app(_ name: String, id: String, bytes: Int = 4_000, appStore: Bool = false) throws -> URL {
        let app = applications.appending(path: "\(name).app", directoryHint: .isDirectory)
        let info: [String: Any] = ["CFBundleIdentifier": id, "CFBundleName": name]
        try file("Applications/\(name).app/Contents/MacOS/\(name)", bytes: bytes)
        try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
            .write(to: app.appending(path: "Contents/Info.plist"))
        if appStore { try file("Applications/\(name).app/Contents/_MASReceipt/receipt") }
        return app
    }
}

extension Sandbox {
    /// A real JPEG of a simple scene with film grain. The same scene with another take is the
    /// same picture with the sun moved a little: what a burst looks like to Vision.
    @discardableResult
    func photo(_ path: String, scene: Int, take: Int = 0, width: Int = 900, blur: Double = 1, modified: Date) throws -> URL {
        let url = root.appending(path: path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let height = width * 2 / 3
        let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        )!
        let scenes: [(sky: CGColor, sun: CGColor, land: CGColor, sunX: CGFloat)] = [
            (CGColor(red: 0.2, green: 0.5, blue: 0.9, alpha: 1), .white, CGColor(red: 0.2, green: 0.45, blue: 0.2, alpha: 1), 0.3),
            (CGColor(red: 0.95, green: 0.55, blue: 0.3, alpha: 1), CGColor(red: 1, green: 0.9, blue: 0.5, alpha: 1), CGColor(red: 0.1, green: 0.1, blue: 0.2, alpha: 1), 0.7),
        ]
        let s = scenes[scene % scenes.count]
        context.setFillColor(s.sky)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let sun = CGFloat(height) * 0.25
        let x = CGFloat(width) * (s.sunX + CGFloat(take) * 0.015)
        context.setFillColor(s.sun)
        context.fillEllipse(in: CGRect(x: x - sun / 2, y: CGFloat(height) * 0.5, width: sun, height: sun))
        context.setFillColor(s.land)
        context.fill(CGRect(x: 0, y: 0, width: CGFloat(width), height: CGFloat(height) * 0.4))
        var seed = UInt64(scene * 31 + take + 7)
        let pixels = context.data!.assumingMemoryBound(to: UInt8.self)
        for i in 0..<(context.bytesPerRow * height) where i % 4 != 3 {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            pixels[i] = UInt8(clamping: Int(pixels[i]) + Int(seed >> 61) - 4)
        }
        var image = context.makeImage()!
        if blur > 1 {
            let w = Int(Double(width) / blur), h = Int(Double(height) / blur)
            // Shrunk and blown back up: what a shaky hand or a missed focus looks like.
            let small = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
            small.interpolationQuality = .high
            small.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
            context.interpolationQuality = .high
            context.draw(small.makeImage()!, in: CGRect(x: 0, y: 0, width: width, height: height))
            image = context.makeImage()!
        }
        let destination = CGImageDestinationCreateWithURL(url as CFURL, "public.jpeg" as CFString, 1, nil)!
        CGImageDestinationAddImage(destination, image, nil)
        CGImageDestinationFinalize(destination)
        try FileManager.default.setAttributes([.modificationDate: modified], ofItemAtPath: url.path)
        return url
    }

    /// A Finder backup folder with the Info.plist Finder writes.
    func deviceBackup(_ id: String, device: String, lastBackup: Date) throws {
        let folder = try folder("Library/Application Support/MobileSync/Backup/\(id)")
        try file("Library/Application Support/MobileSync/Backup/\(id)/Manifest.db", bytes: 8_000)
        let info: [String: Any] = ["Device Name": device, "Last Backup Date": lastBackup]
        try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
            .write(to: folder.appending(path: "Info.plist"))
    }
}
