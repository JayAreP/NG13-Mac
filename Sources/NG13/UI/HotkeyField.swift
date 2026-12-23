import AppKit
import SwiftUI

// takes every key while focused, tab return esc and cmd combos included, and hands
// out (keyCode, down). modifiers come through as their own keys off flagsChanged
final class CaptureView: NSView {
    var onKey: ((UInt16, Bool) -> Void)?
    var onFocus: ((Bool) -> Void)?
    var grabOnAppear = false

    private var down = Set<UInt16>()

    // device dependent flag bits, so left and right are told apart
    private static let modBits: [UInt16: UInt] = [0x38: 0x02, 0x3C: 0x04, 0x3B: 0x01, 0x3E: 0x2000, 0x3A: 0x20, 0x3D: 0x40, 0x37: 0x08, 0x36: 0x10]

    override var acceptsFirstResponder: Bool { true }

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
    }

    override func becomeFirstResponder() -> Bool {
        onFocus?(true)
        return true
    }

    override func resignFirstResponder() -> Bool {
        down.removeAll()
        onFocus?(false)
        return true
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if grabOnAppear, window != nil {
            DispatchQueue.main.async { self.window?.makeFirstResponder(self) }
        }
    }

    override func keyDown(with event: NSEvent) {
        if event.isARepeat { return }
        down.insert(event.keyCode)
        onKey?(event.keyCode, true)
    }

    override func keyUp(with event: NSEvent) {
        if down.remove(event.keyCode) != nil { onKey?(event.keyCode, false) }
    }

    // cmd combos come this way instead of keyDown
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard window?.firstResponder === self, event.type == .keyDown else { return false }
        keyDown(with: event)
        return true
    }

    override func flagsChanged(with event: NSEvent) {
        let code = event.keyCode
        guard let bit = CaptureView.modBits[code] else { return }

        if event.modifierFlags.rawValue & bit != 0 {
            if down.insert(code).inserted { onKey?(code, true) }
            return
        }

        if down.remove(code) != nil { onKey?(code, false) }

        // macos never sends keyUp for a key let go of while cmd was down. once cmd is up
        // anything still marked down is up for real
        if code == 0x37 || code == 0x36 {
            for k in down where Keymap.modifier(k) == nil {
                down.remove(k)
                onKey?(k, false)
            }
        }
    }
}

struct CaptureHost: NSViewRepresentable {
    var grab = false
    var onKey: (UInt16, Bool) -> Void
    var onFocus: (Bool) -> Void = { _ in }

    func makeNSView(context: Context) -> CaptureView {
        let v = CaptureView()
        v.grabOnAppear = grab
        return v
    }

    func updateNSView(_ v: CaptureView, context: Context) {
        v.onKey = onKey
        v.onFocus = onFocus
    }
}

// click it and press the combo you want. modifiers let go of with nothing else
// pressed = the modifiers are the binding, so a G key can be just Shift
struct HotkeyField: View {
    @Binding var text: String
    var placeholder = "click, press keys"

    @State private var focused = false
    @State private var held = Set<Keymap.Mod>()
    @State private var pressed = Set<Keymap.Mod>()
    @State private var done = true

    var body: some View {
        let shown = Keymap.display(text)
        ZStack(alignment: .leading) {
            // RoundedRectangle(cornerRadius: 5)
            //     .fill(Color(nsColor: .textBackgroundColor))
            // RoundedRectangle(cornerRadius: 5)
            //     .strokeBorder(focused ? Color.accentColor : Color(nsColor: .separatorColor), lineWidth: focused ? 2 : 1)
            RoundedRectangle(cornerRadius: 4)
                .fill(Theme.bg)
            RoundedRectangle(cornerRadius: 4)
                .strokeBorder(focused ? Theme.accent : Theme.edge, lineWidth: focused ? 2 : 1)
            Text(shown.isEmpty ? (focused ? "press keys…" : placeholder) : shown)
                .font(.system(size: shown.isEmpty ? 12 : 16, weight: shown.isEmpty ? .regular : .semibold))
                .foregroundColor(shown.isEmpty ? Theme.dim : Theme.text)
                .lineLimit(1)
                .padding(.horizontal, 12)
            CaptureHost(onKey: key, onFocus: { f in
                focused = f
                if !f {
                    held = []
                    done = true
                }
            })
        }
        // .frame(height: 24)
        .frame(minHeight: 24)
        .help(text)
    }

    private func key(_ code: UInt16, _ down: Bool) {
        if let m = Keymap.modifier(code) {
            if down {
                // first modifier of a new press, start over
                if held.isEmpty {
                    pressed = []
                    done = false
                }
                held.insert(m)
                pressed.insert(m)
            } else {
                if !done {
                    text = Keymap.compose(pressed, nil)
                    done = true
                }
                held.remove(m)
            }
            return
        }

        guard down, let name = Keymap.name(code) else { return }
        text = Keymap.compose(held, name)
        done = true
    }
}

// number box with a stepper, clamped on the way in
struct NumberField: View {
    @Binding var value: Int
    let range: ClosedRange<Int>
    var step = 1
    var width: CGFloat = 70

    var body: some View {
        let clamped = Binding<Int>(get: { value }, set: { value = min(max($0, range.lowerBound), range.upperBound) })
        HStack(spacing: 2) {
            TextField("", value: clamped, format: .number.grouping(.never))
                .multilineTextAlignment(.trailing)
                .frame(width: width)
            Stepper("", value: clamped, in: range, step: step)
                .labelsHidden()
        }
    }
}
