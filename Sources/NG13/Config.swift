import Foundation

// same json as the windows build so a pc config.json just drops in.
// enums read as strings any case, or plain numbers like the pc serializer allows
protocol LooseEnum: CaseIterable, Codable, RawRepresentable where RawValue == String, AllCases == [Self] {}

extension LooseEnum {
    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if let n = try? c.decode(Int.self), n >= 0, n < Self.allCases.count {
            self = Self.allCases[n]
            return
        }

        let s = try c.decode(String.self)
        guard let hit = Self.allCases.first(where: { $0.rawValue.caseInsensitiveCompare(s) == .orderedSame }) else {
            throw DecodingError.dataCorruptedError(in: c, debugDescription: "unknown value '\(s)'")
        }
        self = hit
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        try c.encode(rawValue)
    }
}

extension KeyedDecodingContainer {
    // missing = default, same as the pc side
    func get<T: Decodable>(_ key: Key, _ fallback: T) throws -> T {
        try decodeIfPresent(T.self, forKey: key) ?? fallback
    }
}

// device = a G13 function (banks, lcd, light) instead of anything sent to the mac.
// mac only, the windows build doesnt know it
enum BindKind: String, LooseEnum {
    case none = "None", keys = "Keys", mouse = "Mouse", macro = "Macro", device = "Device"
}

enum DeviceAction: String, LooseEnum {
    case bankNext = "BankNext", bankPrev = "BankPrev", bank1 = "Bank1", bank2 = "Bank2", bank3 = "Bank3"
    case lcdNext = "LcdNext", lcdPrev = "LcdPrev"
    case lcdClock = "LcdClock", lcdLogo = "LcdLogo", lcdCpu = "LcdCpu", lcdMemory = "LcdMemory", lcdSystem = "LcdSystem"
    case backlight = "Backlight"
    // windows only, same deal as LcdMode.fps
    case lcdFps = "LcdFps"

    // what fits on the key chip
    var short: String {
        switch self {
        case .bankNext: return "Bank ›"
        case .bankPrev: return "‹ Bank"
        case .bank1: return "M1"
        case .bank2: return "M2"
        case .bank3: return "M3"
        case .lcdNext: return "LCD ›"
        case .lcdPrev: return "‹ LCD"
        case .lcdClock: return "LCD clock"
        case .lcdLogo: return "LCD NG13"
        case .lcdCpu: return "LCD CPU"
        case .lcdMemory: return "LCD mem"
        case .lcdSystem: return "LCD stats"
        case .backlight: return "Light"
        case .lcdFps: return "LCD FPS"
        }
    }

    // and on the tiles in the editor
    var title: String {
        switch self {
        case .bankNext: return "Next bank"
        case .bankPrev: return "Previous bank"
        case .bank1: return "Bank M1"
        case .bank2: return "Bank M2"
        case .bank3: return "Bank M3"
        case .lcdNext: return "Next screen"
        case .lcdPrev: return "Previous screen"
        case .lcdClock: return "Show clock"
        case .lcdLogo: return "Show NG13"
        case .lcdCpu: return "Show CPU"
        case .lcdMemory: return "Show memory"
        case .lcdSystem: return "Show CPU + mem"
        case .backlight: return "Backlight on / off"
        case .lcdFps: return "Show FPS"
        }
    }
}

// keystroke / mouse button behaviour
enum PressMode: String, LooseEnum {
    case hold = "Hold", tap = "Tap", `repeat` = "Repeat", toggle = "Toggle"
}

enum MacroMode: String, LooseEnum {
    case once = "Once", whileHeld = "WhileHeld", toggle = "Toggle"
}

enum StepKind: String, LooseEnum {
    case tap = "Tap", down = "Down", up = "Up", wait = "Wait"
}

enum MouseBtn: String, LooseEnum {
    case left = "Left", right = "Right", middle = "Middle", back = "Back", forward = "Forward", wheelUp = "WheelUp", wheelDown = "WheelDown"
}

// what the big part of the lcd shows
enum LcdMode: String, LooseEnum {
    case clock = "Clock", logo = "Logo", cpu = "Cpu", memory = "Memory", system = "System"
    // windows only (RivaTuner). here so a pc config still loads, the mac shows "no FPS"
    case fps = "Fps"
}

// xbox only here so a pc file parses. normalize turns it into off
enum StickMode: String, LooseEnum {
    case off = "Off", mouse = "Mouse", keys = "Keys", xbox = "Xbox"
}

struct MacroStep: Codable, Equatable {
    var kind = StepKind.tap
    var keys = ""
    var ms = 0

    enum CodingKeys: String, CodingKey {
        case kind = "Kind", keys = "Keys", ms = "Ms"
    }

    var describe: String {
        switch kind {
        case .down: return "↓  \(Keymap.display(keys))"
        case .up: return "↑  \(Keymap.display(keys))"
        case .wait: return "   wait \(ms) ms"
        case .tap: return "⇵  \(Keymap.display(keys))"
        }
    }

    init(kind: StepKind, keys: String = "", ms: Int = 0) {
        self.kind = kind
        self.keys = keys
        self.ms = ms
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        kind = try c.get(.kind, kind)
        keys = try c.get(.keys, keys)
        ms = try c.get(.ms, ms)
    }
}

// what one G13 key does. Keys is the "Ctrl+Shift+F5" text form
struct KeyBinding: Codable, Equatable {
    var kind = BindKind.none
    var keys = ""
    var button = MouseBtn.left

    // shown on the key instead of the keys, optional
    var label = ""

    var mode = PressMode.hold
    var repeatDelay = 300
    var repeatRate = 50

    var macro: [MacroStep] = []
    var macroMode = MacroMode.once

    // pause between loops, while-held and toggle macros
    var loopGap = 0

    // kind device only
    var action = DeviceAction.bankNext

    enum CodingKeys: String, CodingKey {
        case kind = "Kind", keys = "Keys", button = "Button", label = "Label", mode = "Mode"
        case repeatDelay = "RepeatDelay", repeatRate = "RepeatRate", macro = "Macro", macroMode = "MacroMode", loopGap = "LoopGap"
        case action = "Action"
    }

    init() {}

    init(keys: String) {
        kind = .keys
        self.keys = keys
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        kind = try c.get(.kind, kind)
        keys = try c.get(.keys, keys)
        button = try c.get(.button, button)
        label = try c.get(.label, label)
        mode = try c.get(.mode, mode)
        repeatDelay = try c.get(.repeatDelay, repeatDelay)
        repeatRate = try c.get(.repeatRate, repeatRate)
        // nulls in the list just drop out
        macro = try c.get(.macro, [MacroStep?]()).compactMap { $0 }
        macroMode = try c.get(.macroMode, macroMode)
        loopGap = try c.get(.loopGap, loopGap)
        action = try c.get(.action, action)
    }

    static let mouseNames = ["Left click", "Right click", "Middle click", "Back (X1)", "Forward (X2)", "Wheel up", "Wheel down"]

    // var isEmpty: Bool { kind == .none || (kind == .keys && keys.isEmpty) }
    var isEmpty: Bool {
        switch kind {
        case .keys: return Keymap.parse(keys).isEmpty
        case .mouse, .device: return false
        case .macro: return macro.isEmpty
        case .none: return true
        }
    }

    // what goes on the key cap
    var summary: String {
        if isEmpty { return "" }
        let l = label.trimmingCharacters(in: .whitespaces)
        if !l.isEmpty { return l }

        switch kind {
        case .keys: return Keymap.display(keys)
        case .mouse: return KeyBinding.mouseNames[MouseBtn.allCases.firstIndex(of: button) ?? 0]
        case .device: return action.short
        default: return "macro · \(macro.count)"
        }
    }

    // little tag under the summary, empty for the plain cases
    var modeText: String {
        if isEmpty || kind == .device { return "" }
        if kind == .macro {
            switch macroMode {
            case .whileHeld: return "loop"
            case .toggle: return "toggle"
            case .once: return ""
            }
        }
        switch mode {
        case .tap: return "tap"
        case .repeat: return "repeat"
        case .toggle: return "toggle"
        case .hold: return ""
        }
    }

    mutating func normalize() {
        for i in macro.indices {
            macro[i].ms = macro[i].ms.clamped(0, 60000)
        }
        repeatDelay = repeatDelay.clamped(0, 5000)
        repeatRate = repeatRate.clamped(10, 5000)
        loopGap = loopGap.clamped(0, 60000)
    }
}

// M1 / M2 / M3. own keys, own backlight
struct Bank: Codable, Equatable {
    var color = "#FF6B1A"

    // ids kept upper case, thats the case insensitive part
    var keys: [String: KeyBinding] = [:]

    enum CodingKeys: String, CodingKey {
        case color = "Color", keys = "Keys"
    }

    init(color: String) {
        self.color = color
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        color = try c.get(.color, color)
        // keys = try c.get(.keys, keys)
        let raw = try c.get(.keys, [String: KeyBinding?]())
        keys = [:]
        for (id, b) in raw {
            if let b { keys[id.uppercased()] = b }
        }
    }
}

struct StickConfig: Codable, Equatable {
    var mode = StickMode.keys

    // percent of full throw
    var deadzone = 25

    // points a second at full push, mouse mode
    var mouseSpeed = 1200
    var invertY = false

    // old configs had one set of direction keys per profile. read, moved into
    // the banks as STICK_* then dropped, never written
    var up: String?
    var down: String?
    var left: String?
    var right: String?

    enum CodingKeys: String, CodingKey {
        case mode = "Mode", deadzone = "Deadzone", mouseSpeed = "MouseSpeed", invertY = "InvertY"
        case up = "Up", down = "Down", left = "Left", right = "Right"
    }

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        mode = try c.get(.mode, mode)
        deadzone = try c.get(.deadzone, deadzone)
        mouseSpeed = try c.get(.mouseSpeed, mouseSpeed)
        invertY = try c.get(.invertY, invertY)
        up = try c.decodeIfPresent(String.self, forKey: .up)
        down = try c.decodeIfPresent(String.self, forKey: .down)
        left = try c.decodeIfPresent(String.self, forKey: .left)
        right = try c.decodeIfPresent(String.self, forKey: .right)
    }
}

struct Profile: Codable, Equatable {
    var name = "Default"

    // the .app path, matched on the bundle name so a moved app still works
    var exePath = ""
    var banks: [Bank] = []
    var stick = StickConfig()

    enum CodingKeys: String, CodingKey {
        case name = "Name", exePath = "ExePath", banks = "Banks", stick = "Stick"
    }

    static let bankColours = ["#FF6B1A", "#1A9BFF", "#7CFF1A"]

    init(name: String) {
        self.name = name
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = try c.get(.name, name)
        exePath = try c.get(.exePath, exePath)
        banks = try c.get(.banks, [Bank?]()).compactMap { $0 }
        stick = try c.get(.stick, stick)
    }

    var appName: String {
        let p = exePath.trimmingCharacters(in: .whitespaces)
        return p.isEmpty ? "" : (p as NSString).lastPathComponent
    }

    // a fresh profile gets WASD on the stick in every bank, the rest is blank
    static func create(_ name: String) -> Profile {
        var p = Profile(name: name)
        p.normalize()
        for i in p.banks.indices {
            p.banks[i].keys["STICK_UP"] = KeyBinding(keys: "W")
            p.banks[i].keys["STICK_DOWN"] = KeyBinding(keys: "S")
            p.banks[i].keys["STICK_LEFT"] = KeyBinding(keys: "A")
            p.banks[i].keys["STICK_RIGHT"] = KeyBinding(keys: "D")
        }
        return p
    }

    mutating func normalize() {
        if name.trimmingCharacters(in: .whitespaces).isEmpty { name = "Profile" }

        while banks.count < 3 { banks.append(Bank(color: Profile.bankColours[banks.count])) }
        if banks.count > 3 { banks.removeSubrange(3...) }

        for i in banks.indices {
            if !Colours.valid(banks[i].color) { banks[i].color = "#FF6B1A" }
            for id in banks[i].keys.keys { banks[i].keys[id]?.normalize() }
        }

        stick.deadzone = stick.deadzone.clamped(5, 90)
        stick.mouseSpeed = stick.mouseSpeed.clamped(100, 5000)
        if stick.mode == .xbox { stick.mode = .off }

        moveOld(stick.up, "STICK_UP")
        moveOld(stick.down, "STICK_DOWN")
        moveOld(stick.left, "STICK_LEFT")
        moveOld(stick.right, "STICK_RIGHT")
        stick.up = nil
        stick.down = nil
        stick.left = nil
        stick.right = nil
    }

    private mutating func moveOld(_ keys: String?, _ id: String) {
        guard let keys, !keys.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        for i in banks.indices where banks[i].keys[id] == nil {
            banks[i].keys[id] = KeyBinding(keys: keys)
        }
    }
}

struct ConfigFile: Codable, Equatable {
    var profiles: [Profile] = []

    // the one that runs when no app matches
    var activeProfile = "Default"

    // stick rest point, raw 0-255. belongs to the hardware so its not per profile
    var centerX = 128
    var centerY = 128

    // var lcdClock = true
    // the windows build only knows LcdClock, so it follows the mode: on for the clock,
    // off (NG13) for everything else
    var lcdClock = true
    var lcdMode = LcdMode.clock {
        didSet { lcdClock = lcdMode == .clock }
    }

    enum CodingKeys: String, CodingKey {
        case profiles = "Profiles", activeProfile = "ActiveProfile", centerX = "CenterX", centerY = "CenterY", lcdClock = "LcdClock"
        case lcdMode = "LcdMode"
    }

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        profiles = try c.get(.profiles, [Profile?]()).compactMap { $0 }
        activeProfile = try c.get(.activeProfile, activeProfile)
        centerX = try c.get(.centerX, centerX)
        centerY = try c.get(.centerY, centerY)
        lcdClock = try c.get(.lcdClock, lcdClock)
        // a pc file has no LcdMode, go off the old switch
        lcdMode = try c.get(.lcdMode, lcdClock ? LcdMode.clock : LcdMode.logo)
    }

    func active() -> Profile { find(activeProfile) ?? profiles[0] }

    func find(_ name: String?) -> Profile? {
        guard let name, !name.isEmpty else { return nil }
        return profiles.first { $0.name.caseInsensitiveCompare(name) == .orderedSame }
    }

    func matchApp(_ path: String?) -> Profile? {
        guard let path, !path.isEmpty else { return nil }
        let name = (path as NSString).lastPathComponent
        return profiles.first { !$0.appName.isEmpty && $0.appName.caseInsensitiveCompare(name) == .orderedSame }
    }

    mutating func normalize() {
        if profiles.isEmpty { profiles.append(Profile.create("Default")) }
        for i in profiles.indices { profiles[i].normalize() }

        if find(activeProfile) == nil { activeProfile = profiles[0].name }
        centerX = centerX.clamped(1, 254)
        centerY = centerY.clamped(1, 254)
    }

    static func defaults() -> ConfigFile {
        var c = ConfigFile()
        c.normalize()
        return c
    }
}

enum Colours {
    // 6 hex digits, any number of leading #s like the pc side
    static func valid(_ hex: String) -> Bool {
        let s = hex.drop { $0 == "#" }
        return s.count == 6 && s.allSatisfy { "0123456789abcdefABCDEF".contains($0) }
    }

    static func rgb(_ hex: String) -> (UInt8, UInt8, UInt8) {
        guard valid(hex), let v = UInt32(hex.drop { $0 == "#" }, radix: 16) else { return (0xFF, 0x6B, 0x1A) }
        return (UInt8(v >> 16 & 0xFF), UInt8(v >> 8 & 0xFF), UInt8(v & 0xFF))
    }
}

extension Int {
    func clamped(_ lo: Int, _ hi: Int) -> Int { Swift.min(Swift.max(self, lo), hi) }
}
