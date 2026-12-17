import AppKit

enum Bean {
    static func outline(in r: CGRect) -> CGPath {
        let s = min(r.width, r.height)
        var t = transform(in: r)
        return CGPath(ellipseIn: CGRect(x: -0.32 * s, y: -0.44 * s, width: 0.64 * s, height: 0.88 * s), transform: &t)
    }

    static func crease(in r: CGRect) -> CGPath {
        let s = min(r.width, r.height)
        let t = transform(in: r)
        let p = CGMutablePath()
        p.move(to: CGPoint(x: 0, y: -0.37 * s), transform: t)
        p.addCurve(to: CGPoint(x: 0, y: 0.37 * s),
                   control1: CGPoint(x: -0.17 * s, y: -0.12 * s),
                   control2: CGPoint(x: 0.17 * s, y: 0.12 * s), transform: t)
        return p
    }

    private static func transform(in r: CGRect) -> CGAffineTransform {
        CGAffineTransform(translationX: r.midX, y: r.midY).rotated(by: 35 * .pi / 180)
    }

    static func image(level: Double, size: CGFloat = 18) -> NSImage {
        let img = NSImage(size: NSSize(width: size, height: size), flipped: true) { rect in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            let r = rect.insetBy(dx: 0.5, dy: 0.5)
            let bean = outline(in: r)
            ctx.setLineCap(.round)
            ctx.setStrokeColor(.black)
            ctx.setFillColor(.black)
            ctx.setLineWidth(size / 13)
            ctx.addPath(outline(in: r.insetBy(dx: 0.4, dy: 0.4)))
            ctx.strokePath()
            if level > 0 {
                ctx.saveGState()
                ctx.addPath(bean)
                ctx.clip()
                let top = r.maxY - r.height * (0.08 + 0.84 * min(level, 1))
                ctx.fill(CGRect(x: r.minX, y: top, width: r.width, height: r.maxY - top))
                ctx.restoreGState()
            }
            ctx.setBlendMode(level > 0.5 ? .clear : .normal)
            ctx.setLineWidth(level > 0.5 ? size / 11 : size / 13)
            ctx.addPath(crease(in: r))
            ctx.strokePath()
            return true
        }
        img.isTemplate = true
        img.accessibilityDescription = "Caffeina"
        return img
    }
}
