import AppKit
import SwiftUI

// the G13 picture with a clickable box over every key. boxes are in picture pixels,
// measured off g13-board.png (1007x1562), so they scale with it
struct StageView: View {
    @ObservedObject var model: SettingsModel
    @ObservedObject var live = Live.shared
    let selected: String
    var onPick: (String) -> Void

    static let board: NSImage? = Bundle.main.url(forResource: "g13-board", withExtension: "png").flatMap { NSImage(contentsOf: $0) }
    static let size = CGSize(width: 1007, height: 1562)
    static let screen = CGRect(x: 330, y: 168, width: 360, height: 112)

    enum Kind { case cap, round, zone, m }

    struct Spot {
        let id: String
        let rect: CGRect
        let kind: Kind
    }

    static let spots: [Spot] = {
        func s(_ id: String, _ x0: CGFloat, _ y0: CGFloat, _ x1: CGFloat, _ y1: CGFloat, _ k: Kind = .cap) -> Spot {
            Spot(id: id, rect: CGRect(x: x0, y: y0, width: x1 - x0, height: y1 - y0), kind: k)
        }
        return [
            s("G1", 117, 468, 231, 538), s("G2", 243, 470, 340, 545), s("G3", 353, 471, 447, 550), s("G4", 462, 472, 555, 550),
            s("G5", 571, 471, 664, 548), s("G6", 677, 470, 772, 545), s("G7", 784, 469, 900, 539),
            s("G8", 112, 557, 228, 637), s("G9", 237, 568, 336, 642), s("G10", 348, 573, 445, 647), s("G11", 460, 576, 556, 647),
            s("G12", 572, 574, 669, 647), s("G13", 682, 569, 778, 643), s("G14", 791, 559, 898, 637),
            s("G15", 179, 660, 331, 739), s("G16", 343, 669, 443, 744), s("G17", 459, 673, 558, 745), s("G18", 574, 671, 674, 745),
            s("G19", 687, 662, 829, 742),
            s("G20", 254, 764, 441, 846), s("G21", 457, 772, 560, 849), s("G22", 576, 766, 754, 848),
            s("BD", 230, 323, 271, 362, .round),
            s("L1", 333, 335, 409, 352), s("L2", 424, 335, 497, 352), s("L3", 513, 335, 584, 352), s("L4", 603, 335, 679, 352),
            s("M1", 221, 392, 349, 414, .m), s("M2", 361, 394, 499, 418, .m), s("M3", 510, 394, 649, 420, .m),
            s("MR", 661, 392, 789, 414),
            s("LEFT", 742, 893, 787, 1030), s("DOWN", 800, 1040, 950, 1112),
            s("STICK", 845, 915, 905, 975, .zone),
            s("STICK_UP", 851, 862, 899, 898, .zone), s("STICK_DOWN", 851, 992, 899, 1028, .zone),
            s("STICK_LEFT", 796, 925, 832, 965, .zone), s("STICK_RIGHT", 918, 925, 954, 965, .zone),
        ]
    }()

    var body: some View {
        GeometryReader { geo in
            let k = min(geo.size.width / StageView.size.width, geo.size.height / StageView.size.height)
            let w = StageView.size.width * k, h = StageView.size.height * k
            let ox = (geo.size.width - w) / 2, oy = (geo.size.height - h) / 2

            ZStack(alignment: .topLeading) {
                if let img = StageView.board {
                    Image(nsImage: img)
                        .resizable()
                        .interpolation(.high)
                        .frame(width: w, height: h)
                } else {
                    // swift run without the bundle, no picture to draw on
                    RoundedRectangle(cornerRadius: 40).strokeBorder(Theme.edge, lineWidth: 2).frame(width: w, height: h)
                }

                lcd(k)

                ForEach(StageView.spots, id: \.id) { s in
                    hotspot(s, k)
                }
            }
            .frame(width: w, height: h)
            .offset(x: ox, y: oy)
        }
    }

    // the real lcd render over the screen in the picture, tinted like the backlight
    private func lcd(_ k: CGFloat) -> some View {
        let r = StageView.screen
        let p = model.profile
        return TimelineView(.periodic(from: .now, by: 1)) { _ in
            let px = Lcd.render(profile: p.name, bank: model.bank, mode: model.file.lcdMode)
            if let img = Lcd.image(px, tint: Colours.rgb(p.banks[model.bank].color)) {
                Image(decorative: img, scale: 1)
                    .resizable()
                    .interpolation(.none)
                    .frame(width: r.width * k, height: r.height * k)
                    .clipShape(RoundedRectangle(cornerRadius: 2))
            }
        }
        .offset(x: r.minX * k, y: r.minY * k)
    }

    private func held(_ id: String) -> Bool {
        guard live.connected else { return false }
        let bit: Int
        switch id {
        case "M1": bit = G13Keys.m1
        case "M2": bit = G13Keys.m2
        case "M3": bit = G13Keys.m3
        default:
            guard let info = G13Keys.bindable.first(where: { $0.id == id }) else { return false }
            bit = info.bit
        }
        return live.held & (UInt64(1) << UInt64(bit)) != 0
    }

    private func hotspot(_ s: Spot, _ k: CGFloat) -> some View {
        let p = model.profile
        let bank = p.banks[model.bank]
        let bankCol = Color(nsColor: Colours.ns(bank.color))
        let isStickDir = s.id.hasPrefix("STICK_")
        let muted = isStickDir && p.stick.mode != .keys
        let summary = s.kind == .m ? "" : (bank.keys[s.id]?.summary ?? "")
        let mOn = s.kind == .m && s.id == "M\(model.bank + 1)"

        return Hotspot(kind: s.kind, summary: summary, selected: s.id == selected, held: held(s.id),
                       bankOn: mOn, bankColor: bankCol, muted: muted, w: s.rect.width * k, h: s.rect.height * k) {
            if s.kind == .m {
                model.bank = Int(String(s.id.last!))! - 1
            } else {
                onPick(s.id)
            }
        }
        .offset(x: s.rect.minX * k, y: s.rect.minY * k)
    }
}

// one key on the picture. clear unless hovered, held, picked or its the live bank
struct Hotspot: View {
    let kind: StageView.Kind
    let summary: String
    let selected: Bool
    let held: Bool
    let bankOn: Bool
    let bankColor: Color
    let muted: Bool
    let w: CGFloat
    let h: CGFloat
    var action: () -> Void

    @State private var hover = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: kind == .round ? min(w, h) / 2 : 6, style: .continuous)
        let stroke: Color = selected ? Theme.accent : held ? Theme.accent : bankOn ? bankColor : hover ? Color.white.opacity(0.45) : Color.clear

        Button(action: action) {
            ZStack(alignment: kind == .zone ? .center : .bottom) {
                shape.fill(held ? Theme.accent.opacity(0.35) : Color.clear)
                shape.strokeBorder(stroke, lineWidth: selected || held ? 2 : 1.5)
                if !summary.isEmpty {
                    chip.offset(y: kind == .zone || kind == .round ? 0 : 8)
                }
            }
            .frame(width: w, height: h)
            .shadow(color: selected ? Theme.accent.opacity(0.55) : bankOn ? bankColor.opacity(0.45) : .clear, radius: 8)
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .opacity(muted ? 0.4 : 1)
        .help(summary)
    }

    private var chip: some View {
        Text(summary)
            .font(.system(size: 10.5, weight: .semibold))
            .lineLimit(1)
            .foregroundColor(selected ? Color.black.opacity(0.85) : Theme.text)
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .background(Capsule().fill(selected ? Theme.accent : Color.black.opacity(0.85)))
            .overlay(Capsule().strokeBorder(selected ? Theme.accent : Theme.edgeHi, lineWidth: 1))
            .fixedSize()
    }
}
