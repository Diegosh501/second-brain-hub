import AppKit
import CoreGraphics

let output = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
let space = CGColorSpace(name: CGColorSpace.sRGB)!
func ink(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor {
    CGColor(red: r, green: g, blue: b, alpha: a)
}
func shape(_ draw: (CGMutablePath) -> Void) -> CGPath {
    let path = CGMutablePath(); draw(path); return path
}
func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }
func gradient(_ colors: [CGColor]) -> CGGradient {
    CGGradient(colorsSpace: space, colors: colors as CFArray, locations: nil)!
}
func render(_ pixels: Int) -> Data {
    let opaque = CommandLine.arguments.contains("--ios")
    let alpha = opaque ? CGImageAlphaInfo.noneSkipLast : .premultipliedLast
    let c = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
                      space: space, bitmapInfo: alpha.rawValue)!
    if opaque {
        c.setFillColor(ink(0.045, 0.055, 0.11)); c.fill(CGRect(x: 0, y: 0, width: pixels, height: pixels))
    }
    let scale = CGFloat(pixels) / 1024
    c.scaleBy(x: scale, y: scale)
    let tile = CGPath(roundedRect: CGRect(x: 70, y: 70, width: 884, height: 884),
                      cornerWidth: 207, cornerHeight: 207, transform: nil)
    func fill(_ color: CGColor, _ path: CGPath) {
        c.setFillColor(color); c.addPath(path); c.fillPath()
    }
    func stroke(_ width: CGFloat, _ color: CGColor, _ path: CGPath) {
        c.setStrokeColor(color); c.setLineWidth(width); c.setLineCap(.round); c.setLineJoin(.round)
        c.addPath(path); c.strokePath()
    }
    func paint(_ path: CGPath, _ colors: [CGColor], from: CGPoint, to: CGPoint) {
        c.saveGState(); c.addPath(path); c.clip()
        c.drawLinearGradient(gradient(colors), start: from, end: to,
                             options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        c.restoreGState()
    }
    c.saveGState()
    c.setShadow(offset: CGSize(width: 0, height: -15), blur: 33, color: ink(0, 0, 0, 0.41))
    fill(ink(0.08, 0.09, 0.15), tile)
    c.restoreGState()
    paint(tile, [ink(0.13, 0.15, 0.26), ink(0.045, 0.055, 0.11)], from: p(199, 932), to: p(785, 149))
    stroke(3, ink(0.79, 0.82, 1, 0.17), tile)

    // Tabbed archive silhouette, intentionally unrelated to any character outline.
    let folder = shape {
        $0.move(to: p(204, 349))
        $0.addLine(to: p(204, 667))
        $0.addQuadCurve(to: p(261, 725), control: p(204, 725))
        $0.addLine(to: p(400, 725))
        $0.addQuadCurve(to: p(437, 710), control: p(421, 725))
        $0.addLine(to: p(484, 666))
        $0.addQuadCurve(to: p(521, 651), control: p(499, 651))
        $0.addLine(to: p(754, 651))
        $0.addQuadCurve(to: p(820, 586), control: p(820, 651))
        $0.addLine(to: p(820, 349))
        $0.addQuadCurve(to: p(763, 292), control: p(820, 292))
        $0.addLine(to: p(261, 292))
        $0.addQuadCurve(to: p(204, 349), control: p(204, 292))
        $0.closeSubpath()
    }
    c.saveGState()
    c.setShadow(offset: CGSize(width: 0, height: -19), blur: 29, color: ink(0, 0, 0, 0.47))
    fill(ink(0.38, 0.32, 0.72), folder)
    c.restoreGState()
    paint(folder, [ink(0.79, 0.73, 1), ink(0.52, 0.43, 0.88), ink(0.29, 0.26, 0.60)],
          from: p(280, 744), to: p(686, 292))
    stroke(4, ink(0.89, 0.86, 1, 0.52), folder)

    if pixels >= 48 {
        // Spine and leading edge: a field manual tucked into the archive.
        let spine = shape {
            $0.move(to: p(242, 670))
            $0.addLine(to: p(242, 359))
            $0.addQuadCurve(to: p(267, 330), control: p(242, 334))
        }
        stroke(15, ink(0.23, 0.21, 0.48, 0.56), spine)
        let tabLine = shape { $0.move(to: p(280, 689)); $0.addLine(to: p(389, 689)) }
        stroke(10, ink(0.96, 0.90, 0.81, 0.62), tabLine)
    }

    // A single industrial visor cutout with asymmetrical corners and a shallow bridge.
    let visor = shape {
        $0.move(to: p(270, 553))
        $0.addQuadCurve(to: p(301, 583), control: p(276, 578))
        $0.addLine(to: p(466, 556))
        $0.addLine(to: p(509, 537))
        $0.addLine(to: p(555, 556))
        $0.addLine(to: p(742, 585))
        $0.addQuadCurve(to: p(774, 553), control: p(769, 588))
        $0.addLine(to: p(751, 470))
        $0.addQuadCurve(to: p(714, 435), control: p(744, 446))
        $0.addLine(to: p(588, 405))
        $0.addQuadCurve(to: p(555, 412), control: p(571, 402))
        $0.addLine(to: p(520, 440))
        $0.addQuadCurve(to: p(501, 441), control: p(510, 447))
        $0.addLine(to: p(455, 415))
        $0.addQuadCurve(to: p(419, 411), control: p(441, 407))
        $0.addLine(to: p(322, 433))
        $0.addQuadCurve(to: p(288, 464), control: p(296, 439))
        $0.closeSubpath()
    }
    paint(visor, [ink(0.15, 0.16, 0.29), ink(0.06, 0.07, 0.14)], from: p(468, 589), to: p(520, 405))
    stroke(3, ink(0.10, 0.10, 0.25, 0.35), visor)
    let eyeLeft = shape {
        $0.move(to: p(322, 530)); $0.addLine(to: p(458, 505))
        $0.addLine(to: p(434, 473)); $0.addLine(to: p(344, 487)); $0.closeSubpath()
    }
    let eyeRight = shape {
        $0.move(to: p(565, 505)); $0.addLine(to: p(725, 534))
        $0.addLine(to: p(703, 486)); $0.addLine(to: p(587, 471)); $0.closeSubpath()
    }
    let mint = ink(0.67, 1, 0.89)
    fill(mint, eyeLeft); fill(mint, eyeRight)
    if pixels >= 48 {
        let drawer = shape { $0.move(to: p(279, 344)); $0.addLine(to: p(717, 344)) }
        stroke(9, ink(0.76, 0.70, 1, 0.45), drawer)
        fill(mint, CGPath(ellipseIn: CGRect(x: 748, y: 336, width: 17, height: 17), transform: nil))
    }
    return NSBitmapImageRep(cgImage: c.makeImage()!).representation(using: .png, properties: [:])!
}
if CommandLine.arguments.contains("--ios") {
    try render(1024).write(to: output.appendingPathComponent("AppIcon.png"))
    exit(0)
}
for n in [16, 32, 128, 256, 512] {
    try render(n).write(to: output.appendingPathComponent("icon_\(n)x\(n).png"))
    try render(n * 2).write(to: output.appendingPathComponent("icon_\(n)x\(n)@2x.png"))
}
