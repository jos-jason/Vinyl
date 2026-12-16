// Draws the app icons from the cut art on cream.
// Run: swift tool/cut_ceramic.swift tool/art/app_icon.webp icon && swift tool/make_icon.swift
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let space = CGColorSpace(name: CGColorSpace.sRGB)!
let cream = CGColor(colorSpace: space, components: [249.0 / 255, 245.0 / 255, 238.0 / 255, 1.0])!
let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: "tool/art/icon_cut.png") as CFURL, nil)!
let art = CGImageSourceCreateImageAtIndex(source, 0, nil)!

enum Shape { case clear, square, circle, tile }

/// An icon [side] pixels across, with the art filling [scale] of it over cream of the given shape.
func write(_ path: String, _ side: Int, _ shape: Shape, _ scale: Double) {
  let s = Double(side)
  let opaque = shape == .square  // iOS refuses icons with an alpha channel
  let ctx = CGContext(
    data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0, space: space,
    bitmapInfo: (opaque ? CGImageAlphaInfo.noneSkipLast : .premultipliedLast).rawValue)!
  ctx.interpolationQuality = .high
  ctx.setFillColor(cream)
  switch shape {
  case .clear: break
  case .square: ctx.fill(CGRect(x: 0, y: 0, width: s, height: s))
  case .circle: ctx.fillEllipse(in: CGRect(x: 0, y: 0, width: s, height: s))
  case .tile:
    let box = CGRect(x: 0, y: 0, width: s, height: s).insetBy(dx: s * 0.1, dy: s * 0.1)
    ctx.addPath(CGPath(roundedRect: box, cornerWidth: s * 0.18, cornerHeight: s * 0.18, transform: nil))
    ctx.fillPath()
  }
  let d = s * scale
  ctx.draw(art, in: CGRect(x: (s - d) / 2, y: (s - d) / 2, width: d, height: d))
  let dest = CGImageDestinationCreateWithURL(URL(fileURLWithPath: path) as CFURL, UTType.png.identifier as CFString, 1, nil)!
  CGImageDestinationAddImage(dest, ctx.makeImage()!, nil)
  CGImageDestinationFinalize(dest)
}

let res = "android/app/src/main/res"
for (density, factor) in [("mdpi", 1.0), ("hdpi", 1.5), ("xhdpi", 2.0), ("xxhdpi", 3.0), ("xxxhdpi", 4.0)] {
  write("\(res)/mipmap-\(density)/ic_launcher.png", Int(48 * factor), .circle, 0.94)
  // Adaptive icon foreground: 108dp, of which the launcher shows about the middle 72.
  try! FileManager.default.createDirectory(atPath: "\(res)/drawable-\(density)", withIntermediateDirectories: true)
  write("\(res)/drawable-\(density)/ic_launcher_foreground.png", Int(108 * factor), .clear, 0.66)
}

// The Apple icon sets keep their file names; each is redrawn at its own size.
for (folder, shape, scale) in [
  ("ios/Runner/Assets.xcassets/AppIcon.appiconset", Shape.square, 0.94),
  ("macos/Runner/Assets.xcassets/AppIcon.appiconset", Shape.tile, 0.77),
] {
  for name in try! FileManager.default.contentsOfDirectory(atPath: folder) where name.hasSuffix(".png") {
    let path = "\(folder)/\(name)"
    let old = CGImageSourceCreateImageAtIndex(CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil)!, 0, nil)!
    write(path, old.width, shape, scale)
  }
}
