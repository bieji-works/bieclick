import AppKit
let dir = URL(fileURLWithPath:"bieclick.iconset")
try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true)
for size in [16,32,128,256,512] {
    for scale in [1,2] {
        let n = size * scale
        let rep = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:n,pixelsHigh:n,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep:rep)
        let ctx = NSGraphicsContext.current!.cgContext
        ctx.scaleBy(x:CGFloat(n)/1024,y:CGFloat(n)/1024)
        let outline = NSBezierPath(roundedRect:NSRect(x:82,y:82,width:860,height:860),xRadius:201,yRadius:201)
        NSGradient(starting:NSColor(srgbRed:0.06,green:0.65,blue:0.58,alpha:1),ending:NSColor(srgbRed:0.01,green:0.28,blue:0.34,alpha:1))!.draw(in:outline,angle:260)
        let ring = NSBezierPath(ovalIn:NSRect(x:315,y:248,width:418,height:418))
        ring.lineWidth = 96; NSColor.white.setStroke();ring.stroke()
        let line = NSBezierPath();line.move(to:NSPoint(x:315,y:457));line.line(to:NSPoint(x:315,y:770))
        line.lineWidth = 96;line.lineCapStyle = .round;line.stroke()
        NSColor(srgbRed:0.95,green:1,blue:0.61,alpha:1).setFill()
        let arrow = NSBezierPath()
        for (i,p) in [(520,470),(796,378),(686,340),(767,244),(710,197),(628,299),(573,206)].enumerated() {
            let point = NSPoint(x:p.0,y:p.1)
            if i==0 {arrow.move(to:point)} else {arrow.line(to:point)}
        }
        arrow.close();arrow.fill()
        NSGraphicsContext.restoreGraphicsState()
        let suffix = scale==2 ? "@2x":""
        try rep.representation(using:.png,properties:[:])!.write(to:dir.appendingPathComponent("icon_\(size)x\(size)\(suffix).png"))
    }
}
