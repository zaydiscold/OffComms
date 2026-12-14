import AppKit

let w = 620, h = 464
for density in 1...2 {
    let bitmap = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:w*density,pixelsHigh:h*density,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep:bitmap)
    NSGraphicsContext.current!.cgContext.scaleBy(x:CGFloat(density),y:CGFloat(density))
    let mint = NSColor(srgbRed:0.49,green:0.96,blue:0.81,alpha:1)
    let base = NSColor(srgbRed:0.055,green:0.077,blue:0.094,alpha:1)
    base.setFill()
    NSRect(x:0,y:0,width:w,height:h).fill()
    let glow = NSGradient(starting:mint.withAlphaComponent(0.12),ending:mint.withAlphaComponent(0))!
    glow.draw(fromCenter:NSPoint(x:310,y:490),radius:0,toCenter:NSPoint(x:310,y:490),radius:345,options:[])
    func text(_ label:String, _ y:CGFloat, _ size:CGFloat, _ weight:NSFont.Weight, _ color:NSColor) {
        let font = NSFont.systemFont(ofSize:size,weight:weight)
        let options:[NSAttributedString.Key:Any] = [.font:font,.foregroundColor:color]
        let string = label as NSString
        let width = string.size(withAttributes:options).width
        string.draw(at:NSPoint(x:(620-width)/2,y:464-y-size),withAttributes:options)
    }
    text("OffComms",24,28,.bold,.white)
    text("Drag both items to their folders.",65,15,.medium,mint)
    for y in [158,308] {
        let panel = NSBezierPath(roundedRect:NSRect(x:26,y:464-y-82,width:568,height:138),xRadius:22,yRadius:22)
        NSColor(srgbRed:0.895,green:0.943,blue:0.931,alpha:1).setFill(); panel.fill()
        NSColor.white.withAlphaComponent(0.1).setStroke(); panel.stroke()
        let arrow = NSBezierPath()
        let center = CGFloat(464-y)
        arrow.move(to:NSPoint(x:273,y:center)); arrow.line(to:NSPoint(x:347,y:center))
        arrow.move(to:NSPoint(x:336,y:center+11)); arrow.line(to:NSPoint(x:347,y:center)); arrow.line(to:NSPoint(x:336,y:center-11))
        arrow.lineWidth=3; arrow.lineCapStyle = .round; arrow.lineJoinStyle = .round
        NSColor(srgbRed:0.05,green:0.41,blue:0.34,alpha:1).setStroke(); arrow.stroke()
    }
    text("Open OffComms in Applications. Restart your Mac if the mic is missing.",403,13,.regular,.white.withAlphaComponent(0.85))
    NSGraphicsContext.restoreGraphicsState()
    let suffix = density == 1 ? "" : "@2x"
    try bitmap.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:"build/Install" + suffix + ".png"))
}
