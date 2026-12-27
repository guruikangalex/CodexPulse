import AppKit
let folder=URL(fileURLWithPath:".pulse/Pulse.iconset")
try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
for size in [16,32,128,256,512] {
    for scale in [1,2] {
        let n=size*scale
        let rep=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:n,pixelsHigh:n,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current=NSGraphicsContext(bitmapImageRep:rep)
        let c=NSGraphicsContext.current!.cgContext
        c.scaleBy(x:CGFloat(n)/1024,y:CGFloat(n)/1024)
        let rect=NSBezierPath(roundedRect:NSRect(x:96,y:96,width:832,height:832),xRadius:196,yRadius:196)
        NSGradient(starting:NSColor(srgbRed:0.06,green:0.1,blue:0.2,alpha:1),ending:NSColor(srgbRed:0.1,green:0.25,blue:0.34,alpha:1))!.draw(in:rect,angle:75)
        let points:[CGPoint] = [CGPoint(x:208,y:485),CGPoint(x:330,y:485),CGPoint(x:421,y:718),CGPoint(x:546,y:290),CGPoint(x:653,y:565),CGPoint(x:720,y:485),CGPoint(x:816,y:485)]
        let p=NSBezierPath()
        p.move(to:points[0])
        for pt in points.dropFirst(){p.line(to:pt)}
        p.lineWidth=66;p.lineCapStyle = .round;p.lineJoinStyle = .round
        NSColor(srgbRed:0.37,green:0.94,blue:0.79,alpha:1).setStroke()
        p.stroke()
        NSGraphicsContext.restoreGraphicsState()
        let name="icon_\(size)x\(size)"+(scale==2 ? "@2x":"")+".png"
        try rep.representation(using:.png,properties:[:])!.write(to:folder.appendingPathComponent(name))
    }
}
