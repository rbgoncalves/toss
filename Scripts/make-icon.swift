// Draws Toss's app icon and writes every size the asset catalog needs.
//   swift Scripts/make-icon.swift
// The mark: a crumpled paper ball, tossed, with a green trail behind it.
import AppKit

let canvas: CGFloat = 1024

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(
        srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
        green: CGFloat((hex >> 8) & 0xFF) / 255,
        blue: CGFloat(hex & 0xFF) / 255,
        alpha: alpha
    )
}

func drawIcon(in ctx: CGContext) {
    // Work in top-left coordinates, like a design tool.
    ctx.translateBy(x: 0, y: canvas)
    ctx.scaleBy(x: 1, y: -1)

    // Body: Apple's icon grid puts an 824 pt rounded square in the 1024 canvas.
    let body = CGRect(x: 100, y: 100, width: 824, height: 824)
    let shape = CGPath(roundedRect: body, cornerWidth: 186, cornerHeight: 186, transform: nil)

    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -12), blur: 28, color: color(0x000000, 0.45))
    ctx.addPath(shape)
    ctx.setFillColor(color(0x0B0B0D))
    ctx.fillPath()
    ctx.restoreGState()

    // A faint light from the top, so the dark body has some depth.
    ctx.saveGState()
    ctx.addPath(shape)
    ctx.clip()
    let gradient = CGGradient(
        colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
        colors: [color(0x23232A), color(0x0B0B0D)] as CFArray,
        locations: [0, 1]
    )!
    ctx.drawLinearGradient(gradient, start: CGPoint(x: 512, y: 100), end: CGPoint(x: 512, y: 760), options: [])
    ctx.restoreGState()

    // Hairline edge.
    ctx.addPath(CGPath(roundedRect: body.insetBy(dx: 1.5, dy: 1.5), cornerWidth: 184, cornerHeight: 184, transform: nil))
    ctx.setStrokeColor(color(0xFFFFFF, 0.09))
    ctx.setLineWidth(3)
    ctx.strokePath()

    // The throw: one smooth trail that widens and brightens toward the ball.
    let start = CGPoint(x: 210, y: 800), control = CGPoint(x: 290, y: 380), end = CGPoint(x: 620, y: 410)
    func point(_ t: CGFloat) -> CGPoint {
        let u = 1 - t
        return CGPoint(x: u * u * start.x + 2 * u * t * control.x + t * t * end.x,
                       y: u * u * start.y + 2 * u * t * control.y + t * t * end.y)
    }
    var left: [CGPoint] = [], right: [CGPoint] = []
    for i in 0...60 {
        let t = CGFloat(i) / 60
        let p = point(t), q = point(min(t + 0.01, 1)), o = point(max(t - 0.01, 0))
        let dx = q.x - o.x, dy = q.y - o.y, length = max(hypot(dx, dy), 0.001)
        let half = 3 + 40 * t
        left.append(CGPoint(x: p.x - dy / length * half, y: p.y + dx / length * half))
        right.append(CGPoint(x: p.x + dy / length * half, y: p.y - dx / length * half))
    }
    ctx.saveGState()
    ctx.addLines(between: left + right.reversed())
    ctx.closePath()
    ctx.clip()
    let trail = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                           colors: [color(0x4ADE80, 0), color(0x4ADE80, 0.95)] as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(trail, start: start, end: CGPoint(x: 520, y: 420), options: [.drawsAfterEndLocation])
    ctx.restoreGState()

    // The crumpled paper ball: a slightly lumpy outline, lit from the top left, with creases.
    let center = CGPoint(x: 625, y: 405), radius: CGFloat = 178
    let lumps: [CGFloat] = [1, 0.96, 1.02, 0.95, 0.99, 1.03, 0.94, 0.98, 1.01, 0.95, 1.02, 0.97,
                            0.94, 1.01, 0.98, 1.03, 0.95, 0.99, 1.02, 0.96, 0.98, 1.01, 0.94, 1]
    func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: center.x + x * radius, y: center.y + y * radius) }
    let outline = lumps.enumerated().map { i, r in
        let angle = CGFloat(i) / CGFloat(lumps.count) * 2 * .pi
        return at(cos(angle) * r, sin(angle) * r)
    }
    let ball = CGMutablePath()
    for i in outline.indices {
        let a = outline[i], b = outline[(i + 1) % outline.count]
        let mid = CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2)
        if i == 0 { ball.move(to: mid) } else { ball.addQuadCurve(to: mid, control: a) }
    }
    ball.addQuadCurve(to: CGPoint(x: (outline[0].x + outline[1].x) / 2, y: (outline[0].y + outline[1].y) / 2), control: outline[0])
    ball.closeSubpath()

    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: 22), blur: 44, color: color(0x000000, 0.65))
    ctx.addPath(ball)
    ctx.setFillColor(color(0xD8D8DD))
    ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(ball)
    ctx.clip()
    let paper = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                           colors: [color(0xFAFAFB), color(0xD2D2D8), color(0x9A9AA3)] as CFArray, locations: [0, 0.55, 1])!
    ctx.drawRadialGradient(paper, startCenter: at(-0.45, -0.5), startRadius: 0, endCenter: center, endRadius: radius * 1.15,
                           options: [.drawsAfterEndLocation])

    // Facets in shadow, between the creases.
    let facets: [([(CGFloat, CGFloat)], CGFloat)] = [
        ([(0.05, -0.45), (0.5, -0.3), (0.7, 0.2), (0.2, 0.05)], 0.07),
        ([(-0.2, 0.35), (0.25, 0.55), (0.3, 1.1), (-0.5, 1.0), (-0.8, 0.5)], 0.13),
        ([(0.7, 0.2), (1.1, 0.05), (1.1, 0.6), (0.25, 0.55), (0.2, 0.05)], 0.10),
        ([(-1.1, -0.3), (-0.35, -0.15), (-0.2, 0.35), (-0.8, 0.5), (-1.1, 0.4)], 0.05),
    ]
    for (corners, darkness) in facets {
        ctx.addLines(between: corners.map { at($0.0, $0.1) })
        ctx.closePath()
        ctx.setFillColor(color(0x000000, darkness))
        ctx.fillPath()
    }

    // Each crease is a dark fold with a thin highlight beside it.
    let creases: [[(CGFloat, CGFloat)]] = [
        [(-1.1, -0.3), (-0.35, -0.15), (0.05, -0.45), (0.5, -0.3), (1.1, -0.5)],
        [(-0.35, -0.15), (-0.2, 0.35), (0.25, 0.55), (0.3, 1.1)],
        [(0.05, -0.45), (0.2, 0.05), (0.25, 0.55)],
        [(0.2, 0.05), (0.7, 0.2), (1.1, 0.05)],
        [(-0.2, 0.35), (-0.8, 0.5)],
        [(0.5, -0.3), (0.7, 0.2)],
        [(-0.6, -0.85), (-0.35, -0.15)],
        [(0.05, -0.45), (0.15, -1.1)],
    ]
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)
    for crease in creases {
        let points = crease.map { at($0.0, $0.1) }
        ctx.addLines(between: points.map { CGPoint(x: $0.x - 2, y: $0.y - 3) })
        ctx.setStrokeColor(color(0xFFFFFF, 0.7))
        ctx.setLineWidth(3)
        ctx.strokePath()
        ctx.addLines(between: points)
        ctx.setStrokeColor(color(0x000000, 0.22))
        ctx.setLineWidth(3.5)
        ctx.strokePath()
    }
    ctx.restoreGState()
}

func png(size: Int) -> Data {
    let ctx = CGContext(
        data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!
    ctx.interpolationQuality = .high
    ctx.scaleBy(x: CGFloat(size) / canvas, y: CGFloat(size) / canvas)
    drawIcon(in: ctx)
    let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
    return rep.representation(using: .png, properties: [:])!
}

let folder = URL(filePath: CommandLine.arguments.dropFirst().first ?? "Toss/Assets.xcassets/AppIcon.appiconset")
var images: [String] = []
for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let name = "icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"
        try! png(size: points * scale).write(to: folder.appending(path: name))
        images.append(#"    { "idiom" : "mac", "scale" : "\#(scale)x", "size" : "\#(points)x\#(points)", "filename" : "\#(name)" }"#)
    }
}
let contents = "{\n  \"images\" : [\n\(images.joined(separator: ",\n"))\n  ],\n  \"info\" : { \"author\" : \"xcode\", \"version\" : 1 }\n}\n"
try! contents.write(to: folder.appending(path: "Contents.json"), atomically: true, encoding: .utf8)
print("Wrote \(images.count) icons to \(folder.path)")
