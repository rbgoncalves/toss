// Writes a real photo (HEIC, JPEG or PNG, by extension) or a one-page PDF for the demo home,
// so Quick Look and thumbnails have something to show. Film grain keeps the files big
// enough (over 512 KB) for the duplicate finder to look at them.
//
//   swift Scripts/make-demo-file.swift <out.heic|out.pdf> [label]

import AppKit
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

let arguments = CommandLine.arguments
guard arguments.count >= 2 else {
    FileHandle.standardError.write(Data("usage: make-demo-file <out.heic|out.pdf> [label]\n".utf8))
    exit(1)
}
let out = URL(filePath: arguments[1])
let label = arguments.count > 2 ? arguments[2] : out.deletingPathExtension().lastPathComponent
// The same label always draws the same picture, so copies made from one file stay identical.
var seed = UInt64(truncatingIfNeeded: label.utf8.reduce(5381) { ($0 << 5) &+ $0 &+ Int($1) })
func random() -> UInt8 {
    seed = seed &* 6364136223846793005 &+ 1442695040888963407
    return UInt8(truncatingIfNeeded: seed >> 56)
}

/// A sunset-ish gradient with a sun, a horizon and film grain.
func photo(width: Int, height: Int) -> CGImage {
    let context = CGContext(
        data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
    )!
    let colors = [CGColor(red: 0.98, green: 0.6, blue: 0.35, alpha: 1), CGColor(red: 0.25, green: 0.2, blue: 0.45, alpha: 1)]
    let gradient = CGGradient(colorsSpace: nil, colors: colors as CFArray, locations: [0, 1])!
    context.drawLinearGradient(gradient, start: CGPoint(x: 0, y: height), end: .zero, options: [])
    context.setFillColor(CGColor(red: 1, green: 0.9, blue: 0.6, alpha: 1))
    context.fillEllipse(in: CGRect(x: width / 2 - 160, y: height / 2 - 40, width: 320, height: 320))
    context.setFillColor(CGColor(red: 0.12, green: 0.12, blue: 0.2, alpha: 1))
    context.fill(CGRect(x: 0, y: 0, width: width, height: height / 2 - 60))

    let pixels = context.data!.assumingMemoryBound(to: UInt8.self)
    for i in 0..<(context.bytesPerRow * height) where i % 4 != 3 {
        let grain = Int(random() % 48) - 24
        pixels[i] = UInt8(clamping: Int(pixels[i]) + grain)
    }
    return context.makeImage()!
}

func writeImage(_ image: CGImage, to url: URL) {
    let type: UTType = switch url.pathExtension.lowercased() {
    case "heic": .heic
    case "png": .png
    default: .jpeg
    }
    let destination = CGImageDestinationCreateWithURL(url as CFURL, type.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 0.95] as CFDictionary)
    guard CGImageDestinationFinalize(destination) else { exit(1) }
}

/// A one-page invoice with a scanned-looking letterhead.
func writePDF(to url: URL) {
    var page = CGRect(x: 0, y: 0, width: 612, height: 792)
    let context = CGContext(url as CFURL, mediaBox: &page, nil)!
    context.beginPDFPage(nil)
    context.setFillColor(.white)
    context.fill(page)
    context.draw(photo(width: 1400, height: 400), in: CGRect(x: 48, y: 620, width: 516, height: 140))

    NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
    let title: [NSAttributedString.Key: Any] = [.font: NSFont.boldSystemFont(ofSize: 26)]
    let body: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 13), .foregroundColor: NSColor.darkGray]
    NSAttributedString(string: label, attributes: title).draw(at: CGPoint(x: 48, y: 560))
    let lines = ["Demo Supplies Ltd.", "", "Desk lamp            1 × 39.00", "Notebook             3 × 4.50",
                 "Cable                2 × 9.90", "", "Total                 72.30", "", "Made by Toss's demo script."]
    for (i, line) in lines.enumerated() {
        NSAttributedString(string: line, attributes: body).draw(at: CGPoint(x: 48, y: 510 - i * 20))
    }
    NSGraphicsContext.current = nil
    context.endPDFPage()
    context.closePDF()
}

if out.pathExtension.lowercased() == "pdf" {
    writePDF(to: out)
} else {
    writeImage(photo(width: 2400, height: 1600), to: out)
}
