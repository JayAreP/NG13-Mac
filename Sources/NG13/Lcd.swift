import AppKit

// 160x43 mono. the frame is 32 bytes of header (byte 0 = report id 3) then 960 bytes of
// pixels: one byte per column per 8-row strip, low bit on top. bit set = dark pixel
enum Lcd {
    static let w = 160
    static let h = 43
    private static let header = 32

    private static let clock: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "h:mm"
        return f
    }()

    static func big(_ showClock: Bool) -> String { showClock ? clock.string(from: Date()) : "NG13" }

    // the part under the line: one big line of text, or one or two meters
    enum Body: Equatable {
        case text(String)
        case meters([Meter])
    }

    struct Meter: Equatable {
        let name: String
        let pct: Int
    }

    static func body(_ mode: LcdMode) -> Body {
        let st = SysStats.shared
        switch mode {
        case .clock: return .text(clock.string(from: Date()))
        case .logo: return .text("NG13")
        case .cpu: return .meters([Meter(name: "CPU", pct: st.cpu)])
        case .memory: return .meters([Meter(name: "MEM", pct: st.mem)])
        case .system: return .meters([Meter(name: "CPU", pct: st.cpu), Meter(name: "MEM", pct: st.mem)])
        case .fps: return .text("no FPS")
        }
    }

    // what changed, so the device only gets a frame when something did
    static func key(_ b: Body) -> String {
        switch b {
        case .text(let t): return t
        case .meters(let m): return m.map { "\($0.name)\($0.pct)" }.joined(separator: ",")
        }
    }

    static func blank() -> [UInt8] {
        var f = [UInt8](repeating: 0, count: header + w * 6)
        f[0] = 0x03
        return f
    }

    // profile up top, bank tag top right, the big line underneath. true = dark pixel,
    // pack and the settings preview both read it off this
    static func render(profile: String, bank: Int, big: String) -> [Bool] {
        render(profile: profile, bank: bank, body: .text(big))
    }

    static func render(profile: String, bank: Int, mode: LcdMode) -> [Bool] {
        render(profile: profile, bank: bank, body: body(mode))
    }

    static func render(profile: String, bank: Int, body: Body) -> [Bool] {
        let cs = CGColorSpaceCreateDeviceGray()
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w, space: cs, bitmapInfo: CGImageAlphaInfo.none.rawValue) else {
            return [Bool](repeating: false, count: w * h)
        }

        // no antialias, theres no grey on this screen and fringes threshold badly
        ctx.setShouldAntialias(false)
        ctx.setAllowsAntialiasing(false)
        ctx.setShouldSmoothFonts(false)
        ctx.interpolationQuality = .none
        ctx.translateBy(x: 0, y: CGFloat(h))
        ctx.scaleBy(x: 1, y: -1)

        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: true)

        NSColor.white.setFill()
        NSRect(x: 0, y: 0, width: w, height: h).fill()

        let small = NSFont.boldSystemFont(ofSize: 11)
        let large = NSFont.boldSystemFont(ofSize: 24)

        NSColor.black.setFill()
        NSRect(x: w - 24, y: 0, width: 24, height: 13).fill()
        text("M\(bank + 1)", small, .white, NSRect(x: w - 24, y: 0, width: 24, height: 13), .center)

        text(profile, small, .black, NSRect(x: 1, y: 0, width: w - 28, height: 13), .left)
        NSRect(x: 0, y: 14, width: w, height: 1).fill()

        // text(big, large, .black, NSRect(x: 0, y: 15, width: w, height: h - 15), .center)
        switch body {
        case .text(let big):
            text(big, large, .black, NSRect(x: 0, y: 15, width: w, height: h - 15), .center)
        case .meters(let ms) where ms.count == 1:
            // one meter gets the whole area, big number on the right
            let m = ms[0]
            text(m.name, small, .black, NSRect(x: 1, y: 15, width: 28, height: CGFloat(h - 15)), .left)
            bar(NSRect(x: 30, y: 24, width: 76, height: 11), m.pct)
            text("\(m.pct)%", NSFont.boldSystemFont(ofSize: 18), .black, NSRect(x: 106, y: 15, width: CGFloat(w - 107), height: CGFloat(h - 15)), .right)
        case .meters(let ms):
            for (i, m) in ms.prefix(2).enumerated() {
                let y = CGFloat(16 + i * 14)
                text(m.name, small, .black, NSRect(x: 1, y: y, width: 28, height: 13), .left)
                bar(NSRect(x: 30, y: y + 3, width: 92, height: 8), m.pct)
                text("\(m.pct)%", small, .black, NSRect(x: 122, y: y, width: CGFloat(w - 123), height: 13), .right)
            }
        }

        NSGraphicsContext.restoreGraphicsState()

        guard let data = ctx.data else { return [Bool](repeating: false, count: w * h) }
        let px = data.bindMemory(to: UInt8.self, capacity: w * h)
        return (0..<(w * h)).map { px[$0] < 128 }
    }

    // framed bar, filled left to right. plain rect fills, no stroke antialias to fight
    private static func bar(_ r: NSRect, _ pct: Int) {
        NSColor.black.setFill()
        r.fill()
        NSColor.white.setFill()
        r.insetBy(dx: 1, dy: 1).fill()
        NSColor.black.setFill()
        let inner = r.insetBy(dx: 2, dy: 2)
        NSRect(x: inner.minX, y: inner.minY, width: (inner.width * CGFloat(min(max(pct, 0), 100)) / 100).rounded(), height: inner.height).fill()
    }

    // vertically centred in the box, cut off with … when it doesnt fit
    private static func text(_ s: String, _ font: NSFont, _ ink: NSColor, _ box: NSRect, _ align: NSTextAlignment) {
        let para = NSMutableParagraphStyle()
        para.alignment = align
        para.lineBreakMode = .byTruncatingTail
        let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: ink, .paragraphStyle: para]

        // let lineH = ceil(font.ascender - font.descender)
        // let r = NSRect(x: box.minX, y: box.minY + (box.height - lineH) / 2, width: box.width, height: lineH)
        // ^ centred on the line box, caps got shaved off the top of the small text
        // centre the cap height instead, thats what you actually see
        let lineH = ceil(font.ascender - font.descender)
        let top = box.minY + (box.height - font.capHeight) / 2 - (font.ascender - font.capHeight)
        let r = NSRect(x: box.minX, y: top.rounded(), width: box.width, height: lineH)
        (s as NSString).draw(with: r, options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine], attributes: attrs)
    }

    static func pack(_ px: [Bool]) -> [UInt8] {
        var f = blank()
        for y in 0..<h {
            for x in 0..<w where px[y * w + x] {
                f[header + x + (y / 8) * w] |= UInt8(1 << (y % 8))
            }
        }
        return f
    }

    // for the settings preview. dark pixels on the backlight colour
    static func image(_ px: [Bool], tint: (UInt8, UInt8, UInt8)) -> CGImage? {
        var rgba = [UInt8](repeating: 255, count: w * h * 4)
        for i in 0..<(w * h) {
            let dark = px[i]
            rgba[i * 4] = dark ? 0x14 : tint.0
            rgba[i * 4 + 1] = dark ? 0x14 : tint.1
            rgba[i * 4 + 2] = dark ? 0x14 : tint.2
        }

        guard let provider = CGDataProvider(data: Data(rgba) as CFData) else { return nil }
        return CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4,
                       space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    }
}
