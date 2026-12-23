import AppKit

// logitech's own software reads the G13 too, so every key fires twice while its up.
// matched by name only, a com.logitech bundle prefix would catch Options+ (mouse stuff)
enum Lgs {
    private static func apps() -> [NSRunningApplication] {
        NSWorkspace.shared.runningApplications.filter { a in
            let n = (a.localizedName ?? "").lowercased()
            return n.contains("gaming software") || n.contains("g hub") || n.hasPrefix("lghub") || n == "lcore"
        }
    }

    static var running: Bool { !apps().isEmpty }

    static func close() {
        for a in apps() {
            Log.write("closing \(a.localizedName ?? "?")")
            a.terminate()
        }
    }
}
