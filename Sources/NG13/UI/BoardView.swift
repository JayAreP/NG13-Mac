import SwiftUI

// old hand laid board, before the picture stage (Stage.swift)
/*
// one key on the board picture. name in the corner, what its bound to in the middle,
// accent filled while its held down on the real G13
struct KeyCap: View {
    let caption: String
    let w: CGFloat
    let h: CGFloat
    var round = false
    var summary = ""
    var mode = ""
    var lit = false
    var selected = false
    var muted = false
    var action: () -> Void

    @State private var hover = false

    var body: some View {
        let filled = lit || selected
        let bound = !summary.isEmpty
        let shape = RoundedRectangle(cornerRadius: round ? min(w, h) / 2 : 6, style: .continuous)

        let fill: Color = filled ? .accentColor : bound ? Color(nsColor: .controlBackgroundColor) : Color.primary.opacity(0.05)
        let border: Color = filled || hover ? .accentColor : bound && !muted ? Color.primary.opacity(0.28) : Color.primary.opacity(0.12)
        let name: Color = filled ? .white : bound && !muted ? .accentColor : .secondary
        let ink: Color = filled ? .white : .primary

        Button(action: action) {
            ZStack {
                shape.fill(fill)
                shape.strokeBorder(border, lineWidth: 1)
                content(bound, name, ink)
            }
            .frame(width: w, height: h)
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .opacity(muted ? 0.45 : 1)
        .help(summary)
    }

    @ViewBuilder
    private func content(_ bound: Bool, _ name: Color, _ ink: Color) -> some View {
        if round {
            Text(bound ? summary : caption)
                .font(.system(size: 10, weight: .semibold))
                .foregroundColor(bound ? ink : name)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(3)
        } else if h < 40 {
            // short caps: name left, binding right, one line
            if bound {
                HStack(spacing: 4) {
                    Text(caption).font(.system(size: 9, weight: .semibold)).foregroundColor(name)
                    Spacer(minLength: 0)
                    Text(summary).font(.system(size: 11)).foregroundColor(ink).lineLimit(1).truncationMode(.tail)
                }
                .padding(.horizontal, 6)
            } else {
                Text(caption).font(.system(size: 10, weight: .semibold)).foregroundColor(name)
            }
        } else {
            VStack(spacing: 0) {
                HStack {
                    Text(caption).font(.system(size: 9, weight: .semibold)).foregroundColor(name)
                    Spacer(minLength: 0)
                    Text(mode).font(.system(size: 8)).foregroundColor(filled ? .white : .secondary)
                }
                Spacer(minLength: 0)
                Text(summary)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(ink)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.75)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 4)
        }
    }

    private var filled: Bool { lit || selected }
}

// the lcd as it would look on the G13, tinted with the bank colour. ticks so the
// clock moves
struct LcdPreview: View {
    let profile: String
    let bank: Int
    let color: String
    let clock: Bool

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            let px = Lcd.render(profile: profile, bank: bank, big: Lcd.big(clock))
            if let img = Lcd.image(px, tint: Colours.rgb(color)) {
                Image(decorative: img, scale: 1)
                    .resizable()
                    .interpolation(.none)
                    .frame(width: 240, height: 65)
                    .clipShape(RoundedRectangle(cornerRadius: 3))
                    .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(Color.primary.opacity(0.2)))
            }
        }
    }
}

// the board, laid out like the real thing. lcd, its buttons, the m row, then the
// G keys 7 / 7 / 5 / 3 and the stick off to the right. same numbers as windows
struct BoardView: View {
    @ObservedObject var model: SettingsModel
    @ObservedObject var live = Live.shared

    @State private var editing: G13Keys.KeyInfo?

    private let keyW: CGFloat = 70, keyH: CGFloat = 54, pitch: CGFloat = 78, rowPitch: CGFloat = 62
    private let cellW: CGFloat = 62, cellH: CGFloat = 44
    private let gx: CGFloat = 24, sx: CGFloat = 606, gy: CGFloat = 222
    private let blockW: CGFloat = 538

    var body: some View {
        let p = model.profile
        let bank = p.banks[model.bank]

        ZStack(alignment: .topLeading) {
            PageTitle(title: "Keys", right: "profile: \(p.name)")

            LcdPreview(profile: p.name, bank: model.bank, color: bank.color, clock: model.file.lcdClock)
                .offset(x: gx + (blockW - 240) / 2, y: 56)

            ColorPicker("Backlight", selection: backlight, supportsOpacity: false)
                .fixedSize()
                .frame(width: 190, alignment: .trailing)
                .offset(x: 810 - 190, y: 60)

            // round button and L1-L4 under the screen
            let lx = gx + (blockW - (40 + 8 + 66 * 4 + 8 * 3)) / 2
            cap("BD", lx, 132, 40, 34, round: true)
            ForEach(0..<4, id: \.self) { i in cap("L\(i + 1)", lx + 48 + CGFloat(i) * 74, 132, 66, 34) }

            // M1-M3 pick the bank youre editing, MR is a normal key
            let mx = gx + (blockW - (66 * 4 + 8 * 3)) / 2
            ForEach(0..<3, id: \.self) { i in
                KeyCap(caption: "M\(i + 1)", w: 66, h: 34, lit: lit(G13Keys.m1 + i), selected: model.bank == i) {
                    model.bank = i
                }
                .offset(x: mx + CGFloat(i) * 74, y: 174)
            }
            cap("MR", mx + 3 * 74, 174, 66, 34)

            // G keys. rows of 7, 7, 5, 3, each one centred under the last
            ForEach(Array(gRows.enumerated()), id: \.offset) { row, ids in
                let n = CGFloat(ids.count)
                let rx0 = gx + (blockW - (keyW * n + 8 * (n - 1))) / 2
                ForEach(Array(ids.enumerated()), id: \.offset) { i, id in
                    cap(id, rx0 + CGFloat(i) * pitch, gy + CGFloat(row) * rowPitch, keyW, keyH)
                }
            }

            // the stick well, a faint ring behind the cross
            Circle()
                .strokeBorder(Color.primary.opacity(0.12), lineWidth: 2)
                .frame(width: 172, height: 172)
                .offset(x: cx(1) + cellW / 2 - 86, y: cy(1) + cellH / 2 - 86)

            // four directions round the press, thumb buttons where they sit on the board
            cap("STICK_UP", cx(1), cy(0), cellW, cellH)
            cap("STICK_LEFT", cx(0), cy(1), cellW, cellH)
            cap("STICK", cx(1) + (cellW - cellH) / 2, cy(1), cellH, cellH, round: true)
            cap("STICK_RIGHT", cx(2), cy(1), cellW, cellH)
            cap("STICK_DOWN", cx(1), cy(2), cellW, cellH)
            cap("LEFT", cx(0), cy(2) + 30, cellW, cellH)
            cap("DOWN", cx(1), cy(3) + 10, cellW, cellH)

            Text(stickNote)
                .font(.callout).italic()
                .foregroundStyle(.secondary)
                .offset(x: sx, y: cy(4) + 14)

            Text("click a key to set it.  M1 M2 M3 switch banks here and on the G13, each bank has its own keys and backlight.")
                .font(.callout).italic()
                .foregroundStyle(.secondary)
                .offset(x: 18, y: 586 - 34)
        }
        .frame(width: 828, height: 586, alignment: .topLeading)
        .sheet(item: $editing) { k in
            BindingSheet(key: k, start: model.profile.banks[model.bank].keys[k.id], place: "M\(model.bank + 1) · \(model.profile.name)") { r in
                editing = nil
                guard let r else { return }
                if r.isEmpty {
                    model.profile.banks[model.bank].keys.removeValue(forKey: k.id)
                } else {
                    model.profile.banks[model.bank].keys[k.id] = r
                }
            }
        }
    }

    private var gRows: [[String]] {
        var g = 1
        return [7, 7, 5, 3].map { n in
            defer { g += n }
            return (g..<(g + n)).map { "G\($0)" }
        }
    }

    private func cx(_ c: Int) -> CGFloat { sx + CGFloat(c) * (cellW + 6) }
    private func cy(_ r: Int) -> CGFloat { gy + CGFloat(r) * (cellH + 6) }

    private func lit(_ bit: Int) -> Bool { live.connected && live.held & (1 << UInt64(bit)) != 0 }

    private var stickNote: String {
        switch model.profile.stick.mode {
        case .keys: return "stick sends the four keys above"
        case .mouse: return "stick is the mouse, directions unused"
        default: return "stick is off"
        }
    }

    private func cap(_ id: String, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, round: Bool = false) -> some View {
        let info = G13Keys.bindable.first { $0.id == id }!
        let b = model.profile.banks[model.bank].keys[id]
        let muted = info.bit >= G13Keys.stickUp && model.profile.stick.mode != .keys

        return KeyCap(caption: info.cap, w: w, h: h, round: round,
                      summary: b?.summary ?? "", mode: b?.modeText ?? "",
                      lit: lit(info.bit), muted: muted) {
            editing = info
        }
        .offset(x: x, y: y)
    }

    private var backlight: Binding<Color> {
        Binding(
            get: { Color(nsColor: Colours.ns(model.profile.banks[model.bank].color)) },
            set: { c in
                guard let rgb = NSColor(c).usingColorSpace(.sRGB) else { return }
                let r = Int((rgb.redComponent * 255).rounded()), g = Int((rgb.greenComponent * 255).rounded()), bl = Int((rgb.blueComponent * 255).rounded())
                model.profile.banks[model.bank].color = String(format: "#%02X%02X%02X", r, g, bl)
            }
        )
    }
}

*/

extension G13Keys.KeyInfo: Identifiable {}

extension Colours {
    static func ns(_ hex: String) -> NSColor {
        let (r, g, b) = rgb(hex)
        return NSColor(srgbRed: CGFloat(r) / 255, green: CGFloat(g) / 255, blue: CGFloat(b) / 255, alpha: 1)
    }
}
