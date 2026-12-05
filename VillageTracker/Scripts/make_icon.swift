import AppKit
import ImageIO

let output = CommandLine.arguments[1]
let size = 1024
func context(_ pixels: Int) -> CGContext {
    CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: pixels * 4,
        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
}
func save(_ image: CGImage, to url: URL) {
    let destination = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil)!
    CGImageDestinationAddImage(destination, image, nil)
    precondition(CGImageDestinationFinalize(destination), "Unable to write icon")
}
let canvas = context(size)
let graphics = NSGraphicsContext(cgContext: canvas, flipped: false)
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = graphics
let rect = NSRect(x: 0, y: 0, width: size, height: size)
NSGradient(starting: NSColor(red: 0.18, green: 0.13, blue: 0.33, alpha: 1), ending: NSColor(red: 0.055, green: 0.05, blue: 0.11, alpha: 1))!.draw(in: rect, angle: -70)
let sourcePath = URL(fileURLWithPath: output).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("builder-hut-fanart.jpg")
guard let artwork = NSImage(contentsOf: sourcePath) else { fatalError("Missing builder hut fan art: \(sourcePath.path)") }
artwork.draw(in: rect, from: .zero, operation: .copy, fraction: 1)
// A clock badge makes this a construction timer rather than the game's own icon.
let badge = NSRect(x: 635, y: 58, width: 320, height: 320)
let shadow = NSShadow(); shadow.shadowColor = NSColor.black.withAlphaComponent(0.35); shadow.shadowBlurRadius = 25; shadow.shadowOffset = NSSize(width: 0, height: -6)
NSGraphicsContext.saveGraphicsState(); shadow.set()
NSColor(red: 0.11, green: 0.14, blue: 0.08, alpha: 1).setFill()
NSBezierPath(ovalIn: badge).fill()
NSGraphicsContext.restoreGraphicsState()
let rim = NSBezierPath(ovalIn: badge.insetBy(dx: 18, dy: 18)); rim.lineWidth = 10
NSColor(red: 0.97, green: 0.81, blue: 0.37, alpha: 1).setStroke(); rim.stroke()
let center = NSPoint(x: badge.midX, y: badge.midY)
let hands = NSBezierPath(); hands.move(to: NSPoint(x: center.x, y: center.y + 84)); hands.line(to: center); hands.line(to: NSPoint(x: center.x + 65, y: center.y - 37))
hands.lineWidth = 19; hands.lineCapStyle = .round
NSColor(red: 1, green: 0.93, blue: 0.74, alpha: 1).setStroke(); hands.stroke()
NSColor(red: 0.97, green: 0.81, blue: 0.37, alpha: 1).setFill(); NSBezierPath(ovalIn: NSRect(x: center.x - 14, y: center.y - 14, width: 28, height: 28)).fill()
NSGraphicsContext.restoreGraphicsState()
let rendered = canvas.makeImage()!
save(rendered, to: URL(fileURLWithPath: output))
let iconDirectory = URL(fileURLWithPath: output).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Icons")
try FileManager.default.createDirectory(at: iconDirectory, withIntermediateDirectories: true)
let sizes = ["AppIcon60x60@2x.png": 120, "AppIcon60x60@3x.png": 180, "AppIcon76x76.png": 76, "AppIcon76x76@2x.png": 152, "AppIcon83.5x83.5@2x.png": 167]
for (name, pixels) in sizes {
    let result = context(pixels)
    result.interpolationQuality = .high
    result.draw(rendered, in: CGRect(x: 0, y: 0, width: pixels, height: pixels))
    save(result.makeImage()!, to: iconDirectory.appendingPathComponent(name))
}
print(output)
