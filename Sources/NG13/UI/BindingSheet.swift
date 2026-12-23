import SwiftUI

// the old per key sheet. the inline KeyEditor replaced it
/*
// what one key does. a sheet off a click on the board, only Cancel / OK get you out
struct BindingSheet: View {
    let key: G13Keys.KeyInfo
    let place: String
    let done: (KeyBinding?) -> Void

    @State private var b: KeyBinding
    @State private var sel: Int?
    @State private var stepKeys = ""
    @State private var waitMs = 50

    // recording
    @State private var recording = false
    @State private var recDelays = true
    @State private var recDown = Set<UInt16>()
    @State private var recLast = Date()

    private static let modeHints = [
        "held down for as long as you hold the G key",
        "one quick press, however long you hold",
        "presses again and again while you hold it",
        "first press holds it down, the next press lets go",
    ]

    private static let macroHints = [
        "plays through once per press",
        "loops for as long as you hold the key",
        "first press starts it looping, the next press stops it",
    ]

    init(key: G13Keys.KeyInfo, start: KeyBinding?, place: String, done: @escaping (KeyBinding?) -> Void) {
        self.key = key
        self.place = place
        self.done = done
        _b = State(initialValue: start ?? KeyBinding())
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text(key.label).font(.title2.bold())
                Spacer()
                Text(place).font(.callout).foregroundStyle(.secondary)
            }

            HStack {
                Text("Name on the key")
                Spacer()
                TextField("optional", text: $b.label)
                    .frame(width: 240)
                    .disabled(b.kind == .none)
            }

            Picker("", selection: $b.kind) {
                Text("Nothing").tag(BindKind.none)
                Text("Keystroke").tag(BindKind.keys)
                Text("Mouse").tag(BindKind.mouse)
                Text("Macro").tag(BindKind.macro)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .onChange(of: b.kind) { k in
                if k != .macro { stopRecording() }
            }

            switch b.kind {
            case .none:
                Text("This key does nothing.").foregroundStyle(.secondary)
            case .keys:
                HStack {
                    Text("Key or combo")
                    Spacer()
                    HotkeyField(text: $b.keys).frame(width: 300)
                }
                hint("click the box and press it. Control / Shift / Option / Command combos are fine")
                modeSection
            case .mouse:
                HStack {
                    Text("Button")
                    Spacer()
                    Picker("", selection: $b.button) {
                        ForEach(Array(MouseBtn.allCases.enumerated()), id: \.offset) { i, m in
                            Text(KeyBinding.mouseNames[i]).tag(m)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 240)
                }
                modeSection
            case .macro:
                macroSection
            }

            Spacer(minLength: 0)

            HStack {
                Spacer()
                Button("Cancel") {
                    stopRecording()
                    done(nil)
                }
                Button("OK") { ok() }
                    .buttonStyle(.borderedProminent)
            }
        }
        .padding(18)
        .frame(width: 560, height: 572)
    }

    private func hint(_ s: String) -> some View {
        Text(s).font(.callout).italic().foregroundStyle(.secondary)
    }

    private func caption(_ s: String) -> some View {
        Text(s).font(.caption.bold()).foregroundColor(.accentColor)
    }

    // shared by keystroke and mouse
    private var modeSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            caption("WHEN PRESSED").padding(.top, 8)
            Picker("", selection: $b.mode) {
                Text("Hold").tag(PressMode.hold)
                Text("Tap").tag(PressMode.tap)
                Text("Repeat").tag(PressMode.repeat)
                Text("Toggle").tag(PressMode.toggle)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 400)

            hint(BindingSheet.modeHints[PressMode.allCases.firstIndex(of: b.mode) ?? 0])

            if b.mode == .repeat {
                HStack {
                    Text("Start after")
                    NumberField(value: $b.repeatDelay, range: 0...5000, step: 50)
                    Text("ms, then every").foregroundStyle(.secondary)
                    NumberField(value: $b.repeatRate, range: 10...5000, step: 10)
                    Text("ms").foregroundStyle(.secondary)
                }
            }
        }
    }

    private var macroSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 12) {
                ZStack(alignment: .topLeading) {
                    List(selection: $sel) {
                        ForEach(Array(b.macro.enumerated()), id: \.offset) { i, s in
                            Text(String(format: "%3d  ", i + 1) + s.describe)
                                .font(.system(size: 12, design: .monospaced))
                                .foregroundStyle(s.kind == .wait ? .secondary : .primary)
                                .tag(i)
                        }
                    }
                    .listStyle(.bordered(alternatesRowBackgrounds: false))

                    // sits over the list while recording and eats every key
                    if recording {
                        ZStack(alignment: .topLeading) {
                            Color(nsColor: .textBackgroundColor)
                            VStack(alignment: .leading, spacing: 3) {
                                Text("recording, press keys…").foregroundColor(.accentColor).font(.callout.bold())
                                ForEach(Array(b.macro.suffix(7).enumerated()), id: \.offset) { _, s in
                                    Text(s.describe).font(.system(size: 12, design: .monospaced))
                                }
                            }
                            .padding(8)
                            CaptureHost(grab: true, onKey: recordKey)
                        }
                        .overlay(RoundedRectangle(cornerRadius: 2).strokeBorder(Color.accentColor, lineWidth: 2))
                    }
                }
                .frame(width: 330, height: 196)

                VStack(spacing: 8) {
                    Button(recording ? "■ Stop" : "● Record") {
                        if recording { stopRecording() } else { startRecording() }
                    }
                    .tint(recording ? .accentColor : nil)
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    Button("Delete step") { deleteStep() }
                    Button("Move up") { moveStep(-1) }
                    Button("Move down") { moveStep(1) }
                    Button("Clear all") {
                        b.macro.removeAll()
                        sel = nil
                    }
                }
                .buttonStyle(.bordered)
                .frame(maxWidth: .infinity)
            }

            // add a step by hand
            HStack {
                Text("Add").frame(width: 36, alignment: .leading)
                HotkeyField(text: $stepKeys).frame(width: 140)
                Button("Tap") { addKeyStep(.tap) }
                Button("Down") { addKeyStep(.down) }
                Button("Up") { addKeyStep(.up) }
            }
            HStack {
                Text("Wait").frame(width: 36, alignment: .leading)
                NumberField(value: $waitMs, range: 1...60000, step: 10, width: 70)
                Text("ms").foregroundStyle(.secondary)
                Button("Add") { addStep(MacroStep(kind: .wait, ms: waitMs)) }
                Spacer()
                Toggle("Record delays", isOn: $recDelays)
            }

            caption("PLAYBACK").padding(.top, 4)
            HStack {
                Picker("", selection: $b.macroMode) {
                    Text("Once").tag(MacroMode.once)
                    Text("While held").tag(MacroMode.whileHeld)
                    Text("Toggle").tag(MacroMode.toggle)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 330)
                Spacer()
                Text("Loop pause")
                NumberField(value: $b.loopGap, range: 0...60000, step: 10, width: 60)
                    .disabled(b.macroMode == .once)
            }
            hint(BindingSheet.macroHints[MacroMode.allCases.firstIndex(of: b.macroMode) ?? 0])
        }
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

        // a down straight followed by its own up is just a tap. only happens with
        // delays off, otherwise theres a wait in between
        if !down, let last = b.macro.last, last.kind == .down, last.keys == name {
            b.macro[b.macro.count - 1].kind = .tap
        } else {
            b.macro.append(MacroStep(kind: down ? .down : .up, keys: name))
        }
    }

    private func ok() {
        stopRecording()
        var r = b
        r.label = r.label.trimmingCharacters(in: .whitespaces)
        r.normalize()

        // dont carry the other kinds' leftovers into the config
        if r.kind != .keys { r.keys = "" }
        if r.kind != .macro { r.macro = [] }
        done(r)
    }
}
*/
