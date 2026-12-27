import AppKit
// Draws the background of the disk image: background.swift <night|light> <scale> <out.png>
// background.tiff holds it in 1x and 2x: tiffutil -cathidpicheck 1.png 2.png -out background.tiff
let night = CommandLine.arguments[1] == "night", f = CGFloat(Double(CommandLine.arguments[2])!)
let W: CGFloat = 720, H: CGFloat = 480
func c(_ h: Int, _ a: CGFloat = 1) -> CGColor { CGColor(srgbRed: CGFloat(h >> 16 & 255) / 255, green: CGFloat(h >> 8 & 255) / 255, blue: CGFloat(h & 255) / 255, alpha: a) }
func P(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }
let g = CGContext(data: nil, width: Int(W * f), height: Int(H * f), bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
g.translateBy(x: 0, y: H * f); g.scaleBy(x: f, y: -f)
let line = night ? c(0x5FE0D3) : c(0x12616C), casing = night ? c(0x1B3357) : c(0xF3F7F9)
let cobalt = c(0x1D3F9A), turq = c(0x1FA9A6), red = c(0xD9412B), green = c(0x2E8B62), tile = c(0xF7FAF6)
g.drawLinearGradient(CGGradient(colorsSpace: nil, colors: (night ? [c(0x22406E), c(0x101F3A)] : [c(0xFFFFFF), c(0xDCE5EB)]) as CFArray, locations: [0, 1])!, start: .zero, end: P(0, H), options: [])
g.setLineCap(.round); g.setLineJoin(.round)

// MARK: motifs, growing along +x from their stem at the origin. `ink` draws them as outlines only.
func at(_ x: CGFloat, _ y: CGFloat, _ deg: CGFloat, _ s: CGFloat, _ d: () -> Void) { g.saveGState(); g.translateBy(x: x, y: y); g.rotate(by: deg * .pi / 180); g.scaleBy(x: s, y: s); d(); g.restoreGState() }
func shape(_ p: CGPath, _ fill: CGColor, _ ink: CGColor?, _ w: CGFloat = 0.9) { g.addPath(p); if let ink { g.setStrokeColor(ink); g.setLineWidth(1); g.strokePath() } else { g.setFillColor(fill); g.setStrokeColor(cobalt); g.setLineWidth(w); g.drawPath(using: .fillStroke) } }
func tulip(_ x: CGFloat, _ y: CGFloat, _ deg: CGFloat, _ s: CGFloat, _ col: CGColor = red, ink: CGColor? = nil) { at(x, y, deg, s) {
  let mid = CGMutablePath(); mid.move(to: P(0, 0)); mid.addCurve(to: P(22, 0), control1: P(4, -8), control2: P(15, -7)); mid.addCurve(to: P(0, 0), control1: P(15, 7), control2: P(4, 8)); shape(mid, ink == nil ? c(0xF2A08F) : col, ink)
  for m: CGFloat in [-1, 1] { let p = CGMutablePath(); p.move(to: P(0, 0)); p.addCurve(to: P(23, 9 * m), control1: P(-1, 11 * m), control2: P(12, 13 * m)); p.addCurve(to: P(0, 0), control1: P(15, 6 * m), control2: P(11, 1 * m)); shape(p, col, ink) } } }
func carnation(_ x: CGFloat, _ y: CGFloat, _ deg: CGFloat, _ s: CGFloat, ink: CGColor? = nil) { at(x, y, deg, s) {
  let fan = CGMutablePath(); fan.move(to: P(4, 0)); let n = 7
  for i in 0..<n { let a0 = (-62 + CGFloat(i) * 124 / CGFloat(n)) * .pi / 180, a1 = (-62 + CGFloat(i + 1) * 124 / CGFloat(n)) * .pi / 180, am = (a0 + a1) / 2
    fan.addLine(to: P(4 + cos(a0) * 16, sin(a0) * 16)); fan.addQuadCurve(to: P(4 + cos(a1) * 16, sin(a1) * 16), control: P(4 + cos(am) * 25, sin(am) * 25)) }
  fan.closeSubpath(); shape(fan, red, ink)
  if ink == nil { for i in 0..<n { let a = (-62 + (CGFloat(i) + 0.5) * 124 / CGFloat(n)) * .pi / 180; g.move(to: P(6 + cos(a) * 4, sin(a) * 4)); g.addLine(to: P(4 + cos(a) * 14, sin(a) * 14)) }; g.setStrokeColor(tile); g.setLineWidth(1); g.strokePath() }
  let cup = CGMutablePath(); cup.move(to: P(-2, 0)); cup.addCurve(to: P(8, -6), control1: P(-1, -5), control2: P(4, -6)); cup.addQuadCurve(to: P(8, 6), control: P(11, 0)); cup.addCurve(to: P(-2, 0), control1: P(4, 6), control2: P(-1, 5)); shape(cup, green, ink) } }
/// A long, curved saz leaf.
func leaf(_ x: CGFloat, _ y: CGFloat, _ deg: CGFloat, _ s: CGFloat, _ bend: CGFloat = 1, _ col: CGColor = turq, ink: CGColor? = nil) { at(x, y, deg, s) {
  let p = CGMutablePath(); p.move(to: P(0, 0)); p.addCurve(to: P(26, 7 * bend), control1: P(7, -8 * bend), control2: P(20, -6 * bend)); p.addCurve(to: P(0, 0), control1: P(17, 7 * bend), control2: P(7, 6 * bend)); shape(p, col, ink)
  if ink == nil { g.move(to: P(3, 0)); g.addQuadCurve(to: P(20, 2.5 * bend), control: P(12, -2 * bend)); g.setStrokeColor(tile); g.setLineWidth(0.9); g.strokePath() } } }
/// Five round petals.
func blossom(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ col: CGColor = cobalt, ink: CGColor? = nil) {
  for i in 0..<5 { let a = (CGFloat(i) * 72 - 90) * .pi / 180, q = r * 0.52; let e = CGRect(x: x + cos(a) * r * 0.6 - q, y: y + sin(a) * r * 0.6 - q, width: 2 * q, height: 2 * q)
    if let ink { g.setStrokeColor(ink); g.setLineWidth(1); g.strokeEllipse(in: e) } else { g.setFillColor(col); g.fillEllipse(in: e) } }
  if ink == nil { g.setFillColor(tile); g.fillEllipse(in: CGRect(x: x - r * 0.36, y: y - r * 0.36, width: r * 0.72, height: r * 0.72)); g.setFillColor(red); g.fillEllipse(in: CGRect(x: x - r * 0.2, y: y - r * 0.2, width: r * 0.4, height: r * 0.4)) } }
func stem(_ pts: [CGPoint], _ col: CGColor = green, _ w: CGFloat = 1.6) { g.move(to: pts[0]); var i = 1; while i + 2 < pts.count + 0 { g.addCurve(to: pts[i + 2], control1: pts[i], control2: pts[i + 1]); i += 3 }; g.setStrokeColor(col); g.setLineWidth(w); g.strokePath() }

// MARK: faint lattice of the first version, fading towards the middle
let L: CGFloat = 60
g.setStrokeColor(line); g.setLineWidth(1)
for i in 0...Int(W / L) { for j in 0...Int(H / L) { let x = CGFloat(i) * L, y = CGFloat(j) * L, d = min(hypot((x - W / 2) / (W / 2), (y - H / 2) / (H / 2)), 1.3)
  g.saveGState(); g.setAlpha(max(0, (d - 0.55)) * (night ? 0.3 : 0.26))
  for k in 0..<16 { let t = CGFloat(k) * .pi / 8, q = L / 2 * (k % 2 == 0 ? 1 : 0.7654), v = P(x + cos(t) * q, y + sin(t) * q); if k == 0 { g.move(to: v) } else { g.addLine(to: v) } }
  g.closePath(); g.strokePath(); g.restoreGState() } }

// MARK: the arrow. Its outline is two bands, which braid into each other behind it.
g.saveGState(); g.translateBy(x: 356, y: 178); g.scaleBy(x: 0.8, y: 0.8); g.translateBy(x: -356, y: -178)
let cy: CGFloat = 178, h: CGFloat = 23, x0: CGFloat = 345, neck: CGFloat = 411, tip: CGFloat = 495, wing: CGFloat = 56
let d = 2 * h, flat: CGFloat = 5 // 45° crossings like in the icon
let a1 = x0 - d, a2 = a1 - flat, a3 = a2 - d, end = a3 - flat - h // corners of the braid and its closed end
func strand(_ m: CGFloat) -> CGPath { let p = CGMutablePath(), r: CGFloat = 5
  let v = [P(tip, cy), P(neck, cy - m * wing), P(neck, cy - m * h), P(x0, cy - m * h), P(a1, cy + m * h), P(a2, cy + m * h), P(a3, cy - m * h), P(a3 - flat, cy - m * h), P(end, cy)]
  p.move(to: v[0]); for i in 1..<v.count - 1 { p.addArc(tangent1End: v[i], tangent2End: v[i + 1], radius: i < 3 ? 2 : r) }; p.addLine(to: v[v.count - 1]); return p }
let body = CGMutablePath(); body.addLines(between: [P(tip, cy), P(neck, cy - wing), P(neck, cy - h), P(x0, cy - h), P(x0 - h, cy), P(x0, cy + h), P(neck, cy + h), P(neck, cy + wing)]); body.closeSubpath()
let mid = (a1 + a2) / 2, e1 = CGMutablePath(); e1.addLines(between: [P(x0 - h, cy), P(a1, cy - h), P(a2, cy - h), P(a2 - h, cy), P(a2, cy + h), P(a1, cy + h)]); e1.closeSubpath()
let e2 = CGMutablePath(); e2.addLines(between: [P(a2 - h, cy), P(a3, cy - h), P(a3 - flat, cy - h), P(end, cy), P(a3 - flat, cy + h), P(a3, cy + h)]); e2.closeSubpath()
let all = CGMutablePath(); [body, e1, e2].forEach { all.addPath($0) }
g.saveGState(); g.setShadow(offset: CGSize(width: 0, height: -6 * f), blur: 14 * f, color: c(0x04101F, night ? 0.55 : 0.28)); g.addPath(all); g.setFillColor(tile); g.fillPath(); g.restoreGState()
g.saveGState(); g.addPath(all); g.clip()
// vine through the shaft into the head
stem([P(x0 - 14, cy), P(x0 + 6, cy - 14), P(x0 + 22, cy + 14), P(x0 + 44, cy + 2), P(x0 + 56, cy - 5), P(x0 + 70, cy), P(x0 + 84, cy)])
stem([P(neck - 6, cy - 1), P(neck + 4, cy - 8), P(neck + 6, cy - 20), P(neck + 10, cy - 23)]); stem([P(neck - 6, cy + 1), P(neck + 4, cy + 8), P(neck + 6, cy + 20), P(neck + 10, cy + 23)])
carnation(neck + 22, cy, 0, 1.08)
tulip(neck + 10, cy - 22, -58, 0.62); tulip(neck + 10, cy + 22, 58, 0.62)
leaf(neck + 7, cy - 12, -20, 0.7, -1); leaf(neck + 7, cy + 12, 20, 0.7, 1)
tulip(x0 + 6, cy - 3, -28, 0.72); leaf(x0 + 10, cy + 2, 62, 0.62, -1); leaf(x0 - 8, cy - 5, 48, 0.6, -1)
leaf(x0 + 33, cy + 4, -50, 0.66, 1); leaf(x0 + 40, cy + 4, 34, 0.6, -1); blossom(x0 + 54, cy - 10, 6); blossom(x0 + 27, cy + 10.5, 5)
blossom(mid, cy, 10.5); blossom((a3 + a3 - flat) / 2, cy, 10.5, turq)
g.restoreGState()
// Bands: the lower one first, then the upper one with a gap around it, then the lower one again where it passes over.
func band(_ p: CGPath, _ gap: Bool = true) { if gap { g.addPath(p); g.setStrokeColor(casing); g.setLineWidth(10); g.strokePath() }; g.addPath(p); g.setStrokeColor(line); g.setLineWidth(5); g.strokePath() }
let up = strand(1), low = strand(-1)
band(low); band(up)
g.saveGState(); g.clip(to: CGRect(x: a2 - h - 14, y: cy - 14, width: 28, height: 28)); band(low); g.restoreGState()
for p in [up, low] { g.saveGState(); g.clip(to: [CGRect(x: tip - 14, y: cy - 20, width: 30, height: 40), CGRect(x: end - 10, y: cy - 14, width: 18, height: 28)]); band(p, false); g.restoreGState() }

g.restoreGState()

// Plates below the names, which Finder always writes in black on a picture.
if night { for x: CGFloat in [150, 570] { g.addPath(CGPath(roundedRect: CGRect(x: x - 62, y: 249, width: 124, height: 26), cornerWidth: 13, cornerHeight: 13, transform: nil)); g.setFillColor(c(0x8FEFE4)); g.fillPath() } }
NSGraphicsContext.current = NSGraphicsContext(cgContext: g, flipped: true)
func text(_ s: String, _ y: CGFloat, _ size: CGFloat, _ w: NSFont.Weight, _ a: CGFloat) { let t = NSAttributedString(string: s, attributes: [.font: NSFont.systemFont(ofSize: size, weight: w), .foregroundColor: (night ? NSColor.white : NSColor(cgColor: c(0x0F2A33))!).withAlphaComponent(a)]); t.draw(at: P((W - t.size().width) / 2, y)) }
text("Drag kirp into Applications", 36, 22, .semibold, 1)
text("macOS blocks the first launch? Allow it once in", 316, 12, .regular, 0.8)
text("System Settings → Privacy & Security → Open Anyway", 334, 12, .semibold, 0.9)
try! NSBitmapImageRep(cgImage: g.makeImage()!).representation(using: .png, properties: [:])!.write(to: URL(filePath: CommandLine.arguments[3]))
