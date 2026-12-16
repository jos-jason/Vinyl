// Cuts round watercolour art out of its paper, with a clear background.
// Run: swift tool/cut_ceramic.swift <media-control-grid.png>
//  or: swift tool/cut_ceramic.swift tool/art/glaze_bubble.webp bubble
//  or: swift tool/cut_ceramic.swift tool/art/app_icon.webp icon
// The charcoal ring round each piece is lightened on the way, except the app icon's.
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let grid: [(name: String, x: Int, y: Int, radius: Int)] = [
  ("play", 491, 470, 140), ("pause", 777, 470, 140), ("previous", 199, 1062, 140), ("next", 491, 1062, 140),
]
// The bare glaze bubble, the base of the tonearm.
let bubble: [(name: String, x: Int, y: Int, radius: Int)] = [("bubble", 636, 618, 338)]
// The app icon's art, used by tool/make_icon.swift.
let icon: [(name: String, x: Int, y: Int, radius: Int)] = [("icon", 612, 627, 600)]
let mode = CommandLine.arguments.count > 2 ? CommandLine.arguments[2] : "grid"
let buttons = mode == "bubble" ? bubble : mode == "icon" ? icon : grid

let url = URL(fileURLWithPath: CommandLine.arguments[1])
let source = CGImageSourceCreateWithURL(url as CFURL, nil)!
let image = CGImageSourceCreateImageAtIndex(source, 0, nil)!
let space = CGColorSpace(name: CGColorSpace.sRGB)!
let info = CGImageAlphaInfo.premultipliedLast.rawValue

for b in buttons {
  let radius = b.radius
  let side = radius * 2
  let crop = image.cropping(to: CGRect(x: b.x - radius, y: b.y - radius, width: side, height: side))!
  let ctx = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4, space: space, bitmapInfo: info)!
  ctx.draw(crop, in: CGRect(x: 0, y: 0, width: side, height: side))
  let p = ctx.data!.bindMemory(to: UInt8.self, capacity: side * side * 4)
  // The paper color, from the crop's corner.
  let paper = [Double(p[0]), Double(p[1]), Double(p[2])]
  for y in 0..<side {
    for x in 0..<side {
      let i = (y * side + x) * 4
      let r = hypot(Double(x - radius) + 0.5, Double(y - radius) + 0.5) / Double(radius)
      var alpha = 1.0
      // Outside the glaze, make the paper see-through so only the ink and wash remain.
      if r > 0.78 {
        let off = (0..<3).map { abs(paper[$0] - Double(p[i + $0])) }.max()!
        alpha = min(1, max(0, (off - 6) / 90))
      }
      if r > 1 { alpha = 0 }
      // Thin the ring's charcoal: lift grey pixels, leaving the turquoise alone.
      let rgb = (0..<3).map { Double(p[i + $0]) }
      let grey = mode != "icon" && rgb.max()! - rgb.min()! < 30 && r > 0.66
      for c in 0..<3 {
        // Un-mix the paper from partly clear pixels, then premultiply.
        var v = alpha > 0 ? min(255, max(0, (rgb[c] - paper[c] * (1 - alpha)) / alpha)) : 0
        if grey { v += (paper[c] - v) * 0.32 }
        p[i + c] = UInt8(v * alpha)
      }
      p[i + 3] = UInt8(alpha * 255)
    }
  }
  let out = URL(fileURLWithPath: b.name == "icon" ? "tool/art/icon_cut.png" : "assets/ceramic/\(b.name).png")
  let dest = CGImageDestinationCreateWithURL(out as CFURL, UTType.png.identifier as CFString, 1, nil)!
  CGImageDestinationAddImage(dest, ctx.makeImage()!, nil)
  CGImageDestinationFinalize(dest)
}
