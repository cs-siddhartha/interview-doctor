import AppKit

// Render the app's speech-and-waveform mark at every standard macOS icon size.
func drawIcon(size: Int) throws -> Data {
    guard let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size,
                                        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                                        isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
          let context = NSGraphicsContext(bitmapImageRep: bitmap) else {
        throw CocoaError(.fileWriteUnknown)
    }
    NSGraphicsContext.saveGraphicsState()
    defer { NSGraphicsContext.restoreGraphicsState() }
    NSGraphicsContext.current = context
    let scale = CGFloat(size) / 1024
    let transform = NSAffineTransform()
    transform.scale(by: scale)
    transform.concat()
    NSColor(calibratedRed: 0.07, green: 0.38, blue: 0.38, alpha: 1).setFill()
    NSBezierPath(roundedRect: NSRect(x: 64, y: 64, width: 896, height: 896), xRadius: 195, yRadius: 195).fill()
    NSColor(calibratedRed: 0.92, green: 0.98, blue: 0.96, alpha: 1).setFill()
    NSBezierPath(roundedRect: NSRect(x: 216, y: 298, width: 592, height: 462), xRadius: 105, yRadius: 105).fill()
    let tail = NSBezierPath()
    tail.move(to: NSPoint(x: 330, y: 330))
    tail.line(to: NSPoint(x: 330, y: 203))
    tail.line(to: NSPoint(x: 491, y: 330))
    tail.close()
    tail.fill()
    NSColor(calibratedRed: 0.07, green: 0.38, blue: 0.38, alpha: 1).setFill()
    for (index, height) in [76.0, 148, 230, 300, 230, 148, 76].enumerated() {
        NSBezierPath(roundedRect: NSRect(x: 322 + Double(index) * 56, y: 529 - height / 2,
                                        width: 34, height: height), xRadius: 17, yRadius: 17).fill()
    }
    guard let data = bitmap.representation(using: .png, properties: [:]) else { throw CocoaError(.fileWriteUnknown) }
    return data
}

// The icon family stores PNG representations directly, avoiding external image tooling.
let destination = URL(fileURLWithPath: CommandLine.arguments[1])
var chunks = Data()
for (type, size) in [("icp4", 16), ("icp5", 32), ("icp6", 64), ("ic07", 128),
                     ("ic08", 256), ("ic09", 512), ("ic10", 1024),
                     ("ic11", 32), ("ic12", 64), ("ic13", 256), ("ic14", 512)] {
    let png = try drawIcon(size: size)
    chunks.append(Data(type.utf8))
    withUnsafeBytes(of: UInt32(png.count + 8).bigEndian) { chunks.append(contentsOf: $0) }
    chunks.append(png)
}
var icon = Data("icns".utf8)
withUnsafeBytes(of: UInt32(chunks.count + 8).bigEndian) { icon.append(contentsOf: $0) }
icon.append(chunks)
try icon.write(to: destination, options: .atomic)
