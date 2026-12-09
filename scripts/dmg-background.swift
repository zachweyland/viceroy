// Draws the disk image window background: 660×400 pt, written at 1x and 2x.
//   swift scripts/dmg-background.swift <out.png> <out@2x.png>
// The app icon sits at (180, 190) and Applications at (480, 190) (see scripts/dmg-settings.py).
// Between them, a dotted flight path (the dots echo the white spots on a viceroy's wing
// margins) loops once and lands on Applications.
import AppKit

let W: CGFloat = 660, H: CGFloat = 400
let space = CGColorSpace(name: CGColorSpace.sRGB)!

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
}

func render(scale: CGFloat, to path: String) {
    let ctx = CGContext(data: nil, width: Int(W * scale), height: Int(H * scale), bitsPerComponent: 8, bytesPerRow: 0,
                        space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.scaleBy(x: scale, y: scale)
    // Flip to top-left origin, like Finder's icon coordinates.
    ctx.translateBy(x: 0, y: H)
    ctx.scaleBy(x: 1, y: -1)

    // Sage, a touch deeper toward the bottom, with soft light behind the two icons.
    let bg = CGGradient(colorsSpace: space, colors: [color(0xE6EEDF), color(0xCBD9BF)] as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(bg, start: CGPoint(x: 0, y: 0), end: CGPoint(x: 0, y: H), options: [])
    let glow = CGGradient(colorsSpace: space, colors: [color(0xFFFFFF, 0.45), color(0xFFFFFF, 0)] as CFArray, locations: [0, 1])!
    for x in [180.0, 480.0] {
        ctx.drawRadialGradient(glow, startCenter: CGPoint(x: x, y: 185), startRadius: 0,
                               endCenter: CGPoint(x: x, y: 185), endRadius: 120, options: [])
    }

    // Flight path: leaves the app's right side, rises, loops once, and comes down onto Applications.
    func P(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }
    let segments: [(CGPoint, CGPoint, CGPoint, CGPoint)] = [
        (P(258, 170), P(282, 140), P(300, 112), P(330, 112)),
        (P(330, 112), P(372, 112), P(360, 156), P(328, 150)),
        (P(328, 150), P(300, 144), P(318, 112), P(352, 118)),
        (P(352, 118), P(380, 122), P(396, 146), P(404, 166)),
    ]
    func point(_ s: (CGPoint, CGPoint, CGPoint, CGPoint), _ t: CGFloat) -> CGPoint {
        let u = 1 - t
        return CGPoint(x: u*u*u*s.0.x + 3*u*u*t*s.1.x + 3*u*t*t*s.2.x + t*t*t*s.3.x,
                       y: u*u*u*s.0.y + 3*u*u*t*s.1.y + 3*u*t*t*s.2.y + t*t*t*s.3.y)
    }
    // Evenly spaced dots: walk the curves in small steps and drop one every 9 pt.
    var dots: [CGPoint] = []
    var last = segments[0].0, travelled: CGFloat = 0, nextDot: CGFloat = 0
    for seg in segments {
        for i in 0...400 {
            let p = point(seg, CGFloat(i) / 400)
            travelled += hypot(p.x - last.x, p.y - last.y)
            last = p
            if travelled >= nextDot { dots.append(p); nextDot = travelled + 9 }
        }
    }
    for (i, p) in dots.enumerated() {
        let t = CGFloat(i) / CGFloat(max(dots.count - 1, 1))
        let r = 1.3 + 1.0 * t
        ctx.setFillColor(color(0x14110F, 0.28 + 0.22 * t))
        ctx.fillEllipse(in: CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r))
    }
    // Landing mark: a small orange dot with a ring.
    let end = CGPoint(x: 410, y: 172)
    ctx.setFillColor(color(0xE9772A))
    ctx.fillEllipse(in: CGRect(x: end.x - 4, y: end.y - 4, width: 8, height: 8))
    ctx.setStrokeColor(color(0xE9772A, 0.35))
    ctx.setLineWidth(1.5)
    ctx.strokeEllipse(in: CGRect(x: end.x - 8, y: end.y - 8, width: 16, height: 16))

    // One line of instruction.
    let text = NSAttributedString(string: "Drag Viceroy into Applications", attributes: [
        .font: NSFont.systemFont(ofSize: 13, weight: .medium),
        .foregroundColor: NSColor(cgColor: color(0x14110F, 0.55))!,
    ])
    NSGraphicsContext.saveGraphicsState()
    let gctx = NSGraphicsContext(cgContext: ctx, flipped: true)
    NSGraphicsContext.current = gctx
    let size = text.size()
    text.draw(at: NSPoint(x: (W - size.width) / 2, y: 320))
    NSGraphicsContext.restoreGraphicsState()

    let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
    rep.size = NSSize(width: W, height: H)  // 72 dpi at 1x, 144 dpi at 2x
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
}

render(scale: 1, to: CommandLine.arguments[1])
render(scale: 2, to: CommandLine.arguments[2])
print("wrote \(CommandLine.arguments[1]) and \(CommandLine.arguments[2])")
