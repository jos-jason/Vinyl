// Cuts round watercolour art out of its paper, with a clear background.
// Run: swift tool/cut_ceramic.swift <media-control-grid.png>
//  or: swift tool/cut_ceramic.swift tool/art/glaze_bubble.webp bubble
//  or: swift tool/cut_ceramic.swift tool/art/app_icon.webp icon
//  or: swift tool/cut_ceramic.swift tool/art/app_icon.webp dab   (the button with no note)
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
// The same art with the note painted out: what the Library's icons sit on.
let dab: [(name: String, x: Int, y: Int, radius: Int)] = [("dab", 612, 627, 600)]
let mode = CommandLine.arguments.count > 2 ? CommandLine.arguments[2] : "grid"
let buttons = mode == "bubble" ? bubble : mode == "icon" ? icon : mode == "dab" ? dab : grid

let url = URL(fileURLWithPath: CommandLine.arguments[1])
let source = CGImageSourceCreateWithURL(url as CFURL, nil)!
let image = CGImageSourceCreateImageAtIndex(source, 0, nil)!
let space = CGColorSpace(name: CGColorSpace.sRGB)!
let info = CGImageAlphaInfo.premultipliedLast.rawValue

/// Replaces the dark note in the middle with the glaze around it.
func paintOut(_ p: UnsafeMutablePointer<UInt8>, _ side: Int) {
  var note = [Bool](repeating: false, count: side * side)
  let half = side / 2, grow = 4
  for y in 0..<side {
    for x in 0..<side where hypot(Double(x - half), Double(y - half)) < Double(half) * 0.66 {
      let i = (y * side + x) * 4
      if p[i] < 120 && p[i + 1] < 150 {
        for dy in -grow...grow { for dx in -grow...grow { note[(y + dy) * side + x + dx] = true } }
      }
    }
  }
  let holes = (0..<side * side).filter { note[$0] }
  for c in 0..<3 {
    var v = (0..<side * side).map { Double(p[$0 * 4 + c]) }
    // Start from the colour just left of the note, then relax until it blends.
    for k in holes { v[k] = v[k - 1] }
    for _ in 0..<500 {
      for k in holes { v[k] += 1.9 * ((v[k - 1] + v[k + 1] + v[k - side] + v[k + side]) / 4 - v[k]) }
    }
    var grain = SystemRandomNumberGenerator()
    for k in holes { p[k * 4 + c] = UInt8(min(255, max(0, v[k] + Double.random(in: -5...5, using: &grain)))) }
  }
}

for b in buttons {
  let radius = b.radius
  // The Library art is small on screen, so it is worked on small.
  let side = mode == "dab" ? 384 : radius * 2
  let crop = image.cropping(to: CGRect(x: b.x - radius, y: b.y - radius, width: radius * 2, height: radius * 2))!
  let ctx = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4, space: space, bitmapInfo: info)!
  ctx.draw(crop, in: CGRect(x: 0, y: 0, width: side, height: side))
  let p = ctx.data!.bindMemory(to: UInt8.self, capacity: side * side * 4)
  // The paper color, from the crop's corner.
  let paper = [Double(p[0]), Double(p[1]), Double(p[2])]
  if mode == "dab" { paintOut(p, side) }
  for y in 0..<side {
    for x in 0..<side {
      let i = (y * side + x) * 4
      let r = hypot(Double(x - side / 2) + 0.5, Double(y - side / 2) + 0.5) / Double(side / 2)
      var alpha = 1.0
      // Outside the glaze, make the paper see-through so only the ink and wash remain.
      if r > 0.78 {
        let off = (0..<3).map { abs(paper[$0] - Double(p[i + $0])) }.max()!
        alpha = min(1, max(0, (off - 6) / 90))
      }
      if r > 1 { alpha = 0 }
      for c in 0..<3 {
        // Un-mix the paper from partly clear pixels, then premultiply.
        let v = alpha > 0 ? min(255, max(0, (Double(p[i + c]) - paper[c] * (1 - alpha)) / alpha)) : 0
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
