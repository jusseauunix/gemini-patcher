import AppKit
import CoreGraphics
import Foundation

// Code-native Gemini four-point symbol, drawn anew on a black macOS icon tile.
// This does not read or alter the installed application's raster artwork.
let output = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : FileManager.default.currentDirectoryPath, isDirectory: true)
try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
let size = 1024
let colorSpace = CGColorSpaceCreateDeviceRGB()
let canvas = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: size * 4, space: colorSpace, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
canvas.setAllowsAntialiasing(true)
let tile = CGPath(roundedRect: CGRect(x: 96, y: 96, width: 832, height: 832), cornerWidth: 200, cornerHeight: 200, transform: nil)
canvas.addPath(tile)
canvas.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 1))
canvas.fillPath()
let star = CGMutablePath()
star.move(to: CGPoint(x: 505, y: 816))
star.addCurve(to: CGPoint(x: 208, y: 519), control1: CGPoint(x: 477, y: 653), control2: CGPoint(x: 370, y: 546))
star.addCurve(to: CGPoint(x: 208, y: 505), control1: CGPoint(x: 194, y: 517), control2: CGPoint(x: 194, y: 507))
star.addCurve(to: CGPoint(x: 505, y: 208), control1: CGPoint(x: 370, y: 477), control2: CGPoint(x: 477, y: 370))
star.addCurve(to: CGPoint(x: 519, y: 208), control1: CGPoint(x: 507, y: 194), control2: CGPoint(x: 517, y: 194))
star.addCurve(to: CGPoint(x: 816, y: 505), control1: CGPoint(x: 546, y: 370), control2: CGPoint(x: 653, y: 477))
star.addCurve(to: CGPoint(x: 816, y: 519), control1: CGPoint(x: 830, y: 507), control2: CGPoint(x: 830, y: 517))
star.addCurve(to: CGPoint(x: 519, y: 816), control1: CGPoint(x: 653, y: 546), control2: CGPoint(x: 546, y: 653))
star.addCurve(to: CGPoint(x: 505, y: 816), control1: CGPoint(x: 517, y: 830), control2: CGPoint(x: 507, y: 830))
star.closeSubpath()
canvas.saveGState()
canvas.addPath(star)
canvas.clip()
canvas.setFillColor(CGColor(red: 0.19, green: 0.53, blue: 1, alpha: 1))
canvas.fill(CGRect(x: 0, y: 0, width: size, height: size))
func glow(_ center: CGPoint, _ radius: CGFloat, _ rgb: (CGFloat, CGFloat, CGFloat)) {
    let colors = [CGColor(red: rgb.0, green: rgb.1, blue: rgb.2, alpha: 1), CGColor(red: rgb.0, green: rgb.1, blue: rgb.2, alpha: 0)] as CFArray
    let gradient = CGGradient(colorsSpace: colorSpace, colors: colors, locations: [0, 1])!
    canvas.drawRadialGradient(gradient, startCenter: center, startRadius: 0, endCenter: center, endRadius: radius, options: [])
}
// CoreGraphics is bottom-up: red at the top, green at the bottom.
glow(CGPoint(x: 512, y: 820), 350, (1, 0.22, 0.25))
glow(CGPoint(x: 200, y: 512), 350, (1, 0.87, 0))
glow(CGPoint(x: 512, y: 200), 350, (0.02, 0.8, 0.42))
canvas.restoreGState()
let master = canvas.makeImage()!
func write(_ image: CGImage, to url: URL) throws {
    let rep = NSBitmapImageRep(cgImage: image)
    let bytes = rep.representation(using: .png, properties: [:])!
    try bytes.write(to: url)
}
try write(master, to: output.appendingPathComponent("PatcherIcon.png"))
let iconset = output.appendingPathComponent("AppIcon.iconset", isDirectory: true)
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
for side in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let pixels = side * scale
        let scaled = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: pixels * 4, space: colorSpace, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        scaled.interpolationQuality = .high
        scaled.draw(master, in: CGRect(x: 0, y: 0, width: pixels, height: pixels))
        let suffix = scale == 2 ? "@2x" : ""
        try write(scaled.makeImage()!, to: iconset.appendingPathComponent("icon_\(side)x\(side)\(suffix).png"))
    }
}
print(output.appendingPathComponent("PatcherIcon.png").path)
