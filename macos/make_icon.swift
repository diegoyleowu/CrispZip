import Cocoa

let sizes: [(String, CGFloat)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024),
]

let outDir = CommandLine.arguments[1]
try FileManager.default.createDirectory(atPath: outDir, withIntermediateDirectories: true)

func renderIcon(size: CGFloat) -> Data? {
    let img = NSImage(size: NSSize(width: size, height: size))
    img.lockFocus()
    guard let ctx = NSGraphicsContext.current?.cgContext else { return nil }

    let inset = size * 0.08
    let rect = CGRect(x: inset, y: inset, width: size - inset * 2, height: size - inset * 2)
    let radius = rect.width * 0.225
    let path = NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)

    // Deep blue-indigo modern gradient
    let grad = NSGradient(colors: [
        NSColor(calibratedRed: 0.16, green: 0.56, blue: 0.98, alpha: 1.0),
        NSColor(calibratedRed: 0.26, green: 0.28, blue: 0.88, alpha: 1.0)
    ])
    grad?.draw(in: path, angle: -65)

    // Subtle inner border
    NSColor.white.withAlphaComponent(0.22).setStroke()
    path.lineWidth = max(1, size * 0.012)
    path.stroke()

    // White zipper strip in center
    let stripW = rect.width * 0.14
    let stripRect = CGRect(x: rect.midX - stripW / 2, y: rect.minY + rect.height * 0.16, width: stripW, height: rect.height * 0.68)
    let teethCount = 7
    let toothH = stripRect.height / CGFloat(teethCount * 2)
    NSColor.white.withAlphaComponent(0.92).setFill()
    for i in 0..<teethCount {
        let y = stripRect.minY + CGFloat(i * 2) * toothH
        let isLeft = (i % 2 == 0)
        let x = isLeft ? stripRect.minX : stripRect.midX
        let tRect = CGRect(x: x, y: y, width: stripW * 0.54, height: toothH * 1.15)
        NSBezierPath(roundedRect: tRect, xRadius: toothH * 0.35, yRadius: toothH * 0.35).fill()
    }

    // Zipper puller handle
    let pullW = rect.width * 0.24
    let pullH = rect.height * 0.22
    let pullRect = CGRect(x: rect.midX - pullW / 2, y: rect.midY - pullH * 0.25, width: pullW, height: pullH)
    let pullPath = NSBezierPath(roundedRect: pullRect, xRadius: pullW * 0.28, yRadius: pullW * 0.28)
    NSColor.white.setFill()
    ctx.setShadow(offset: CGSize(width: 0, height: -size * 0.015), blur: size * 0.03, color: NSColor.black.withAlphaComponent(0.25).cgColor)
    pullPath.fill()

    // Hole in puller
    ctx.setShadow(offset: .zero, blur: 0, color: nil)
    let holeW = pullW * 0.36
    let holeH = pullH * 0.32
    let holeRect = CGRect(x: pullRect.midX - holeW / 2, y: pullRect.minY + pullH * 0.2, width: holeW, height: holeH)
    NSColor(calibratedRed: 0.22, green: 0.38, blue: 0.92, alpha: 1.0).setFill()
    NSBezierPath(roundedRect: holeRect, xRadius: holeH * 0.4, yRadius: holeH * 0.4).fill()

    img.unlockFocus()
    guard let tiff = img.tiffRepresentation,
          let rep = NSBitmapImageRep(data: tiff) else { return nil }
    return rep.representation(using: .png, properties: [:])
}

for (name, sz) in sizes {
    if let data = renderIcon(size: sz) {
        try data.write(to: URL(fileURLWithPath: outDir).appendingPathComponent(name))
    }
}
print("ICONSET_OK")
