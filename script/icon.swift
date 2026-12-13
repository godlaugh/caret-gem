import AppKit
let folder = URL(fileURLWithPath: CommandLine.arguments[1])
for n in [16,32,128,256,512] {
    for density in 1...2 {
        let px = n*density
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px,
                                   bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                   colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        let ctx = NSGraphicsContext(bitmapImageRep: rep)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = ctx
        let g = ctx.cgContext
        g.scaleBy(x: CGFloat(px)/128, y: CGFloat(px)/128)
        let tile = NSBezierPath(roundedRect: NSRect(x: 12, y: 12, width: 104, height: 104), xRadius: 24, yRadius: 24)
        NSGradient(starting: NSColor(white: 0.09, alpha: 1), ending: NSColor(white: 0.24, alpha: 1))!.draw(in: tile, angle: 90)
        g.translateBy(x:64,y:64)
        g.rotate(by:.pi/4)
        let path = NSBezierPath(roundedRect: NSRect(x: -30, y: -30, width: 60, height: 60), xRadius: 9, yRadius: 9)
        path.addClip()
        NSGradient(starting: .systemBlue, ending: .cyan)!.draw(in: path, angle: 0)
        let left = NSBezierPath()
        left.move(to: CGPoint(x:-32,y:-32))
        left.line(to: CGPoint(x:-32,y:32))
        left.line(to: CGPoint(x:32,y:32))
        left.close()
        NSGradient(starting: .systemRed, ending: .systemYellow)!.draw(in: left, angle: 80)
        let line = NSBezierPath()
        line.move(to: CGPoint(x:-32,y:-32))
        line.line(to: CGPoint(x:32,y:32))
        line.lineWidth = 4
        NSColor.white.setStroke()
        line.stroke()
        NSGraphicsContext.restoreGraphicsState()
        let name = "icon_\(n)x\(n)" + (density == 2 ? "@2x" : "") + ".png"
        try rep.representation(using: .png, properties: [:])!.write(to: folder.appendingPathComponent(name))
    }
}
