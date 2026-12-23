import Foundation

// combo text is the windows build's: "Ctrl+Shift+F5", WinForms Keys names, so an imported
// pc config means the same thing here. this maps those names to mac kVK codes and back.
// Ctrl = control, Shift = shift, Alt = option, Win = command
enum Keymap {
    enum Mod: Int, CaseIterable {
        case ctrl, shift, alt, win
    }

    enum Token: Equatable {
        case key(UInt16)
        case mod(Mod)
        case mouse(MouseBtn)
    }

    // name, windows vk, mac kVK (nil = no mac key), short label for the ui
    private struct Entry {
        let name: String
        let vk: Int
        let kvk: UInt16?
        let label: String
    }

    private static let entries: [Entry] = {
        var e: [Entry] = []
        func add(_ name: String, _ vk: Int, _ kvk: UInt16?, _ label: String? = nil) {
            e.append(Entry(name: name, vk: vk, kvk: kvk, label: label ?? name))
        }

        let letters: [Character: UInt16] = [
            "A": 0x00, "S": 0x01, "D": 0x02, "F": 0x03, "H": 0x04, "G": 0x05, "Z": 0x06, "X": 0x07, "C": 0x08, "V": 0x09,
            "B": 0x0B, "Q": 0x0C, "W": 0x0D, "E": 0x0E, "R": 0x0F, "Y": 0x10, "T": 0x11, "O": 0x1F, "U": 0x20, "I": 0x22,
            "P": 0x23, "L": 0x25, "J": 0x26, "K": 0x28, "N": 0x2D, "M": 0x2E,
        ]
        for (i, c) in "ABCDEFGHIJKLMNOPQRSTUVWXYZ".enumerated() { add(String(c), 65 + i, letters[c]) }

        let digits: [UInt16] = [0x1D, 0x12, 0x13, 0x14, 0x15, 0x17, 0x16, 0x1A, 0x1C, 0x19]
        for i in 0..<10 { add("D\(i)", 48 + i, digits[i], "\(i)") }

        let fkeys: [UInt16?] = [0x7A, 0x78, 0x63, 0x76, 0x60, 0x61, 0x62, 0x64, 0x65, 0x6D, 0x67, 0x6F,
                                0x69, 0x6B, 0x71, 0x6A, 0x40, 0x4F, 0x50, 0x5A, nil, nil, nil, nil]
        for i in 0..<24 { add("F\(i + 1)", 112 + i, fkeys[i]) }

        let pad: [UInt16] = [0x52, 0x53, 0x54, 0x55, 0x56, 0x57, 0x58, 0x59, 0x5B, 0x5C]
        for i in 0..<10 { add("NumPad\(i)", 96 + i, pad[i], "Num \(i)") }
        add("Multiply", 106, 0x43, "Num *")
        add("Add", 107, 0x45, "Num +")
        add("Separator", 108, nil)
        add("Subtract", 109, 0x4E, "Num -")
        add("Decimal", 110, 0x41, "Num .")
        add("Divide", 111, 0x4B, "Num /")

        // first name for a code is the one the recorder writes
        add("Return", 13, 0x24, "Return")
        add("Enter", 13, 0x24, "Return")
        add("Tab", 9, 0x30)
        add("Space", 32, 0x31)
        add("Back", 8, 0x33, "⌫")
        add("Escape", 27, 0x35, "Esc")
        add("Delete", 46, 0x75, "⌦")
        // help sits where insert is on a pc board
        add("Insert", 45, 0x72, "Ins")
        add("Help", 47, 0x72, "Ins")
        add("Home", 36, 0x73)
        add("End", 35, 0x77)
        add("PageUp", 33, 0x74, "PgUp")
        add("Prior", 33, 0x74, "PgUp")
        add("PageDown", 34, 0x79, "PgDn")
        add("Next", 34, 0x79, "PgDn")
        add("Left", 37, 0x7B, "←")
        add("Up", 38, 0x7E, "↑")
        add("Right", 39, 0x7C, "→")
        add("Down", 40, 0x7D, "↓")
        add("Capital", 20, 0x39, "Caps")
        add("CapsLock", 20, 0x39, "Caps")
        add("Clear", 12, 0x47)
        add("VolumeMute", 173, 0x4A, "Mute")
        add("VolumeDown", 174, 0x49, "Vol-")
        add("VolumeUp", 175, 0x48, "Vol+")
        add("Pause", 19, nil)
        add("Snapshot", 44, nil, "PrtSc")
        add("PrintScreen", 44, nil, "PrtSc")
        add("Scroll", 145, nil)
        add("NumLock", 144, nil)
        add("Apps", 93, nil)

        add("OemSemicolon", 186, 0x29, ";")
        add("Oem1", 186, 0x29, ";")
        add("Oemplus", 187, 0x18, "=")
        add("Oemcomma", 188, 0x2B, ",")
        add("OemMinus", 189, 0x1B, "-")
        add("OemPeriod", 190, 0x2F, ".")
        add("OemQuestion", 191, 0x2C, "/")
        add("Oem2", 191, 0x2C, "/")
        add("Oemtilde", 192, 0x32, "`")
        add("Oem3", 192, 0x32, "`")
        add("OemOpenBrackets", 219, 0x21, "[")
        add("Oem4", 219, 0x21, "[")
        add("OemPipe", 220, 0x2A, "\\")
        add("Oem5", 220, 0x2A, "\\")
        add("OemCloseBrackets", 221, 0x1E, "]")
        add("Oem6", 221, 0x1E, "]")
        add("OemQuotes", 222, 0x27, "'")
        add("Oem7", 222, 0x27, "'")
        add("OemBackslash", 226, 0x0A, "§")
        add("Oem102", 226, 0x0A, "§")
        add("Oem8", 223, nil)
        return e
    }()

    private static let byName: [String: Entry] = {
        var d: [String: Entry] = [:]
        for e in entries where d[e.name.uppercased()] == nil { d[e.name.uppercased()] = e }
        return d
    }()

    private static let byVk: [Int: Entry] = {
        var d: [Int: Entry] = [:]
        for e in entries where d[e.vk] == nil { d[e.vk] = e }
        return d
    }()

    private static let byKvk: [UInt16: Entry] = {
        var d: [UInt16: Entry] = [:]
        for e in entries { if let k = e.kvk, d[k] == nil { d[k] = e } }
        return d
    }()

    private static let mods: [String: Mod] = [
        "CTRL": .ctrl, "SHIFT": .shift, "ALT": .alt, "WIN": .win,
        "CONTROLKEY": .ctrl, "LCONTROLKEY": .ctrl, "RCONTROLKEY": .ctrl,
        "SHIFTKEY": .shift, "LSHIFTKEY": .shift, "RSHIFTKEY": .shift,
        "MENU": .alt, "LMENU": .alt, "RMENU": .alt,
        "LWIN": .win, "RWIN": .win,
    ]
    private static let modVk: [Int: Mod] = [16: .shift, 160: .shift, 161: .shift, 17: .ctrl, 162: .ctrl, 163: .ctrl,
                                            18: .alt, 164: .alt, 165: .alt, 91: .win, 92: .win]

    private static let mice: [String: MouseBtn] = ["LBUTTON": .left, "RBUTTON": .right, "MBUTTON": .middle, "XBUTTON1": .back, "XBUTTON2": .forward]
    private static let miceVk: [Int: MouseBtn] = [1: .left, 2: .right, 4: .middle, 5: .back, 6: .forward]

    // mac modifier key codes, left and right
    private static let modKeys: [UInt16: Mod] = [0x3B: .ctrl, 0x3E: .ctrl, 0x38: .shift, 0x3C: .shift, 0x3A: .alt, 0x3D: .alt, 0x37: .win, 0x36: .win]

    static let modNames: [Mod: String] = [.ctrl: "Ctrl", .shift: "Shift", .alt: "Alt", .win: "Win"]
    private static let modSymbols: [Mod: String] = [.ctrl: "⌃", .shift: "⇧", .alt: "⌥", .win: "⌘"]
    private static let modWords: [Mod: String] = [.ctrl: "Control", .shift: "Shift", .alt: "Option", .win: "Command"]

    private static let gate = NSLock()
    private static var cache: [String: [Token]] = [:]

    // windows Enum.TryParse rules: any case, a bare number is a vk, junk drops out
    static func parse(_ text: String) -> [Token] {
        if text.isEmpty { return [] }

        gate.lock()
        defer { gate.unlock() }
        if let known = cache[text] { return known }

        var out: [Token] = []
        for raw in text.split(separator: "+") {
            let t = raw.trimmingCharacters(in: .whitespaces)
            if t.isEmpty { continue }
            let up = t.uppercased()

            if let m = mods[up] {
                out.append(.mod(m))
            } else if let b = mice[up] {
                out.append(.mouse(b))
            } else if let e = byName[up], let k = e.kvk {
                out.append(.key(k))
            } else if let n = Int(t) {
                if let m = modVk[n] {
                    out.append(.mod(m))
                } else if let b = miceVk[n] {
                    out.append(.mouse(b))
                } else if let k = byVk[n]?.kvk {
                    out.append(.key(k))
                }
            }
        }

        cache[text] = out
        return out
    }

    static func modifier(_ keyCode: UInt16) -> Mod? { modKeys[keyCode] }

    // the windows name for a mac key, what the hotkey box and recorder write
    static func name(_ keyCode: UInt16) -> String? {
        if let m = modKeys[keyCode] { return modNames[m] }
        return byKvk[keyCode]?.name
    }

    static func compose(_ held: Set<Mod>, _ key: String?) -> String {
        var parts = Mod.allCases.filter { held.contains($0) }.map { modNames[$0]! }
        if let key { parts.append(key) }
        return parts.joined(separator: "+")
    }

    // for showing, not saving. ⌃⇧F5, or words when its only modifiers
    static func display(_ text: String) -> String {
        let toks = text.split(separator: "+").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        if toks.isEmpty { return "" }

        var syms = ""
        var words: [String] = []
        var rest: [String] = []
        for t in toks {
            let up = t.uppercased()
            if let m = mods[up] {
                syms += modSymbols[m]!
                words.append(modWords[m]!)
            } else if let b = mice[up] {
                rest.append(KeyBinding.mouseNames[MouseBtn.allCases.firstIndex(of: b) ?? 0])
            } else if let e = byName[up] {
                rest.append(e.label)
            } else if let n = Int(t), let e = byVk[n] {
                rest.append(e.label)
            } else {
                rest.append(t)
            }
        }

        if rest.isEmpty { return words.joined(separator: "+") }
        return syms + rest.joined(separator: "+")
    }
}
