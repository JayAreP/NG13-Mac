import Foundation

// the 40 key bits in bytes 3-7 of input report 1, low bit first. same map as windows,
// rechecked on the mac probe. 40-43 arent real bits, theyre the stick directions
// so they bind like any key
enum G13Keys {
    static let m1 = 29
    static let m2 = 30
    static let m3 = 31

    static let stickUp = 40
    static let stickDown = 41
    static let stickLeft = 42
    static let stickRight = 43
    static let count = 44

    // byte 5 bit 7. the light button is handled by the firmware, this just says on/off
    static let lightState = 23

    // never a press: two undefined bits, the light state, the light button (37+38 fire
    // together) and bit 39 which flips on most reports for no reason we know of
    static let live: UInt64 = ((1 << 40) - 1) & ~((1 << 22) | (1 << 23) | (1 << 36) | (1 << 37) | (1 << 38) | (1 << 39))

    // label is for the binding sheet title, cap is what fits on the key
    struct KeyInfo {
        let id: String
        let bit: Int
        let label: String
        let cap: String
    }

    static let bindable: [KeyInfo] = {
        var list = (0..<22).map { KeyInfo(id: "G\($0 + 1)", bit: $0, label: "G\($0 + 1)", cap: "G\($0 + 1)") }

        list.append(KeyInfo(id: "LEFT", bit: 33, label: "Thumb button (left)", cap: "THUMB L"))
        list.append(KeyInfo(id: "DOWN", bit: 34, label: "Thumb button (down)", cap: "THUMB D"))
        list.append(KeyInfo(id: "STICK", bit: 35, label: "Stick press", cap: "PRESS"))

        list.append(KeyInfo(id: "STICK_UP", bit: stickUp, label: "Stick up", cap: "UP"))
        list.append(KeyInfo(id: "STICK_DOWN", bit: stickDown, label: "Stick down", cap: "DOWN"))
        list.append(KeyInfo(id: "STICK_LEFT", bit: stickLeft, label: "Stick left", cap: "LEFT"))
        list.append(KeyInfo(id: "STICK_RIGHT", bit: stickRight, label: "Stick right", cap: "RIGHT"))

        list.append(KeyInfo(id: "BD", bit: 24, label: "LCD round button", cap: "●"))
        list.append(KeyInfo(id: "L1", bit: 25, label: "LCD button 1", cap: "L1"))
        list.append(KeyInfo(id: "L2", bit: 26, label: "LCD button 2", cap: "L2"))
        list.append(KeyInfo(id: "L3", bit: 27, label: "LCD button 3", cap: "L3"))
        list.append(KeyInfo(id: "L4", bit: 28, label: "LCD button 4", cap: "L4"))
        list.append(KeyInfo(id: "MR", bit: 32, label: "MR", cap: "MR"))
        return list
    }()

    private static let byBit: [KeyInfo?] = {
        var a = [KeyInfo?](repeating: nil, count: count)
        for k in bindable { a[k.bit] = k }
        return a
    }()

    static func info(_ bit: Int) -> KeyInfo? { bit >= 0 && bit < count ? byBit[bit] : nil }

    static func id(_ bit: Int) -> String? { info(bit)?.id }

    static func bits(_ r: [UInt8]) -> UInt64 {
        UInt64(r[3]) | UInt64(r[4]) << 8 | UInt64(r[5]) << 16 | UInt64(r[6]) << 24 | UInt64(r[7]) << 32
    }

    // short names for whatevers held, for the log and the settings strip
    static func names(_ mask: UInt64) -> String {
        var parts: [String] = []
        for bit in 0..<count where mask & (1 << UInt64(bit)) != 0 {
            if bit >= m1 && bit <= m3 {
                parts.append("M\(bit - m1 + 1)")
            } else if let id = id(bit) {
                parts.append(id)
            }
        }
        return parts.joined(separator: " ")
    }
}
