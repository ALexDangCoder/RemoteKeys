// Vẽ app icon 1024x1024. Chạy: swift Tools/make-icon.swift RemoteKeys/Assets.xcassets/AppIcon.appiconset/icon.png
import AppKit

let size = 1024
let cg = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                   space: CGColorSpace(name: CGColorSpace.sRGB)!,
                   bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
NSGraphicsContext.current = NSGraphicsContext(cgContext: cg, flipped: false)
let rect = NSRect(x: 0, y: 0, width: size, height: size)
NSGradient(starting: NSColor(red: 0.20, green: 0.45, blue: 0.98, alpha: 1),
           ending: NSColor(red: 0.42, green: 0.25, blue: 0.90, alpha: 1))!.draw(in: rect, angle: -60)
let cfg = NSImage.SymbolConfiguration(pointSize: 520, weight: .medium)
    .applying(.init(paletteColors: [.white]))
let glyph = NSImage(systemSymbolName: "keyboard.badge.ellipsis", accessibilityDescription: nil)!
    .withSymbolConfiguration(cfg)!
let g = glyph.size
glyph.draw(in: NSRect(x: (CGFloat(size) - g.width) / 2, y: (CGFloat(size) - g.height) / 2, width: g.width, height: g.height))
NSGraphicsContext.current = nil
let rep = NSBitmapImageRep(cgImage: cg.makeImage()!)
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
