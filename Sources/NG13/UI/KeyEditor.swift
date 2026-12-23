import SwiftUI

// the assignments panel. edits go straight into the working copy, Save / Revert in
// the footer decide what sticks. replaces the old BindingSheet
struct KeyEditor: View {
    @ObservedObject var model: SettingsModel
    let keyId: String

    // private static let kinds: [BindKind] = [.none, .keys, .mouse, .macro]
    // private static let kindNames = ["Nothing", "Keystroke", "Mouse", "Macro"]
    private static let kinds: [BindKind] = [.none, .keys, .mouse, .macro, .device]
    private static let kindNames = ["Nothing", "Keystroke", "Mouse", "Macro", "G13"]

    private static let deviceGroups: [(String, [DeviceAction])] = [
        ("Banks", [.bankNext, .bankPrev, .bank1, .bank2, .bank3]),
        ("LCD screen", [.lcdNext, .lcdPrev, .lcdClock, .lcdLogo, .lcdCpu, .lcdMemory, .lcdSystem]),
        ("Backlight", [.backlight]),
    ]
    private static let modeHints = [
        "Held down for as long as you hold the G key.",
        "One quick press and release, however long you hold.",
        "Taps, waits, then taps again and again until you let go.",
        "First press holds it down, the next press lets go.",
    ]

    private var info: G13Keys.KeyInfo { G13Keys.bindable.first { $0.id == keyId } ?? G13Keys.bindable[0] }

    // nothing = no entry at all in the bank
    private var b: Binding<KeyBinding> {
        Binding(
            get: { model.profile.banks[model.bank].keys[keyId] ?? KeyBinding() },
            set: { v in
                if v.kind == .none {
                    model.profile.banks[model.bank].keys.removeValue(forKey: keyId)
                } else {
                    model.profile.banks[model.bank].keys[keyId] = v
                }
            }
        )
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("Assignments").font(.system(size: 24, weight: .semibold)).foregroundColor(Theme.text)

                HStack(alignment: .top) {
                    UnderTabs(titles: ["M1", "M2", "M3"], pick: $model.bank,
                              colors: model.profile.banks.map { Color(nsColor: Colours.ns($0.color)) })
                    ColorPicker("", selection: backlight, supportsOpacity: false)
                        .labelsHidden()
                        .help("Backlight for this bank")
                }

                Card {
                    HStack(alignment: .firstTextBaseline) {
                        Text("\(info.label) · \(KeyEditor.kindNames[KeyEditor.kinds.firstIndex(of: b.wrappedValue.kind) ?? 0])")
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundColor(Theme.text)
                        Spacer()
                        Text(keyId.hasPrefix("STICK") ? "Stick · M\(model.bank + 1)" : "Bank M\(model.bank + 1)")
                            .font(.system(size: 12)).foregroundColor(Theme.dim)
                    }

                    UnderTabs(titles: KeyEditor.kindNames, pick: Binding(
                        get: { KeyEditor.kinds.firstIndex(of: b.wrappedValue.kind) ?? 0 },
                        set: { b.wrappedValue.kind = KeyEditor.kinds[$0] }
                    ))

                    switch b.wrappedValue.kind {
                    case .none:
                        Text("This key does nothing. Pick Keystroke, Mouse or Macro above.")
                            .font(.system(size: 13)).foregroundColor(Theme.dim)
                    case .keys:
                        HotkeyField(text: b.keys, placeholder: "click, then press a key or combo")
                            .frame(height: 44)
                        Text("Control, Shift, Option and Command combos all work.")
                            .font(.system(size: 12)).foregroundColor(Theme.dim)
                        modes
                    case .mouse:
                        Theme.label("Mouse buttons")
                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                            ForEach(Array(MouseBtn.allCases.enumerated()), id: \.offset) { i, m in
                                Tile(title: KeyBinding.mouseNames[i], on: b.wrappedValue.button == m) { b.wrappedValue.button = m }
                            }
                        }
                        modes
                    case .macro:
                        MacroEditor(b: b).id("\(model.editing)|\(model.bank)|\(keyId)")
                    case .device:
                        ForEach(KeyEditor.deviceGroups, id: \.0) { name, acts in
                            Theme.label(name)
                            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                                ForEach(acts, id: \.self) { a in
                                    Tile(title: a.title, on: b.wrappedValue.action == a) { b.wrappedValue.action = a }
                                }
                            }
                        }
                        Text("G13 functions run on the keypad itself, nothing is sent to the Mac. Screen changes last until you save settings or restart.")
                            .font(.system(size: 12)).foregroundColor(Theme.dim)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    if b.wrappedValue.kind != .none {
                        VStack(alignment: .leading, spacing: 8) {
                            Theme.label("Name on the key")
                            DarkField(placeholder: "optional, shows on the board instead", text: b.label)
                        }
                        HStack {
                            FlatButton(title: "Clear") { b.wrappedValue = KeyBinding() }
                            Spacer()
                        }
                    }
                }

                Text("Click any key on the G13 to set it. M1, M2 and M3 switch banks here and on the device.")
                    .font(.system(size: 12)).foregroundColor(Theme.dim)
            }
            .padding(.horizontal, 30)
            .padding(.vertical, 26)
        }
    }

    // hold / tap / repeat / toggle, shared by keystroke and mouse
    private var modes: some View {
        VStack(alignment: .leading, spacing: 10) {
            Theme.label("When pressed").padding(.top, 4)
            HStack(spacing: 8) {
                ForEach(PressMode.allCases, id: \.self) { m in
                    Chip(title: m.rawValue, on: b.wrappedValue.mode == m) { b.wrappedValue.mode = m }
                }
            }
            Text(KeyEditor.modeHints[PressMode.allCases.firstIndex(of: b.wrappedValue.mode) ?? 0])
                .font(.system(size: 12)).foregroundColor(Theme.dim)
            if b.wrappedValue.mode == .repeat {
                HStack(spacing: 6) {
                    Text("Start after").foregroundColor(Theme.soft)
                    NumberField(value: b.repeatDelay, range: 0...5000, step: 50, width: 60)
                    Text("ms, then every").foregroundColor(Theme.dim)
                    NumberField(value: b.repeatRate, range: 10...5000, step: 10, width: 60)
                    Text("ms").foregroundColor(Theme.dim)
                }
                .font(.system(size: 13))
            }
        }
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

// steps, record, add by hand, playback. lifted out of the old sheet
struct MacroEditor: View {
    @Binding var b: KeyBinding

    @State private var sel: Int?
    @State private var stepKeys = ""
    @State private var waitMs = 50
    @State private var recording = false
    @State private var recDelays = true
    @State private var recDown = Set<UInt16>()
    @State private var recLast = Date()

    private static let hints = [
        "Plays through once per press.",
        "Loops for as long as you hold the key.",
        "First press starts it looping, the next press stops it.",
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Theme.label("Steps")
                Spacer()
                Toggle("Record delays", isOn: $recDelays).toggleStyle(.checkbox).foregroundColor(Theme.soft)
                FlatButton(title: recording ? "■  Stop" : "●  Record", prominent: recording) {
                    if recording { stopRecording() } else { startRecording() }
                }
            }

            ZStack(alignment: .topLeading) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        if b.macro.isEmpty {
                            Text("No steps yet. Record, or add them below.")
                                .font(.system(size: 12)).foregroundColor(Theme.dim).padding(10)
                        }
                        ForEach(Array(b.macro.enumerated()), id: \.offset) { i, s in
                            Text(String(format: "%3d  ", i + 1) + s.describe)
                                .font(.system(size: 12, design: .monospaced))
                                .foregroundColor(s.kind == .wait ? Theme.dim : Theme.text)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 10)
                                .frame(height: 24)
                                .background(sel == i ? Theme.accent.opacity(0.18) : Color.clear)
                                .contentShape(Rectangle())
                                .onTapGesture { sel = i }
                        }
                    }
                }

                // sits over the list while recording and eats every key
                if recording {
                    ZStack(alignment: .topLeading) {
                        Theme.bg
                        VStack(alignment: .leading, spacing: 3) {
                            Text("recording, press keys…").font(.system(size: 12, weight: .bold)).foregroundColor(Theme.accent)
                            ForEach(Array(b.macro.suffix(6).enumerated()), id: \.offset) { _, s in
                                Text(s.describe).font(.system(size: 12, design: .monospaced)).foregroundColor(Theme.text)
                            }
                        }
                        .padding(10)
                        CaptureHost(grab: true, onKey: recordKey)
                    }
                }
            }
            .frame(height: 170)
            .background(RoundedRectangle(cornerRadius: 4).fill(Theme.bg))
            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(recording ? Theme.accent : Theme.edge, lineWidth: recording ? 2 : 1))
            .clipShape(RoundedRectangle(cornerRadius: 4))

            HStack(spacing: 8) {
                FlatButton(title: "Delete") { deleteStep() }
                FlatButton(title: "Up") { moveStep(-1) }
                FlatButton(title: "Down") { moveStep(1) }
                Spacer()
                FlatButton(title: "Clear all") {
                    b.macro.removeAll()
                    sel = nil
                }
            }

            HStack(spacing: 8) {
                HotkeyField(text: $stepKeys, placeholder: "key").frame(width: 130, height: 32)
                FlatButton(title: "Tap") { addKeyStep(.tap) }
                FlatButton(title: "Down") { addKeyStep(.down) }
                FlatButton(title: "Up") { addKeyStep(.up) }
            }
            HStack(spacing: 8) {
                Text("Wait").foregroundColor(Theme.soft)
                NumberField(value: $waitMs, range: 1...60000, step: 10, width: 60)
                Text("ms").foregroundColor(Theme.dim)
                FlatButton(title: "Add wait") { addStep(MacroStep(kind: .wait, ms: waitMs)) }
            }
            .font(.system(size: 13))

            Theme.label("Playback").padding(.top, 4)
            HStack(spacing: 8) {
                Chip(title: "Once", on: b.macroMode == .once) { b.macroMode = .once }
                Chip(title: "While held", on: b.macroMode == .whileHeld) { b.macroMode = .whileHeld }
                Chip(title: "Toggle", on: b.macroMode == .toggle) { b.macroMode = .toggle }
            }
            Text(MacroEditor.hints[MacroMode.allCases.firstIndex(of: b.macroMode) ?? 0])
                .font(.system(size: 12)).foregroundColor(Theme.dim)
            if b.macroMode != .once {
                HStack(spacing: 6) {
                    Text("Pause between loops").foregroundColor(Theme.soft)
                    NumberField(value: $b.loopGap, range: 0...60000, step: 10, width: 60)
                    Text("ms").foregroundColor(Theme.dim)
                }
                .font(.system(size: 13))
            }
        }
        .onDisappear { stopRecording() }
    }

    private func addKeyStep(_ kind: StepKind) {
        if Keymap.parse(stepKeys).isEmpty { return }
        addStep(MacroStep(kind: kind, keys: stepKeys))
    }

    // lands after the selected step, or on the end
    private func addStep(_ s: MacroStep) {
        let at = sel.map { min($0 + 1, b.macro.count) } ?? b.macro.count
        b.macro.insert(s, at: at)
        sel = at
    }

    private func deleteStep() {
        guard let i = sel, i < b.macro.count else { return }
        b.macro.remove(at: i)
        sel = b.macro.isEmpty ? nil : min(i, b.macro.count - 1)
    }

    private func moveStep(_ by: Int) {
        guard let i = sel else { return }
        let j = i + by
        guard j >= 0, j < b.macro.count else { return }
        b.macro.swapAt(i, j)
        sel = j
    }

    private func startRecording() {
        recording = true
        b.macro.removeAll()
        sel = nil
        recDown.removeAll()
        recLast = Date()
    }

    private func stopRecording() {
        if !recording { return }
        // anything still held when you clicked stop gets let go of in the macro too
        for k in recDown { recordKey(k, false) }
        recDown.removeAll()
        recording = false
    }

    private func recordKey(_ code: UInt16, _ down: Bool) {
        guard let name = Keymap.name(code) else { return }

        if down {
            if !recDown.insert(code).inserted { return }
        } else {
            if recDown.remove(code) == nil { return }
        }

        let now = Date()
        let gap = Int(now.timeIntervalSince(recLast) * 1000)
        recLast = now

        if recDelays && !b.macro.isEmpty && gap >= 5 {
            b.macro.append(MacroStep(kind: .wait, ms: min(gap, 60000)))
        }

        // a down straight followed by its own up is just a tap
        if !down, let last = b.macro.last, last.kind == .down, last.keys == name {
            b.macro[b.macro.count - 1].kind = .tap
        } else {
            b.macro.append(MacroStep(kind: down ? .down : .up, keys: name))
        }
    }
}
