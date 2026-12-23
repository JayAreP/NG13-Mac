import SwiftUI

// the dark look off the canvas mockup. window is forced to darkAqua so the stock
// controls (text fields, colour well) match
enum Theme {
    static func hex(_ v: UInt32) -> Color {
        Color(.sRGB, red: Double(v >> 16 & 0xFF) / 255, green: Double(v >> 8 & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
    }

    static let bg = hex(0x0D0F13)
    static let rail = hex(0x0A0C0F)
    static let card = hex(0x161A20)
    static let tile = hex(0x1B1F26)
    static let line = hex(0x1F232A)
    static let edge = hex(0x2A2F38)
    static let edgeHi = hex(0x4A515D)
    static let text = hex(0xE8EAED)
    static let soft = hex(0xC9CED6)
    static let dim = hex(0x8A93A0)
    static let good = hex(0x4ADE80)
    static let warn = hex(0xF5A524)
    static let accent = hex(0xFF6B1A)

    // small caps headers, wide tracking
    static func label(_ s: String) -> some View {
        Text(s.uppercased())
            .font(.system(size: 11, weight: .semibold))
            .tracking(1.8)
            .foregroundColor(dim)
    }
}

// pill button, filled with the accent when on
struct Chip: View {
    let title: String
    var on = false
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(on ? Color.black.opacity(0.85) : Theme.soft)
                .padding(.horizontal, 16)
                .frame(height: 34)
                .background(Capsule().fill(on ? Theme.accent : Color.clear))
                .overlay(Capsule().strokeBorder(on ? Theme.accent : Theme.edge, lineWidth: 1))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

// row of upper case tabs with an underline under the one thats picked
struct UnderTabs: View {
    let titles: [String]
    @Binding var pick: Int
    var colors: [Color]? = nil

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 26) {
                ForEach(Array(titles.enumerated()), id: \.offset) { i, t in
                    Button { pick = i } label: {
                        VStack(spacing: 10) {
                            Text(t.uppercased())
                                .font(.system(size: 12, weight: .semibold))
                                .tracking(1.6)
                                .foregroundColor(i == pick ? Theme.text : Theme.dim)
                            Rectangle()
                                .fill(i == pick ? (colors?[i] ?? Theme.accent) : Color.clear)
                                .frame(height: 2)
                        }
                        .fixedSize()
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                Spacer(minLength: 0)
            }
            Rectangle().fill(Theme.line).frame(height: 1)
        }
    }
}

// flat square-ish command tile, like the mouse buttons on the mockup
struct Tile: View {
    let title: String
    var on = false
    var action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 13))
                .foregroundColor(Theme.text)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 14)
                .frame(height: 42)
                .background(RoundedRectangle(cornerRadius: 4).fill(on ? Theme.accent.opacity(0.14) : Theme.tile))
                .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(on ? Theme.accent : hover ? Theme.edgeHi : Theme.edge, lineWidth: 1))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
    }
}

// plain bordered button in the dark style
struct FlatButton: View {
    let title: String
    var prominent = false
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 13, weight: prominent ? .semibold : .regular))
                .foregroundColor(prominent ? Color.black.opacity(0.85) : Theme.text)
                .padding(.horizontal, prominent ? 22 : 16)
                .frame(height: 34)
                .background(RoundedRectangle(cornerRadius: 4).fill(prominent ? Theme.accent : Theme.tile))
                .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(prominent ? Theme.accent : Theme.edge, lineWidth: 1))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct Card<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 14) { content }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 6).fill(Theme.card))
            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Theme.edge, lineWidth: 1))
    }
}

// dark text box. plain TextField under it, the border is ours
struct DarkField: View {
    let placeholder: String
    @Binding var text: String
    var onCommit: () -> Void = {}

    var body: some View {
        TextField(placeholder, text: $text)
            .textFieldStyle(.plain)
            .font(.system(size: 13))
            .foregroundColor(Theme.text)
            .padding(.horizontal, 10)
            .frame(height: 32)
            .background(RoundedRectangle(cornerRadius: 4).fill(Theme.bg))
            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Theme.edge, lineWidth: 1))
            .onSubmit(onCommit)
    }
}

// label on the left, a switch on the right
struct SwitchRow: View {
    let title: String
    var note = ""
    @Binding var on: Bool

    var body: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.system(size: 14)).foregroundColor(Theme.text)
                if !note.isEmpty { Text(note).font(.system(size: 12)).foregroundColor(Theme.dim) }
            }
            Spacer()
            Toggle("", isOn: $on).toggleStyle(.switch).labelsHidden().tint(Theme.accent)
        }
    }
}
