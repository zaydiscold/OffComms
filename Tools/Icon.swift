import AppKit

let folder = URL(fileURLWithPath:CommandLine.arguments[1])
for base in [16,32,128,256,512] {
    for multiple in 1...2 {
        let n = base * multiple
        let image = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:n,pixelsHigh:n,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep:image)
        let scale = CGFloat(n)/1024
        NSGraphicsContext.current!.cgContext.scaleBy(x:scale,y:scale)
        let tile = NSBezierPath(roundedRect:NSRect(x:96,y:96,width:832,height:832),xRadius:194,yRadius:194)
        NSGradient(starting:NSColor(srgbRed:0.05,green:0.09,blue:0.13,alpha:1),
                   ending:NSColor(srgbRed:0.15,green:0.24,blue:0.27,alpha:1))!.draw(in:tile,angle:90)
        NSColor.white.withAlphaComponent(0.16).setStroke()
        tile.lineWidth = 8
        tile.stroke()
        NSColor(srgbRed:0.42,green:1,blue:0.82,alpha:1).setFill()
        for (index,height) in [106,242,430,296,154].enumerated() {
            let rect = NSRect(x:253 + index*111,y:512-height/2,width:74,height:height)
            NSBezierPath(roundedRect:rect,xRadius:37,yRadius:37).fill()
        }
        let line = NSBezierPath()
        line.move(to:NSPoint(x:293,y:742))
        line.line(to:NSPoint(x:731,y:282))
        line.lineCapStyle = .round
        NSColor(srgbRed:0.09,green:0.15,blue:0.19,alpha:1).setStroke()
        line.lineWidth = 115
        line.stroke()
        NSColor.white.setStroke()
        line.lineWidth = 57
        line.stroke()
        NSGraphicsContext.restoreGraphicsState()
        let name = "icon_\(base)x\(base)" + (multiple == 2 ? "@2x" : "") + ".png"
        try image.representation(using:.png,properties:[:])!.write(to:folder.appendingPathComponent(name))
    }
}
