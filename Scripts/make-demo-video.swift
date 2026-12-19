// Writes a short, playable H.264 clip of about the given size, for the demo home folder.
//   swiftc -O Scripts/make-demo-video.swift -o /tmp/make-demo-video
//   /tmp/make-demo-video out.mov 6 "Screen Recording"
// The picture is a moving shape over film grain. The grain keeps the bitrate (and so the
// file size) up, so the clip is as big as the large-file rule needs.
import AVFoundation
import CoreGraphics
import CoreText
import Foundation

let arguments = CommandLine.arguments
guard arguments.count >= 3, let megabytes = Double(arguments[2]) else {
    print("usage: make-demo-video <out.mov> <size in MB> [label]")
    exit(1)
}
let output = URL(filePath: arguments[1])
let label = arguments.count > 3 ? arguments[3] : "Demo video"

let width = 960, height = 540, fps: Int32 = 30
let bitrate = 16_000_000.0
let frameCount = max(Int(megabytes * 8_000_000 / bitrate * Double(fps)), 30)

try? FileManager.default.removeItem(at: output)
let writer = try AVAssetWriter(outputURL: output, fileType: .mov)
let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
    AVVideoCodecKey: AVVideoCodecType.h264,
    AVVideoWidthKey: width,
    AVVideoHeightKey: height,
    AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: bitrate],
])
let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
    kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
    kCVPixelBufferWidthKey as String: width,
    kCVPixelBufferHeightKey as String: height,
])
writer.add(input)
writer.startWriting()
writer.startSession(atSourceTime: .zero)

let colorSpace = CGColorSpaceCreateDeviceRGB()
let font = CTFontCreateWithName("Helvetica-Bold" as CFString, 44, nil)

for frame in 0..<frameCount {
    while !input.isReadyForMoreMediaData { usleep(2_000) }
    var buffer: CVPixelBuffer?
    CVPixelBufferPoolCreatePixelBuffer(nil, adaptor.pixelBufferPool!, &buffer)
    guard let buffer else { fatalError("No pixel buffer") }
    CVPixelBufferLockBaseAddress(buffer, [])
    let base = CVPixelBufferGetBaseAddress(buffer)!
    let bytesPerRow = CVPixelBufferGetBytesPerRow(buffer)
    arc4random_buf(base, bytesPerRow * height) // grain

    let ctx = CGContext(data: base, width: width, height: height, bitsPerComponent: 8, bytesPerRow: bytesPerRow,
                        space: colorSpace, bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)!
    let t = Double(frame) / Double(fps)
    // A slowly shifting background, mostly covering the grain.
    ctx.setFillColor(CGColor(red: 0.08, green: 0.1 + 0.05 * sin(t), blue: 0.16, alpha: 0.86))
    ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
    // A green ball bouncing across, so it obviously plays.
    let x = (sin(t * 1.3) * 0.5 + 0.5) * Double(width - 160) + 80
    let y = abs(sin(t * 2.6)) * Double(height - 220) + 110
    ctx.setFillColor(CGColor(red: 0.29, green: 0.87, blue: 0.5, alpha: 1))
    ctx.fillEllipse(in: CGRect(x: x - 60, y: y - 60, width: 120, height: 120))
    // The label and a running clock.
    let seconds = String(format: "%@  ·  0:%02d", label, Int(t))
    let line = CTLineCreateWithAttributedString(NSAttributedString(string: seconds, attributes: [
        NSAttributedString.Key(kCTFontAttributeName as String): font,
        NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(gray: 0.95, alpha: 1),
    ]))
    ctx.textPosition = CGPoint(x: 40, y: 40)
    CTLineDraw(line, ctx)

    CVPixelBufferUnlockBaseAddress(buffer, [])
    adaptor.append(buffer, withPresentationTime: CMTime(value: CMTimeValue(frame), timescale: fps))
}

input.markAsFinished()
let done = DispatchSemaphore(value: 0)
writer.finishWriting { done.signal() }
done.wait()
if writer.status != .completed {
    print("Could not write \(output.path): \(writer.error?.localizedDescription ?? "unknown error")")
    exit(1)
}
