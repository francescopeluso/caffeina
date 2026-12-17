import AppKit
import CoreImage

let dir = CommandLine.arguments[1]
let side = 1024

func render(_ name: String, blur: Double = 0, _ draw: (CGContext) -> Void) {
    let space = CGColorSpace(name: CGColorSpace.displayP3)!
    let ctx = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    draw(ctx)
    var image = CIImage(cgImage: ctx.makeImage()!)
    if blur > 0 {
        image = image.clampedToExtent().applyingGaussianBlur(sigma: blur).cropped(to: CGRect(x: 0, y: 0, width: side, height: side))
    }
    let out = CIContext().createCGImage(image, from: image.extent)!
    let rep = NSBitmapImageRep(cgImage: out)
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(dir)/\(name).png"))
}

func p3(_ r: Double, _ g: Double, _ b: Double, _ a: Double = 1) -> CGColor {
    CGColor(colorSpace: CGColorSpace(name: CGColorSpace.displayP3)!, components: [r, g, b, a])!
}

let tilt = -35 * Double.pi / 180
let rx = 215.0, ry = 300.0, gap = 30.0

func beanSpace(_ ctx: CGContext) {
    ctx.translateBy(x: 512, y: 512)
    ctx.rotate(by: tilt)
}

func crease() -> CGMutablePath {
    let p = CGMutablePath()
    p.move(to: CGPoint(x: 18, y: ry + 30))
    p.addCurve(to: CGPoint(x: -18, y: -ry - 30), control1: CGPoint(x: -190, y: 120), control2: CGPoint(x: 190, y: -120))
    return p
}

func half(_ name: String, side sign: Double) {
    render(name) { ctx in
        beanSpace(ctx)
        let region = crease()
        region.addLine(to: CGPoint(x: -18, y: -ry - 200))
        region.addLine(to: CGPoint(x: sign * 600, y: -ry - 200))
        region.addLine(to: CGPoint(x: sign * 600, y: ry + 200))
        region.addLine(to: CGPoint(x: 18, y: ry + 200))
        region.closeSubpath()
        ctx.addEllipse(in: CGRect(x: -rx, y: -ry, width: 2 * rx, height: 2 * ry))
        ctx.clip()
        ctx.addPath(region)
        ctx.clip()

        let shade = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.displayP3), colors: [
            p3(0.36, 0.24, 0.18), p3(0.17, 0.10, 0.07), p3(0.07, 0.04, 0.03),
        ] as CFArray, locations: [0, 0.55, 1])!
        ctx.drawRadialGradient(shade, startCenter: CGPoint(x: sign * 90 - 40, y: 140), startRadius: 0,
                               endCenter: CGPoint(x: sign * 40, y: -20), endRadius: 380, options: [.drawsAfterEndLocation])

        for (width, alpha) in [(gap + 70, 0.22), (gap + 34, 0.32)] {
            ctx.addPath(crease())
            ctx.setLineWidth(width)
            ctx.setLineCap(.round)
            ctx.setStrokeColor(p3(0.03, 0.02, 0.01, alpha))
            ctx.strokePath()
        }
        ctx.setBlendMode(.clear)
        ctx.addPath(crease())
        ctx.setLineWidth(gap)
        ctx.strokePath()
    }
}

half("bean-left", side: -1)
half("bean-right", side: 1)

render("rim", blur: 10) { ctx in
    let rect = CGRect(x: 0, y: 0, width: side, height: side).insetBy(dx: 8, dy: 8)
    let rr = CGPath(roundedRect: rect, cornerWidth: 222, cornerHeight: 222, transform: nil)
    ctx.addPath(rr)
    ctx.setLineWidth(40)
    ctx.replacePathWithStrokedPath()
    ctx.clip()
    let steps = 720
    for i in 0..<steps {
        let a0 = Double(i) / Double(steps) * 2 * .pi, a1 = Double(i + 1) / Double(steps) * 2 * .pi + 0.002
        let c = NSColor(hue: Double(i) / Double(steps), saturation: 0.6, brightness: 1, alpha: 1).usingColorSpace(.displayP3)!
        ctx.setFillColor(p3(c.redComponent, c.greenComponent, c.blueComponent))
        ctx.move(to: CGPoint(x: 512, y: 512))
        ctx.addLine(to: CGPoint(x: 512 + 800 * cos(a0 + .pi / 4), y: 512 + 800 * sin(a0 + .pi / 4)))
        ctx.addLine(to: CGPoint(x: 512 + 800 * cos(a1 + .pi / 4), y: 512 + 800 * sin(a1 + .pi / 4)))
        ctx.closePath()
        ctx.fillPath()
    }
}
