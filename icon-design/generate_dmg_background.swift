// Draws dmg_background.png, the picture behind the icons in the installer window.
//
//   swift icon-design/generate_dmg_background.swift        (run from the repository root)
//
// The window `create_dmg.sh` lays out is 660 x 400 points, with the app icon centred at (170, 210)
// and the Applications alias at (490, 210), both 96 points. Everything here is placed around those
// two positions: the title and the install hint sit above the icons, and the only thing drawn below
// them is a light plate behind each icon's name. Lower still is left empty: on some Macs a path bar
// covers it.
//
// Rendered at 2x (1320 x 800 pixels) and tagged 144 dpi, so Finder shows it at 660 x 400 points
// and it is sharp on a Retina display.
import AppKit

let size = NSSize(width: 660, height: 400)
let scale: CGFloat = 2
let appX: CGFloat = 170, dropX: CGFloat = 490, iconY: CGFloat = 210   // from the top-left, as Finder counts

guard let rep = NSBitmapImageRep(
    bitmapDataPlanes: nil, pixelsWide: Int(size.width * scale), pixelsHigh: Int(size.height * scale),
    bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
    colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { fatalError("no bitmap") }
rep.size = size   // points; with the pixel size above this is what tags the file 144 dpi

NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
let ctx = NSGraphicsContext.current!.cgContext
// Work in top-left coordinates, like the Finder positions above.
ctx.translateBy(x: 0, y: size.height)
ctx.scaleBy(x: 1, y: -1)

func rgb(_ hex: UInt32, _ a: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat((hex >> 16) & 0xff) / 255, green: CGFloat((hex >> 8) & 0xff) / 255,
            blue: CGFloat(hex & 0xff) / 255, alpha: a)
}

// Background: the dark navy of the earlier image, top to bottom.
let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                          colors: [rgb(0x1f2440).cgColor, rgb(0x171a30).cgColor] as CFArray, locations: [0, 1])!
ctx.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 0, y: size.height), options: [])

// A faint grid.
ctx.setStrokeColor(rgb(0xffffff, 0.035).cgColor)
ctx.setLineWidth(0.5)
stride(from: CGFloat(0), through: size.width, by: 22).forEach { x in
    ctx.move(to: CGPoint(x: x, y: 0)); ctx.addLine(to: CGPoint(x: x, y: size.height))
}
stride(from: CGFloat(0), through: size.height, by: 22).forEach { y in
    ctx.move(to: CGPoint(x: 0, y: y)); ctx.addLine(to: CGPoint(x: size.width, y: y))
}
ctx.strokePath()

// A soft glow behind each icon, so they sit on something.
for x in [appX, dropX] {
    let glow = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                          colors: [rgb(0x6f7cff, 0.16).cgColor, rgb(0x6f7cff, 0).cgColor] as CFArray, locations: [0, 1])!
    ctx.drawRadialGradient(glow, startCenter: CGPoint(x: x, y: iconY), startRadius: 0,
                           endCenter: CGPoint(x: x, y: iconY), endRadius: 120, options: [])
}

// A light plate where Finder writes each icon's name. Finder draws those names in black whenever a
// window has a background picture, whatever the picture's colour, and black on this navy is
// unreadable. Measured from a screenshot: the 13-point name is centred 65 points below the icon's
// centre.
for x in [appX, dropX] {
    let plate = CGRect(x: x - 82, y: iconY + 53, width: 164, height: 24)
    ctx.addPath(CGPath(roundedRect: plate, cornerWidth: 12, cornerHeight: 12, transform: nil))
    ctx.setFillColor(rgb(0xe9ebf7, 0.86).cgColor)
    ctx.fillPath()
}

// Text is drawn through AppKit, which wants a flipped context declared as such.
NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: true)
func draw(_ text: String, y: CGFloat, font: NSFont, color: NSColor) {
    let style = NSMutableParagraphStyle(); style.alignment = .center
    let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color, .paragraphStyle: style]
    let h = (text as NSString).size(withAttributes: attrs).height
    (text as NSString).draw(in: NSRect(x: 0, y: y, width: size.width, height: h), withAttributes: attrs)
}
func rounded(_ pt: CGFloat, _ weight: NSFont.Weight) -> NSFont {
    let base = NSFont.systemFont(ofSize: pt, weight: weight)
    return base.fontDescriptor.withDesign(.rounded).flatMap { NSFont(descriptor: $0, size: pt) } ?? base
}
draw("Switcher3way", y: 34, font: rounded(34, .bold), color: rgb(0xf2f3fa))
draw("Drag the app onto Applications to install", y: 84, font: .systemFont(ofSize: 14), color: rgb(0xa9aecb))
draw("Перетягніть застосунок у «Програми», щоб встановити", y: 106, font: .systemFont(ofSize: 13), color: rgb(0x8389a8))

// The arrow between the two icons, clear of both.
let from = appX + 78, to = dropX - 78
ctx.setStrokeColor(rgb(0x7f8cff, 0.9).cgColor)
ctx.setLineWidth(3)
ctx.setLineCap(.round)
ctx.setLineDash(phase: 0, lengths: [9, 9])
ctx.move(to: CGPoint(x: from, y: iconY)); ctx.addLine(to: CGPoint(x: to - 14, y: iconY))
ctx.strokePath()
ctx.setLineDash(phase: 0, lengths: [])
ctx.setFillColor(rgb(0x7f8cff, 0.9).cgColor)
ctx.move(to: CGPoint(x: to, y: iconY))
ctx.addLine(to: CGPoint(x: to - 16, y: iconY - 9))
ctx.addLine(to: CGPoint(x: to - 16, y: iconY + 9))
ctx.closePath()
ctx.fillPath()

NSGraphicsContext.restoreGraphicsState()

guard let png = rep.representation(using: .png, properties: [:]) else { fatalError("no png") }
let out = URL(fileURLWithPath: "dmg_background.png")
try png.write(to: out)
print("wrote \(out.path): \(rep.pixelsWide) x \(rep.pixelsHigh) px at \(Int(72 * scale)) dpi")
