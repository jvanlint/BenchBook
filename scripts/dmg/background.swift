// Draws the disk image's window background at 1x and 2x:
//   swift scripts/dmg/background.swift <output folder>
// The window is 640 × 400 points; the app sits at (170, 190) and
// Applications at (470, 190), as in scripts/dmg/settings.py.
import AppKit

let size = CGSize(width: 640, height: 400)
let paper = NSColor(srgbRed: 0xfb / 255, green: 0xf7 / 255, blue: 0xf1 / 255, alpha: 1)
let line = NSColor(srgbRed: 0xe6 / 255, green: 0xdd / 255, blue: 0xcf / 255, alpha: 1)
let kraft = NSColor(srgbRed: 0xd4 / 255, green: 0x96 / 255, blue: 0x4f / 255, alpha: 1)
let inkSoft = NSColor(srgbRed: 0x5d / 255, green: 0x57 / 255, blue: 0x50 / 255, alpha: 1)

func draw(scale: CGFloat, to url: URL) throws {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: Int(size.width * scale), pixelsHigh: Int(size.height * scale),
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    rep.size = size
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

    paper.setFill()
    CGRect(origin: .zero, size: size).fill()

    // A rule along the bottom, as on the website's cards.
    line.setFill()
    CGRect(x: 40, y: 72, width: size.width - 80, height: 1).fill()

    // The arrow between the icons (y is from the bottom here; the icons'
    // centres are 190 points from the top).
    let y = size.height - 190
    let shaft = NSBezierPath()
    shaft.move(to: CGPoint(x: 262, y: y))
    shaft.line(to: CGPoint(x: 366, y: y))
    shaft.lineWidth = 6
    shaft.lineCapStyle = .round
    kraft.setStroke()
    shaft.stroke()
    let head = NSBezierPath()
    head.move(to: CGPoint(x: 384, y: y))
    head.line(to: CGPoint(x: 360, y: y + 16))
    head.line(to: CGPoint(x: 360, y: y - 16))
    head.close()
    kraft.setFill()
    head.fill()

    let paragraph = NSMutableParagraphStyle()
    paragraph.alignment = .center
    let text = NSAttributedString(string: "Drag BenchBook to Applications to install it", attributes: [
        .font: NSFont.systemFont(ofSize: 14, weight: .medium),
        .foregroundColor: inkSoft,
        .paragraphStyle: paragraph,
    ])
    text.draw(in: CGRect(x: 0, y: 34, width: size.width, height: 22))

    NSGraphicsContext.restoreGraphicsState()
    try rep.representation(using: .png, properties: [:])!.write(to: url)
}

let folder = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try draw(scale: 1, to: folder.appendingPathComponent("background.png"))
try draw(scale: 2, to: folder.appendingPathComponent("background@2x.png"))
