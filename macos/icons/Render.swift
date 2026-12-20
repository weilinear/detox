// Write both .icns files into the current build directory.
import AppKit
import Foundation

let rgb = CGColorSpace(name: CGColorSpace.sRGB)!
func color(_ value: Int, _ alpha: CGFloat = 1) -> CGColor {
  let components = [16, 8, 0].map { CGFloat((value >> $0) & 255) / 255 }
  return CGColor(colorSpace: rgb, components: components + [alpha])!
}
func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }
func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) -> CGPath {
  CGPath(
    roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerWidth: r, cornerHeight: r,
    transform: nil)
}
func face() -> CGPath {
  let p = CGMutablePath()
  p.move(to: pt(512, 100))
  for side in 0..<4 {
    let t = CGAffineTransform(translationX: 512, y: 512).rotated(by: CGFloat(side) * .pi / 2)
    p.addLine(to: pt(99, -412), transform: t)
    p.addCurve(to: pt(336, -372), control1: pt(229, -412), control2: pt(289, -412), transform: t)
    p.addCurve(to: pt(372, -336), control1: pt(349, -362), control2: pt(362, -349), transform: t)
    p.addCurve(to: pt(412, -99), control1: pt(412, -289), control2: pt(412, -229), transform: t)
    p.addLine(to: pt(412, 0), transform: t)
  }
  p.closeSubpath()
  return p
}
func render(game: Bool, size: Int) -> Data {
  let ctx = CGContext(
    data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0, space: rgb,
    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
  let s = CGFloat(size) / 1024
  ctx.scaleBy(x: s, y: s)
  func fill(_ p: CGPath, _ c: CGColor, shadow: CGFloat = 0, offset: CGFloat = 0) {
    ctx.saveGState()
    if shadow > 0 {
      ctx.setShadow(
        offset: CGSize(width: 0, height: -offset * s), blur: shadow * s,
        color: color(0x03081b, 0.40))
    }
    ctx.addPath(p)
    ctx.setFillColor(c)
    ctx.fillPath()
    ctx.restoreGState()
  }
  func clip(_ p: CGPath, _ draw: () -> Void) {
    ctx.saveGState()
    ctx.addPath(p)
    ctx.clip()
    draw()
    ctx.restoreGState()
  }
  func gradient(_ p: CGPath, _ colors: [CGColor], _ from: CGPoint, _ to: CGPoint) {
    clip(p) {
      let g = CGGradient(colorsSpace: rgb, colors: colors as CFArray, locations: nil)!
      ctx.drawLinearGradient(
        g, start: from, end: to, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    }
  }
  let backdrop = face()
  fill(backdrop, color(0x071c3e), shadow: 27, offset: 14)
  let bg = game ? [0x9681ff, 0x5440d6, 0x271662] : [0x1cc6bd, 0x027d89, 0x064361]
  gradient(backdrop, bg.map { color($0) }, pt(303, 918), pt(680, 104))
  clip(backdrop) {
    let glow = CGGradient(
      colorsSpace: rgb,
      colors: [color(game ? 0xf9a8ff : 0x9effdd, 0.32), color(0xffffff, 0)] as CFArray,
      locations: nil)!
    ctx.drawRadialGradient(
      glow, startCenter: pt(382, 790), startRadius: 0, endCenter: pt(382, 790), endRadius: 486,
      options: [])
    ctx.addPath(backdrop)
    ctx.setLineWidth(10)
    ctx.setStrokeColor(color(0xffffff, 0.18))
    ctx.strokePath()
  }
  let navy = game ? 0x191137 : 0x062533
  if !game {
    let column = CGMutablePath()
    column.move(to: pt(461, 316))
    column.addLine(to: pt(482, 471))
    column.addLine(to: pt(542, 471))
    column.addLine(to: pt(563, 316))
    column.closeSubpath()
    fill(column, color(navy), shadow: 16, offset: 12)
    gradient(
      column, [color(0xb7e0e9), color(0xf7ffff), color(0x79afb9)], pt(512, 314), pt(512, 444))
    let foot = box(383, 291, 258, 36, 18)
    fill(foot, color(navy), shadow: 14, offset: 9)
    gradient(foot, [color(0xffffff), color(0xb7e6e6)], pt(512, 327), pt(512, 291))
  }
  // Satin-metal frame and two independently clipped panes for the Work icon.
  let monitor = box(154, 438, 716, 250, 35)
  fill(monitor, color(navy), shadow: 34, offset: 17)
  gradient(
    monitor, [color(0xffffff), color(game ? 0xbeb6ff : 0xa3efef)], pt(512, 688), pt(512, 438))
  fill(box(162, 446, 700, 234, 29), color(navy))
  let screen = box(178, 463, 668, 200, 15)
  clip(screen) {
    let palette = game ? [0x4a51ff, 0x9163ff, 0xff80de] : [0x00b5d0, 0x3deddb, 0xbaffd6]
    gradient(screen, palette.map { color($0) }, pt(235, 445), pt(779, 690))
    let wave = CGMutablePath()
    wave.move(to: pt(155, 654))
    wave.addCurve(to: pt(895, 627), control1: pt(501, 334), control2: pt(672, 786))
    wave.addLine(to: pt(895, 421))
    wave.addLine(to: pt(155, 421))
    wave.closeSubpath()
    gradient(
      wave, [color(game ? 0x2b38d8 : 0x0582bd), color(game ? 0xe38dff : 0x16d8ad)], pt(162, 513),
      pt(829, 613))
    let highlight = CGMutablePath()
    highlight.move(to: pt(158, 575))
    highlight.addCurve(to: pt(864, 578), control1: pt(448, 744), control2: pt(566, 407))
    highlight.addLine(to: pt(864, 448))
    highlight.addLine(to: pt(158, 448))
    highlight.closeSubpath()
    gradient(highlight, [color(0xffffff, 0.39), color(0xffffff, 0.06)], pt(407, 647), pt(533, 463))
    if !game { fill(box(500, 451, 24, 228, 0), color(navy)) }
  }
  if game {
    let pad = CGMutablePath()
    pad.move(to: pt(512, 502))
    pad.addLine(to: pt(590, 502))
    pad.addCurve(to: pt(678, 428), control1: pt(648, 502), control2: pt(666, 475))
    pad.addLine(to: pt(701, 333))
    pad.addCurve(to: pt(628, 292), control1: pt(714, 279), control2: pt(671, 249))
    pad.addLine(to: pt(577, 343))
    pad.addLine(to: pt(447, 343))
    pad.addLine(to: pt(396, 292))
    pad.addCurve(to: pt(323, 333), control1: pt(353, 249), control2: pt(310, 279))
    pad.addLine(to: pt(346, 428))
    pad.addCurve(to: pt(434, 502), control1: pt(358, 475), control2: pt(376, 502))
    pad.closeSubpath()
    fill(pad, color(navy), shadow: 18, offset: 9)
    gradient(pad, [color(0xffffff), color(0xe3deff)], pt(512, 480), pt(512, 280))
    let purple = color(0x342770)
    fill(box(380, 404, 92, 28, 8), purple)
    fill(box(412, 372, 28, 92, 8), purple)
    for (x, y) in [(575, 398), (622, 438)] {
      fill(
        CGPath(ellipseIn: CGRect(x: x - 19, y: y - 19, width: 38, height: 38), transform: nil),
        purple)
    }
  }
  return NSBitmapImageRep(cgImage: ctx.makeImage()!).representation(using: .png, properties: [:])!
}
// PNG-backed ICNS chunks. Retina representations use a separate type ID.
func sized(_ key: String, _ contents: Data) -> Data {
  var length = UInt32(contents.count + 8).bigEndian
  return Data(key.utf8) + withUnsafeBytes(of: &length) { Data($0) } + contents
}
// Legacy 16/32-point non-Retina slots require planar RGB and a separate mask.
func legacy(_ width: Int, _ game: Bool) -> Data {
  let rep = NSBitmapImageRep(data: render(game: game, size: width))!
  var pixels = [[UInt8]](repeating: [], count: 4)
  for y in 0..<width {
    for x in 0..<width {
      let c = rep.colorAt(x: x, y: y)!.usingColorSpace(.sRGB)!
      for (i, v) in [c.redComponent, c.greenComponent, c.blueComponent, c.alphaComponent]
        .enumerated()
      {
        pixels[i].append(UInt8(clamping: Int((255 * v).rounded())))
      }
    }
  }
  var rgbData = Data()
  for plane in pixels.prefix(3) {
    var i = 0
    while i < plane.count {
      var run = 1
      while run < 130 && i + run < plane.count && plane[i + run] == plane[i] { run += 1 }
      if run >= 3 {
        rgbData.append(UInt8(run + 125))
        rgbData.append(plane[i])
        i += run
      } else {
        let start = i
        while i < plane.count && i - start < 128 {
          if i + 2 < plane.count && plane[i] == plane[i + 1] && plane[i] == plane[i + 2] { break }
          i += 1
        }
        rgbData.append(UInt8(i - start - 1))
        rgbData.append(contentsOf: plane[start..<i])
      }
    }
  }
  return sized(width == 16 ? "is32" : "il32", rgbData)
    + sized(width == 16 ? "s8mk" : "l8mk", Data(pixels[3]))
}
for name in ["Work", "Game"] {
  var chunks = legacy(16, name == "Game") + legacy(32, name == "Game")
  for (key, width) in [
    ("ic11", 32), ("ic12", 64), ("ic07", 128), ("ic13", 256), ("ic08", 256),
    ("ic14", 512), ("ic09", 512), ("ic10", 1024),
  ] {
    chunks += sized(key, render(game: name == "Game", size: width))
  }
  try sized("icns", chunks).write(to: URL(fileURLWithPath: name + ".icns"))
}
