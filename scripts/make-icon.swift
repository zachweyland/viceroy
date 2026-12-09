// Draws Viceroy's icon artwork: a viceroy butterfly (orange wings, black veins, black dotted
// margins, and the black line across the hindwing that tells it apart from a monarch).
//
//   swift scripts/make-icon.swift Resources/AppIcon-1024.png
//       full icon: sage squircle on the macOS 824/1024 grid with a soft shadow (.icns, macOS < 26)
//   swift scripts/make-icon.swift Resources/AppIcon.icon/Assets/butterfly.png --layer
//       the butterfly alone on a transparent canvas: the foreground layer of AppIcon.icon
//   swift scripts/make-icon.swift out.png --logo square-logo.png
//       personal builds: someone else's square logo in the same squircle
import AppKit

let args = CommandLine.arguments
let out = args.count > 1 ? args[1] : "AppIcon-1024.png"
let layerOnly = args.contains("--layer")
let logoPath = args.firstIndex(of: "--logo").flatMap { args.indices.contains($0 + 1) ? args[$0 + 1] : nil }

let size = 1024
let space = CGColorSpace(name: CGColorSpace.sRGB)!
let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                    space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
}

func superellipse(in rect: CGRect, n: CGFloat = 5) -> CGPath {
    let path = CGMutablePath()
    for i in 0...720 {
        let t = CGFloat(i) / 720 * 2 * .pi, c = cos(t), s = sin(t)
        let p = CGPoint(x: rect.midX + rect.width / 2 * (c < 0 ? -1 : 1) * pow(abs(c), 2 / n),
                        y: rect.midY + rect.height / 2 * (s < 0 ? -1 : 1) * pow(abs(s), 2 / n))
        i == 0 ? path.move(to: p) : path.addLine(to: p)
    }
    path.closeSubpath()
    return path
}

func bezier(_ p0: CGPoint, _ c1: CGPoint, _ c2: CGPoint, _ p1: CGPoint, _ t: CGFloat) -> CGPoint {
    let u = 1 - t
    return CGPoint(x: u*u*u*p0.x + 3*u*u*t*c1.x + 3*u*t*t*c2.x + t*t*t*p1.x,
                   y: u*u*u*p0.y + 3*u*u*t*c1.y + 3*u*t*t*c2.y + t*t*t*p1.y)
}

// MARK: - Butterfly, in unit space (right wings; mirrored for the left)

struct Wings {
    let fore: CGPath, hind: CGPath
    let foreOuter: (CGPoint, CGPoint, CGPoint, CGPoint)   // tip → outer margin
    let hindOuter: (CGPoint, CGPoint, CGPoint, CGPoint)   // outer corner → lower lobe
    let foreBase: CGPoint, hindBase: CGPoint
}

func wings(_ P: (CGFloat, CGFloat) -> CGPoint) -> Wings {
    let fb = P(0.03, -0.04), ft = P(0.40, 0.33), fo = P(0.36, -0.05)
    let foreOuter = (ft, P(0.47, 0.30), P(0.44, 0.08), fo)
    let fore = CGMutablePath()
    fore.move(to: fb)
    fore.addCurve(to: ft, control1: P(0.12, 0.16), control2: P(0.24, 0.30))
    fore.addCurve(to: fo, control1: foreOuter.1, control2: foreOuter.2)
    fore.addCurve(to: fb, control1: P(0.24, -0.10), control2: P(0.10, -0.08))
    fore.closeSubpath()
    let hb = P(0.03, -0.06), ho = P(0.33, -0.10), hl = P(0.12, -0.38)
    let hindOuter = (ho, P(0.38, -0.20), P(0.24, -0.40), hl)
    let hind = CGMutablePath()
    hind.move(to: hb)
    hind.addCurve(to: ho, control1: P(0.14, -0.02), control2: P(0.28, -0.02))
    hind.addCurve(to: hl, control1: hindOuter.1, control2: hindOuter.2)
    hind.addCurve(to: hb, control1: P(0.04, -0.36), control2: P(0.01, -0.16))
    hind.closeSubpath()
    return Wings(fore: fore, hind: hind, foreOuter: foreOuter, hindOuter: hindOuter, foreBase: fb, hindBase: hb)
}

/// Draws the butterfly with its wings' bounding box centred on `center`, `k` points per unit.
func drawButterfly(center: CGPoint, k: CGFloat) {
    let unit = wings { CGPoint(x: $0, y: $1) }
    let box = unit.fore.boundingBoxOfPath.union(unit.hind.boundingBoxOfPath)
    let o = CGPoint(x: center.x, y: center.y - box.midY * k)
    let ink = color(0x14110F), spot = color(0xFFF8EC)
    let orange = CGGradient(colorsSpace: space, colors: [color(0xF6A23A), color(0xD9661C)] as CFArray, locations: [0, 1])!

    for sx: CGFloat in [1, -1] {
        func P(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: o.x + sx * x * k, y: o.y + y * k) }
        let w = wings(P)
        let parts: [(CGPath, (CGPoint, CGPoint, CGPoint, CGPoint), [CGPoint], Bool)] = [
            (w.hind, w.hindOuter, [P(0.30, -0.22), P(0.22, -0.34)], false),
            (w.fore, w.foreOuter, [P(0.44, 0.20), P(0.42, 0.06), P(0.26, -0.06)], true),
        ]
        for (wing, outer, veins, isFore) in parts {
            ctx.saveGState()
            ctx.addPath(wing)
            ctx.clip()
            ctx.drawLinearGradient(orange, start: CGPoint(x: 0, y: o.y + 0.35 * k), end: CGPoint(x: 0, y: o.y - 0.4 * k), options: [])
            ctx.setStrokeColor(ink)
            ctx.setLineCap(.round)
            // Veins fanning out from the body.
            ctx.setLineWidth(0.016 * k)
            let base = isFore ? w.foreBase : w.hindBase
            for v in veins {
                ctx.move(to: base)
                ctx.addQuadCurve(to: v, control: P(isFore ? 0.20 : 0.16, isFore ? 0.06 : -0.12))
                ctx.strokePath()
            }
            if isFore {
                // Black wing tip.
                let tip = P(0.47, 0.36)
                ctx.setFillColor(ink)
                ctx.fillEllipse(in: CGRect(x: tip.x - 0.16 * k, y: tip.y - 0.16 * k, width: 0.32 * k, height: 0.32 * k))
            } else {
                // The viceroy's tell: a black line across the hindwing, parallel to its edge.
                let c = P(0.02, -0.10), f: CGFloat = 0.72
                func pull(_ q: CGPoint) -> CGPoint { CGPoint(x: c.x + (q.x - c.x) * f, y: c.y + (q.y - c.y) * f) }
                ctx.setLineWidth(0.028 * k)
                ctx.move(to: pull(outer.0))
                ctx.addCurve(to: pull(outer.3), control1: pull(outer.1), control2: pull(outer.2))
                ctx.strokePath()
            }
            // Black margin (the stroke is clipped to the wing, so it lands inside the edge).
            ctx.addPath(wing)
            ctx.setLineWidth(0.075 * k)
            ctx.strokePath()
            // White spots along the outer margin.
            ctx.setFillColor(spot)
            let middle = CGPoint(x: (outer.0.x + outer.3.x) / 2 - sx * 0.08 * k, y: (outer.0.y + outer.3.y) / 2)
            for n in 1...4 {
                let p = bezier(outer.0, outer.1, outer.2, outer.3, CGFloat(n) / 5)
                let dx = middle.x - p.x, dy = middle.y - p.y, d = max(hypot(dx, dy), 1)
                let q = CGPoint(x: p.x + dx / d * 0.018 * k, y: p.y + dy / d * 0.018 * k)
                let r = 0.009 * k
                ctx.fillEllipse(in: CGRect(x: q.x - r, y: q.y - r, width: 2 * r, height: 2 * r))
            }
            ctx.restoreGState()
        }
    }

    // Body: tapered abdomen, thorax, head and clubbed antennae.
    func B(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: o.x + x * k, y: o.y + y * k) }
    ctx.setFillColor(ink)
    ctx.setStrokeColor(ink)
    let abdomen = CGMutablePath()
    abdomen.move(to: B(0, -0.04))
    abdomen.addCurve(to: B(0, -0.33), control1: B(0.036, -0.08), control2: B(0.018, -0.30))
    abdomen.addCurve(to: B(0, -0.04), control1: B(-0.018, -0.30), control2: B(-0.036, -0.08))
    ctx.addPath(abdomen)
    ctx.fillPath()
    ctx.fillEllipse(in: CGRect(x: o.x - 0.034 * k, y: o.y - 0.08 * k, width: 0.068 * k, height: 0.17 * k))
    ctx.fillEllipse(in: CGRect(x: o.x - 0.026 * k, y: o.y + 0.075 * k, width: 0.052 * k, height: 0.05 * k))
    ctx.setLineWidth(0.011 * k)
    ctx.setLineCap(.round)
    for sx: CGFloat in [1, -1] {
        ctx.move(to: B(sx * 0.01, 0.12))
        ctx.addQuadCurve(to: B(sx * 0.10, 0.29), control: B(sx * 0.03, 0.24))
        ctx.strokePath()
        let t = B(sx * 0.10, 0.29)
        ctx.fillEllipse(in: CGRect(x: t.x - 0.014 * k, y: t.y - 0.014 * k, width: 0.028 * k, height: 0.028 * k))
    }
    ctx.setFillColor(spot)
    for (x, y) in [(-0.012, 0.10), (0.012, 0.10), (-0.016, 0.03), (0.016, 0.03)] as [(CGFloat, CGFloat)] {
        let q = B(x, y)
        ctx.fillEllipse(in: CGRect(x: q.x - 0.006 * k, y: q.y - 0.006 * k, width: 0.012 * k, height: 0.012 * k))
    }
}

// MARK: - Output

let canvas = CGFloat(size)
if layerOnly {
    // Icon Composer layer: full-bleed 1024 canvas, the system applies the tile shape and margins.
    drawButterfly(center: CGPoint(x: canvas / 2, y: canvas / 2), k: canvas * 0.84)
} else {
    let tile: CGFloat = 824
    let rect = CGRect(x: (canvas - tile) / 2, y: (canvas - tile) / 2 + 10, width: tile, height: tile)
    let shape = superellipse(in: rect)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -12), blur: 28, color: color(0x000000, 0.30))
    ctx.addPath(shape)
    ctx.setFillColor(color(0xB9CDA9))
    ctx.fillPath()
    ctx.restoreGState()
    ctx.saveGState()
    ctx.addPath(shape)
    ctx.clip()
    if let logoPath {
        guard let src = CGImageSourceCreateWithURL(URL(fileURLWithPath: logoPath) as CFURL, nil),
              let logo = CGImageSourceCreateImageAtIndex(src, 0, nil) else { fatalError("can't read \(logoPath)") }
        ctx.interpolationQuality = .high
        ctx.draw(logo, in: rect)
    } else {
        // Sage, lighter at the top (the same colours as AppIcon.icon's light appearance).
        let bg = CGGradient(colorsSpace: space, colors: [color(0xDDE8D3), color(0xB9CDA9)] as CFArray, locations: [0, 1])!
        ctx.drawLinearGradient(bg, start: CGPoint(x: 0, y: rect.maxY), end: CGPoint(x: 0, y: rect.minY), options: [])
        drawButterfly(center: CGPoint(x: rect.midX, y: rect.midY), k: tile * 0.84)
    }
    ctx.restoreGState()
}

let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
print("wrote \(out)")
