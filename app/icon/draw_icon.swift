// 畫計時小工具的 App 圖示：swift draw_icon.swift <A|B|C> <輸出.png>
import AppKit

let S: CGFloat = 1024
func rgb(_ h: UInt32, _ a: CGFloat = 1) -> CGColor {
    CGColor(red: CGFloat((h >> 16) & 255) / 255, green: CGFloat((h >> 8) & 255) / 255, blue: CGFloat(h & 255) / 255, alpha: a)
}
// 角度：0 = 12 點鐘方向，順時針為正
func pt(_ c: CGPoint, _ r: CGFloat, _ deg: CGFloat) -> CGPoint {
    let t = deg * .pi / 180
    return CGPoint(x: c.x + r * sin(t), y: c.y + r * cos(t))
}
func cgAngle(_ deg: CGFloat) -> CGFloat { (90 - deg) * .pi / 180 }

func drawStopwatch(_ ctx: CGContext, center c: CGPoint, r: CGFloat, ring: CGFloat,
                   track: CGColor, progress: CGColor, body: CGColor, hand: CGColor, crown: CGColor,
                   progressTo: CGFloat, handDeg: CGFloat, fill: CGColor? = nil) {
    // 上方按鈕
    ctx.setFillColor(crown)
    let stemW = r * 0.16, stemH = r * 0.22
    ctx.fill(CGRect(x: c.x - stemW / 2, y: c.y + r - ring * 0.2, width: stemW, height: stemH))
    let capW = r * 0.40, capH = r * 0.15
    ctx.addPath(CGPath(roundedRect: CGRect(x: c.x - capW / 2, y: c.y + r + stemH - ring * 0.25, width: capW, height: capH),
                       cornerWidth: capH / 2, cornerHeight: capH / 2, transform: nil))
    ctx.fillPath()
    // 右上小按鈕
    ctx.saveGState()
    ctx.translateBy(x: c.x, y: c.y); ctx.rotate(by: -45 * .pi / 180)
    ctx.addPath(CGPath(roundedRect: CGRect(x: -r * 0.07, y: r - ring * 0.2, width: r * 0.14, height: r * 0.17),
                       cornerWidth: r * 0.04, cornerHeight: r * 0.04, transform: nil))
    ctx.fillPath()
    ctx.restoreGState()
    // 錶面
    if let fill { ctx.setFillColor(fill); ctx.fillEllipse(in: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r)) }
    // 軌道
    ctx.setLineWidth(ring); ctx.setLineCap(.round)
    ctx.setStrokeColor(track)
    ctx.addArc(center: c, radius: r - ring / 2, startAngle: 0, endAngle: 2 * .pi, clockwise: false); ctx.strokePath()
    // 進度
    ctx.setStrokeColor(progress)
    ctx.addArc(center: c, radius: r - ring / 2, startAngle: cgAngle(0), endAngle: cgAngle(progressTo), clockwise: true)
    ctx.strokePath()
    // 刻度
    ctx.setStrokeColor(body); ctx.setLineWidth(ring * 0.32)
    for d in stride(from: 0, to: 360, by: 90) {
        ctx.move(to: pt(c, r - ring * 1.55, CGFloat(d))); ctx.addLine(to: pt(c, r - ring * 2.1, CGFloat(d))); ctx.strokePath()
    }
    // 指針
    ctx.setStrokeColor(hand); ctx.setLineWidth(ring * 0.42)
    ctx.move(to: c); ctx.addLine(to: pt(c, r * 0.62, handDeg)); ctx.strokePath()
    ctx.setFillColor(hand)
    let d = ring * 0.95
    ctx.fillEllipse(in: CGRect(x: c.x - d / 2, y: c.y - d / 2, width: d, height: d))
}

let variant = CommandLine.arguments[1]
let out = CommandLine.arguments[2]
let cs = CGColorSpace(name: CGColorSpace.sRGB)!
let ctx = CGContext(data: nil, width: Int(S), height: Int(S), bitsPerComponent: 8, bytesPerRow: 0,
                    space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!

// macOS 圖示外框：1024 畫布裡 824 的圓角方形，加一點陰影
let box = CGRect(x: 100, y: 100, width: 824, height: 824)
let shape = CGPath(roundedRect: box, cornerWidth: 185, cornerHeight: 185, transform: nil)
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -10), blur: 24, color: rgb(0x000000, 0.28))
ctx.addPath(shape); ctx.setFillColor(rgb(0xFFFFFF)); ctx.fillPath()
ctx.restoreGState()
ctx.addPath(shape); ctx.clip()

func gradient(_ top: UInt32, _ bottom: UInt32) {
    let g = CGGradient(colorsSpace: cs, colors: [rgb(top), rgb(bottom)] as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(g, start: CGPoint(x: 0, y: box.maxY), end: CGPoint(x: 0, y: box.minY), options: [])
}

switch variant {
case "A":   // 藍色漸層＋白色碼錶＋橘色進度
    gradient(0x5AB8FF, 0x1E5BD8)
    drawStopwatch(ctx, center: CGPoint(x: 512, y: 470), r: 255, ring: 46,
                  track: rgb(0xFFFFFF, 0.30), progress: rgb(0xFF9F0A), body: rgb(0xFFFFFF, 0.9),
                  hand: rgb(0xFFFFFF), crown: rgb(0xFFFFFF), progressTo: 250, handDeg: 250,
                  fill: rgb(0xFFFFFF, 0.10))
case "B":   // 行事曆紙張＋碼錶
    gradient(0xFFFFFF, 0xE9E9EE)
    ctx.setFillColor(rgb(0xFF3B30)); ctx.fill(CGRect(x: box.minX, y: box.maxY - 190, width: box.width, height: 190))
    ctx.setFillColor(rgb(0xFFFFFF, 0.9))
    for x in [CGFloat(330), 694] {
        ctx.addPath(CGPath(roundedRect: CGRect(x: x - 18, y: box.maxY - 120, width: 36, height: 80), cornerWidth: 18, cornerHeight: 18, transform: nil))
        ctx.fillPath()
    }
    drawStopwatch(ctx, center: CGPoint(x: 512, y: 395), r: 205, ring: 40,
                  track: rgb(0xD1D1D6), progress: rgb(0xFF9F0A), body: rgb(0x3A3A3C),
                  hand: rgb(0x1C1C1E), crown: rgb(0x3A3A3C), progressTo: 240, handDeg: 240,
                  fill: rgb(0xFFFFFF))
default:    // C：深色底＋大橘色進度環
    gradient(0x3A3A3C, 0x0B0B0C)
    drawStopwatch(ctx, center: CGPoint(x: 512, y: 470), r: 270, ring: 70,
                  track: rgb(0xFFFFFF, 0.12), progress: rgb(0xFF9F0A), body: rgb(0xFFFFFF, 0.55),
                  hand: rgb(0xFFFFFF), crown: rgb(0xFF9F0A), progressTo: 270, handDeg: 270)
}

let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
