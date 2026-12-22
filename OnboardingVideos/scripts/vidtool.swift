// vidtool: trims simulator recordings into seamless loops.
//
//   vidtool diff   <in.mp4> <tA> <tB>                      -> mean abs diff of frames at tA, tB
//   vidtool match  <in.mp4> <tStart> <from> <to>          -> frame time in [from,to] closest to frame at tStart
//   vidtool scan   <in.mp4> <step>                         -> per-step diff vs previous sample (find idle stretches)
//   vidtool export <in.mp4> <out.mp4> <start> <end> <maskTopPx>
//        writes [start, end) re-encoded H.264, black-masking the top maskTopPx rows (status bar)

import AVFoundation
import CoreImage
import Foundation
import ImageIO

let args = CommandLine.arguments
func die(_ s: String) -> Never { FileHandle.standardError.write((s + "\n").data(using: .utf8)!); exit(1) }

let ciContext = CIContext(options: [.workingColorSpace: NSNull()])

func loadAsset(_ path: String) -> AVURLAsset { AVURLAsset(url: URL(fileURLWithPath: path)) }

func generator(_ asset: AVAsset) -> AVAssetImageGenerator {
    let g = AVAssetImageGenerator(asset: asset)
    g.requestedTimeToleranceBefore = .zero
    g.requestedTimeToleranceAfter = .zero
    g.maximumSize = CGSize(width: 220, height: 478)
    return g
}

func pixels(_ g: AVAssetImageGenerator, _ t: Double) -> [UInt8] {
    let img = try! g.copyCGImage(at: CMTime(seconds: t, preferredTimescale: 600), actualTime: nil)
    let w = img.width, h = img.height
    var buf = [UInt8](repeating: 0, count: w * h * 4)
    let ctx = CGContext(data: &buf, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    ctx.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))
    // Ignore the status bar (top ~7%).
    let skip = Int(Double(h) * 0.07) * w * 4
    return Array(buf[skip...])
}

func diff(_ a: [UInt8], _ b: [UInt8]) -> Double {
    var s = 0
    for i in 0..<min(a.count, b.count) { s += abs(Int(a[i]) - Int(b[i])) }
    return Double(s) / Double(a.count)
}

func duration(_ asset: AVAsset) -> Double { CMTimeGetSeconds(asset.duration) }

switch args.count > 1 ? args[1] : "" {
case "diff":
    let a = loadAsset(args[2]); let g = generator(a)
    print(String(format: "%.3f", diff(pixels(g, Double(args[3])!), pixels(g, Double(args[4])!))))

case "match":
    let a = loadAsset(args[2]); let g = generator(a)
    let ref = pixels(g, Double(args[3])!)
    var best = (t: 0.0, d: Double.infinity)
    var t = Double(args[4])!
    let to = min(Double(args[5])!, duration(a) - 0.02)
    while t <= to {
        let d = diff(ref, pixels(g, t))
        if d < best.d { best = (t, d) }
        t += 1.0 / 60.0
    }
    print(String(format: "best %.3f diff %.3f", best.t, best.d))

case "png":
    let a = loadAsset(args[2]); let g = AVAssetImageGenerator(asset: a)
    g.requestedTimeToleranceBefore = .zero; g.requestedTimeToleranceAfter = .zero
    g.maximumSize = CGSize(width: 660, height: 1434)
    let img = try! g.copyCGImage(at: CMTime(seconds: Double(args[3])!, preferredTimescale: 600), actualTime: nil)
    let dest = CGImageDestinationCreateWithURL(URL(fileURLWithPath: args[4]) as CFURL, "public.png" as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, img, nil); CGImageDestinationFinalize(dest)

case "bands":
    // Per-band diff (20 horizontal bands x 4 columns) between frames at tA and tB.
    let a = loadAsset(args[2]); let g = generator(a)
    let pa = pixels(g, Double(args[3])!), pb = pixels(g, Double(args[4])!)
    let w = 220; let h = pa.count / 4 / w
    for band in 0..<20 {
        var line = String(format: "%4d%% ", band * 5)
        for col in 0..<4 {
            var s = 0, n = 0
            for y in (band * h / 20)..<((band + 1) * h / 20) { for x in (col * w / 4)..<((col + 1) * w / 4) {
                for c in 0..<3 { let i = (y * w + x) * 4 + c; s += abs(Int(pa[i]) - Int(pb[i])); n += 1 } } }
            line += String(format: "%7.2f", Double(s) / Double(n))
        }
        print(line)
    }

case "shift":
    // Vertical shift (in points, frame height 956pt) that best aligns frame tB to tA.
    let a = loadAsset(args[2]); let g = AVAssetImageGenerator(asset: a)
    g.requestedTimeToleranceBefore = .zero; g.requestedTimeToleranceAfter = .zero
    g.maximumSize = CGSize(width: 440, height: 956)
    func px(_ t: Double) -> ([UInt8], Int, Int) {
        let img = try! g.copyCGImage(at: CMTime(seconds: t, preferredTimescale: 600), actualTime: nil)
        let w = img.width, h = img.height
        var buf = [UInt8](repeating: 0, count: w * h)
        let ctx = CGContext(data: &buf, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w,
                            space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)!
        ctx.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))
        return (buf, w, h)
    }
    let (pa, w, h) = px(Double(args[3])!); let (pb, _, _) = px(Double(args[4])!)
    var best = (0, Double.infinity)
    for dy in -60...60 {
        var s = 0, n = 0
        for y in 250..<750 { for x in 0..<w { s += abs(Int(pa[y * w + x]) - Int(pb[(y + dy) * w + x])); n += 1 } }
        let d = Double(s) / Double(n); if d < best.1 { best = (dy, d) }
    }
    print("frame B content sits \(best.0)pt from frame A (diff \(String(format: "%.3f", best.1)))"); _ = h

case "compress":
    // compress <in> <out> <keepTopFraction> <scale> <quality 0-1>: HEVC, top crop, downscale.
    let asset = loadAsset(args[2])
    let outURL = URL(fileURLWithPath: args[3]); try? FileManager.default.removeItem(at: outURL)
    let keep = Double(args[4])!, scale = Double(args[5])!, quality = Double(args[6])!
    let track = asset.tracks(withMediaType: .video).first!
    let src = track.naturalSize
    func even(_ v: Double) -> Int { Int((v / 2).rounded()) * 2 }
    let outW = even(src.width * scale), outH = even(src.height * keep * scale)
    let reader = try! AVAssetReader(asset: asset)
    let out = AVAssetReaderTrackOutput(track: track, outputSettings: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA])
    reader.add(out)
    let writer = try! AVAssetWriter(outputURL: outURL, fileType: .mp4)
    let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
        AVVideoCodecKey: AVVideoCodecType.hevc, AVVideoWidthKey: outW, AVVideoHeightKey: outH,
        AVVideoCompressionPropertiesKey: [AVVideoQualityKey: quality, AVVideoMaxKeyFrameIntervalKey: 120],
    ])
    let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
        kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
        kCVPixelBufferWidthKey as String: outW, kCVPixelBufferHeightKey as String: outH])
    writer.add(input); reader.startReading(); writer.startWriting(); writer.startSession(atSourceTime: .zero)
    var last = CMTime.zero
    while let sb = out.copyNextSampleBuffer() {
        let pts = CMSampleBufferGetPresentationTimeStamp(sb); last = pts
        // CoreImage's origin is bottom-left: keep the top `keep` fraction.
        let cropY = src.height * (1 - keep)
        let img = CIImage(cvPixelBuffer: CMSampleBufferGetImageBuffer(sb)!)
            .cropped(to: CGRect(x: 0, y: cropY, width: src.width, height: src.height * keep))
            .transformed(by: CGAffineTransform(translationX: 0, y: -cropY))
            .transformed(by: CGAffineTransform(scaleX: CGFloat(outW) / src.width, y: CGFloat(outH) / (src.height * keep)))
        var dst: CVPixelBuffer?; CVPixelBufferPoolCreatePixelBuffer(nil, adaptor.pixelBufferPool!, &dst)
        ciContext.render(img, to: dst!)
        while !input.isReadyForMoreMediaData { usleep(1000) }
        adaptor.append(dst!, withPresentationTime: pts)
    }
    input.markAsFinished(); writer.endSession(atSourceTime: asset.duration)
    let sem = DispatchSemaphore(value: 0); writer.finishWriting { sem.signal() }; sem.wait()
    if writer.status != .completed { die("compress failed: \(String(describing: writer.error))") }
    print("\(outW)x\(outH) -> \(outURL.lastPathComponent)"); _ = last

case "retime":
    // retime <in> <out> <start> <end> <speed>: speeds [start, end) up by `speed` into a constant
    // 60 fps H.264, using the source frame nearest each output tick. Record slowed down (see
    // `-demoTimeScale`) so the simulator's dropped frames never leave a gap in the output.
    let asset = loadAsset(args[2])
    let outURL = URL(fileURLWithPath: args[3]); try? FileManager.default.removeItem(at: outURL)
    let start = Double(args[4])!, end = Double(args[5])!, speed = Double(args[6])!
    let track = asset.tracks(withMediaType: .video).first!
    let size = track.naturalSize
    let reader = try! AVAssetReader(asset: asset)
    let out = AVAssetReaderTrackOutput(track: track, outputSettings: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA])
    reader.add(out); reader.startReading()
    let writer = try! AVAssetWriter(outputURL: outURL, fileType: .mp4)
    let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
        AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: size.width, AVVideoHeightKey: size.height,
        AVVideoCompressionPropertiesKey: [AVVideoQualityKey: 0.9,  // Note: Quality, not bitrate: rate control starts soft, so the loop's ends would not match.
                                          AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel,
                                          AVVideoExpectedSourceFrameRateKey: 60, AVVideoMaxKeyFrameIntervalKey: 60],
    ])
    let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
        kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
        kCVPixelBufferWidthKey as String: size.width, kCVPixelBufferHeightKey as String: size.height])
    writer.add(input); writer.startWriting(); writer.startSession(atSourceTime: .zero)
    let count = Int(((end - start) / speed * 60).rounded())
    // Each output tick shows the source frame nearest to it.
    // Note: Not the latest frame before it: capture jitter near a tick would then alternate between
    // skipping one and two source frames, which reads as judder.
    var k = 0
    var previous: (t: Double, sb: CMSampleBuffer)? = nil
    func append(_ sb: CMSampleBuffer) {
        // Copy into the writer's own buffer: the writer encodes asynchronously, and the reader
        // recycles its buffers for later frames.
        var dst: CVPixelBuffer?
        CVPixelBufferPoolCreatePixelBuffer(nil, adaptor.pixelBufferPool!, &dst)
        ciContext.render(CIImage(cvPixelBuffer: CMSampleBufferGetImageBuffer(sb)!), to: dst!)
        while !input.isReadyForMoreMediaData { usleep(1000) }
        adaptor.append(dst!, withPresentationTime: CMTime(value: CMTimeValue(k), timescale: 60))
        k += 1
    }
    while let sb = out.copyNextSampleBuffer() {
        let t = CMSampleBufferGetPresentationTimeStamp(sb).seconds
        if t > end + 0.2 { break }
        if let p = previous {
            while k < count, start + Double(k) / 60 * speed < t {
                let tick = start + Double(k) / 60 * speed
                // Note: Only looks ahead a few ms. The recorder writes no frames while the screen
                // is still, so a far-off next frame is one that hadn't appeared yet.
                append(t - tick < tick - p.t && t - tick < 0.010 ? sb : p.sb)
            }
        }
        previous = (t, sb)
    }
    while k < count, let p = previous { append(p.sb) }
    input.markAsFinished(); writer.endSession(atSourceTime: CMTime(value: CMTimeValue(count), timescale: 60))
    let sem = DispatchSemaphore(value: 0); writer.finishWriting { sem.signal() }; sem.wait()
    if writer.status != .completed { die("retime failed: \(String(describing: writer.error))") }
    print("wrote \(count) frames at 60 fps, \(String(format: "%.2f", Double(count) / 60))s -> \(outURL.path)")

case "scan":
    let a = loadAsset(args[2]); let g = generator(a)
    let step = Double(args[3])!
    var prev = pixels(g, 0); var t = step
    while t < duration(a) - 0.02 {
        let cur = pixels(g, t)
        print(String(format: "%6.2f %7.3f", t, diff(prev, cur)))
        prev = cur; t += step
    }

case "export":
    let asset = loadAsset(args[2])
    let outURL = URL(fileURLWithPath: args[3])
    try? FileManager.default.removeItem(at: outURL)
    let start = CMTime(seconds: Double(args[4])!, preferredTimescale: 6000)
    let end = CMTime(seconds: Double(args[5])!, preferredTimescale: 6000)
    let maskTop = CGFloat(Double(args[6])!)

    let track = asset.tracks(withMediaType: .video).first!
    let size = track.naturalSize
    let reader = try! AVAssetReader(asset: asset)
    let out = AVAssetReaderTrackOutput(track: track, outputSettings: [
        kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
    ])
    reader.add(out)
    // Read from slightly before start so the frame on screen at `start` is included.
    reader.timeRange = CMTimeRange(start: .zero, end: end)

    let writer = try! AVAssetWriter(outputURL: outURL, fileType: .mp4)
    let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
        AVVideoCodecKey: AVVideoCodecType.h264,
        AVVideoWidthKey: size.width,
        AVVideoHeightKey: size.height,
        AVVideoCompressionPropertiesKey: [
            AVVideoAverageBitRateKey: 12_000_000,
            AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel,
            AVVideoExpectedSourceFrameRateKey: 60,
            AVVideoMaxKeyFrameIntervalKey: 60,
        ],
    ])
    input.expectsMediaDataInRealTime = false
    let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
        kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
        kCVPixelBufferWidthKey as String: size.width,
        kCVPixelBufferHeightKey as String: size.height,
    ])
    writer.add(input)
    reader.startReading()
    writer.startWriting()
    writer.startSession(atSourceTime: .zero)

    let black = CIImage(color: .black).cropped(to: CGRect(x: 0, y: size.height - maskTop, width: size.width, height: maskTop))
    var pending: CMSampleBuffer? = nil  // last frame at or before `start`
    var wrote = 0

    func write(_ sb: CMSampleBuffer, at t: CMTime) {
        let src = CMSampleBufferGetImageBuffer(sb)!
        var img = CIImage(cvPixelBuffer: src)
        if maskTop > 0 { img = black.composited(over: img) }
        var dst: CVPixelBuffer?
        CVPixelBufferPoolCreatePixelBuffer(nil, adaptor.pixelBufferPool!, &dst)
        ciContext.render(img, to: dst!)
        while !input.isReadyForMoreMediaData { usleep(1000) }
        adaptor.append(dst!, withPresentationTime: t)
        wrote += 1
    }

    while let sb = out.copyNextSampleBuffer() {
        let pts = CMSampleBufferGetPresentationTimeStamp(sb)
        if pts <= start { pending = sb; continue }
        if let p = pending { write(p, at: .zero); pending = nil }
        if pts >= end { break }
        write(sb, at: CMTimeSubtract(pts, start))
    }
    if let p = pending { write(p, at: .zero) }
    input.markAsFinished()
    writer.endSession(atSourceTime: CMTimeSubtract(end, start))
    let sem = DispatchSemaphore(value: 0)
    writer.finishWriting { sem.signal() }
    sem.wait()
    if writer.status != .completed { die("export failed: \(String(describing: writer.error))") }
    print("wrote \(wrote) frames, \(String(format: "%.2f", CMTimeGetSeconds(CMTimeSubtract(end, start))))s -> \(outURL.path)")

default:
    die("usage: vidtool diff|match|scan|export ...")
}
