// Writes a real file for the demo home, so Quick Look and thumbnails have something to show:
// a photo (HEIC, JPEG or PNG, by extension), a screenshot of a made-up app when the name starts
// with "Screenshot", or a one-page PDF. Film grain keeps photos big enough (over 512 KB) for the
// duplicate finder to look at them. The same label always draws the same picture.
//
//   swift Scripts/make-demo-file.swift <out.heic|out.jpg|out.png|out.pdf> [label]
//
// A label like "beach#2" draws a near-copy of "beach": the same scene a moment later,
// like the next shot of a burst.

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
let scene = String(label.split(separator: "#").first ?? Substring(label))
let take = Int(label.split(separator: "#").dropFirst().first ?? "") ?? 0
var seed = UInt64(truncatingIfNeeded: scene.utf8.reduce(5381) { ($0 << 5) &+ $0 &+ Int($1) })
func random() -> UInt8 {
    seed = seed &* 6364136223846793005 &+ 1442695040888963407
    return UInt8(truncatingIfNeeded: seed >> 56)
}

func rgb(_ hex: UInt32) -> CGColor {
    CGColor(red: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
}

func canvas(_ width: Int, _ height: Int) -> CGContext {
    CGContext(
        data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
    )!
}

/// Sky, sun or moon, and land, in one of a few palettes picked by the label.
let palettes: [(sky: UInt32, horizon: UInt32, sun: UInt32, land: UInt32)] = [
    (0x3F3372, 0xF99A59, 0xFFE59A, 0x1E1E33), // sunset
    (0x2C7BE5, 0xBFE3FF, 0xFFFFFF, 0x2F6B3A), // summer
    (0x0F1B3D, 0x3A4E8C, 0xE8ECF5, 0x0B1226), // night
    (0x6EC6CA, 0xFBE3C4, 0xFFF4D6, 0xD9B48F), // beach
    (0x5B4B8A, 0xF0A6CA, 0xFFE3F1, 0x3B2F5C), // dusk
]

func photo(width: Int, height: Int) -> CGImage {
    let context = canvas(width, height)
    let palette = palettes[Int(random()) % palettes.count]
    let gradient = CGGradient(colorsSpace: nil, colors: [rgb(palette.sky), rgb(palette.horizon)] as CFArray, locations: [0, 1])!
    context.drawLinearGradient(gradient, start: CGPoint(x: 0, y: height), end: CGPoint(x: 0, y: height / 2), options: [.drawsAfterEndLocation])
    let sun = CGFloat(height) * 0.22
    // Each take of a burst moves the sun a little, as if the camera moved.
    let sunX = CGFloat(width) * (0.25 + CGFloat(random()) / 255 * 0.5 + CGFloat(take) * 0.015)
    context.setFillColor(rgb(palette.sun))
    context.fillEllipse(in: CGRect(x: sunX - sun / 2, y: CGFloat(height) * 0.48, width: sun, height: sun))
    // Rolling hills along the horizon.
    context.setFillColor(rgb(palette.land))
    context.move(to: .zero)
    context.addLine(to: CGPoint(x: 0, y: CGFloat(height) * 0.42))
    for x in stride(from: 0, through: width, by: max(width / 6, 1)) {
        context.addQuadCurve(
            to: CGPoint(x: CGFloat(x + width / 6), y: CGFloat(height) * (0.36 + CGFloat(random()) / 255 * 0.12)),
            control: CGPoint(x: CGFloat(x + width / 12), y: CGFloat(height) * (0.42 + CGFloat(random()) / 255 * 0.1))
        )
    }
    context.addLine(to: CGPoint(x: width, y: 0))
    context.closePath()
    context.fillPath()

    // Fresh grain for each take, so takes are similar but never identical files.
    seed &+= UInt64(take) &* 0x9E3779B97F4A7C15
    let pixels = context.data!.assumingMemoryBound(to: UInt8.self)
    for i in 0..<(context.bytesPerRow * height) where i % 4 != 3 {
        let grain = Int(random() % 48) - 24
        pixels[i] = UInt8(clamping: Int(pixels[i]) + grain)
    }
    return context.makeImage()!
}

/// A made-up app window on a colored desktop, like a screenshot of a whole screen.
func screenshot(width: Int, height: Int) -> CGImage {
    let context = canvas(width, height)
    let accents: [UInt32] = [0x4F7CFF, 0xF2994A, 0x27AE60, 0xBB6BD9, 0xEB5757, 0x2D9CDB]
    let accent = accents[Int(random()) % accents.count]
    let desktop = CGGradient(colorsSpace: nil, colors: [rgb(accent), rgb(0x1B1F2A)] as CFArray, locations: [0, 1])!
    context.drawLinearGradient(desktop, start: CGPoint(x: 0, y: height), end: CGPoint(x: width, y: 0), options: [])

    let w = CGFloat(width), h = CGFloat(height)
    let window = CGRect(x: w * 0.1, y: h * 0.08, width: w * 0.8, height: h * 0.8)
    context.setShadow(offset: CGSize(width: 0, height: -12), blur: 40, color: CGColor(gray: 0, alpha: 0.45))
    context.addPath(CGPath(roundedRect: window, cornerWidth: 14, cornerHeight: 14, transform: nil))
    context.setFillColor(rgb(0xFFFFFF))
    context.fillPath()
    context.setShadow(offset: .zero, blur: 0, color: nil)

    context.saveGState()
    context.addPath(CGPath(roundedRect: window, cornerWidth: 14, cornerHeight: 14, transform: nil))
    context.clip()
    // Title bar with the three window buttons.
    let titleBar = CGRect(x: window.minX, y: window.maxY - 52, width: window.width, height: 52)
    context.setFillColor(rgb(0xF2F2F4))
    context.fill(titleBar)
    for (i, color) in [0xFF5F57, 0xFEBC2E, 0x28C840].enumerated() {
        context.setFillColor(rgb(UInt32(color)))
        context.fillEllipse(in: CGRect(x: window.minX + 22 + CGFloat(i) * 26, y: titleBar.midY - 8, width: 16, height: 16))
    }
    // Sidebar with a few rows, one of them selected.
    let sidebar = CGRect(x: window.minX, y: window.minY, width: window.width * 0.24, height: window.height - 52)
    context.setFillColor(rgb(0xF7F7F9))
    context.fill(sidebar)
    let selected = Int(random()) % 6
    for row in 0..<6 {
        let y = sidebar.maxY - 40 - CGFloat(row) * 44
        if row == selected {
            context.setFillColor(rgb(accent).copy(alpha: 0.18)!)
            context.fill(CGRect(x: sidebar.minX + 10, y: y - 12, width: sidebar.width - 20, height: 34))
        }
        context.setFillColor(rgb(0xC9CAD1))
        context.fill(CGRect(x: sidebar.minX + 26, y: y, width: sidebar.width * (0.35 + CGFloat(random()) / 255 * 0.4), height: 10))
    }
    // Content: a heading, a colored card and lines of text.
    let left = sidebar.maxX + 40
    let content = window.maxX - left - 40
    context.setFillColor(rgb(0x2B2D35))
    context.fill(CGRect(x: left, y: titleBar.minY - 60, width: content * 0.4, height: 20))
    context.addPath(CGPath(roundedRect: CGRect(x: left, y: titleBar.minY - 240, width: content, height: 150), cornerWidth: 12, cornerHeight: 12, transform: nil))
    context.setFillColor(rgb(accent))
    context.fillPath()
    for line in 0..<7 {
        context.setFillColor(rgb(0xD5D6DC))
        context.fill(CGRect(x: left, y: titleBar.minY - 290 - CGFloat(line) * 32, width: content * (0.5 + CGFloat(random()) / 255 * 0.5), height: 11))
    }
    context.restoreGState()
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
} else if out.lastPathComponent.hasPrefix("Screenshot") {
    writeImage(screenshot(width: 1440, height: 900), to: out)
} else if out.pathExtension.lowercased() == "heic" {
    writeImage(photo(width: 2400, height: 1600), to: out)
} else {
    writeImage(photo(width: 1200, height: 800), to: out)
}
