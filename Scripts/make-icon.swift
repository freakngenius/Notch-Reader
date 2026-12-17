// Generates AppIcon.icns: black rounded square, white notch cutout, blue glow.
// Usage: swift Scripts/make-icon.swift path/to/AppIcon.icns
import AppKit

let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "AppIcon.icns"
let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("AppIcon.iconset")
try? FileManager.default.removeItem(at: tmp)
try! FileManager.default.createDirectory(at: tmp, withIntermediateDirectories: true)

func draw(_ size: Int) -> NSImage {
    let s = CGFloat(size)
    let img = NSImage(size: NSSize(width: s, height: s))
    img.lockFocus()
    let ctx = NSGraphicsContext.current!.cgContext
    let inset = s * 0.06
    let rect = CGRect(x: inset, y: inset, width: s - 2 * inset, height: s - 2 * inset)
    let bg = NSBezierPath(roundedRect: rect, xRadius: s * 0.2, yRadius: s * 0.2)
    NSColor.black.setFill(); bg.fill()
    // notch cutout: white bezel band on top with a dark notch bump
    let band = CGRect(x: rect.minX, y: rect.maxY - s * 0.16, width: rect.width, height: s * 0.16)
    NSColor(calibratedWhite: 0.92, alpha: 1).setFill()
    let bandPath = NSBezierPath(); bandPath.appendRect(band); bg.addClip(); bandPath.fill()
    let notch = CGRect(x: s * 0.5 - s * 0.16, y: rect.maxY - s * 0.24, width: s * 0.32, height: s * 0.26)
    NSColor.black.setFill()
    NSBezierPath(roundedRect: notch, xRadius: s * 0.05, yRadius: s * 0.05).fill()
    // glow
    let colors = [NSColor(calibratedRed: 0.23, green: 0.42, blue: 1, alpha: 0.95).cgColor,
                  NSColor(calibratedRed: 0.23, green: 0.42, blue: 1, alpha: 0).cgColor] as CFArray
    let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1])!
    ctx.drawRadialGradient(grad, startCenter: CGPoint(x: s * 0.5, y: rect.minY + s * 0.05), startRadius: 0,
                           endCenter: CGPoint(x: s * 0.5, y: rect.minY + s * 0.05), endRadius: s * 0.42, options: [])
    // three text lines
    for (i, w) in [0.34, 0.5, 0.42].enumerated() {
        let y = rect.minY + s * 0.42 - CGFloat(i) * s * 0.12
        NSColor(calibratedWhite: 1, alpha: i == 1 ? 1 : 0.5).setFill()
        NSBezierPath(roundedRect: CGRect(x: s * 0.5 - s * w / 2, y: y, width: s * w, height: s * 0.05), xRadius: s * 0.025, yRadius: s * 0.025).fill()
    }
    img.unlockFocus()
    return img
}

for (px, name) in [(16, "16x16"), (32, "16x16@2x"), (32, "32x32"), (64, "32x32@2x"), (128, "128x128"), (256, "128x128@2x"), (256, "256x256"), (512, "256x256@2x"), (512, "512x512"), (1024, "512x512@2x")] {
    let img = draw(px)
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    img.draw(in: CGRect(x: 0, y: 0, width: px, height: px))
    NSGraphicsContext.restoreGraphicsState()
    try! rep.representation(using: .png, properties: [:])!.write(to: tmp.appendingPathComponent("icon_\(name).png"))
}
let p = Process()
p.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
p.arguments = ["-c", "icns", tmp.path, "-o", out]
try! p.run(); p.waitUntilExit()
print(p.terminationStatus == 0 ? "wrote \(out)" : "iconutil failed")
exit(p.terminationStatus)
