import Foundation

// plain text log next to config.json. rolls at 1MB and never throws.
// also goes to stderr so running the binary from a terminal shows it
enum Log {
    private static let rollAt = 1024 * 1024
    private static let gate = NSLock()

    static let file = ConfigStore.dir.appendingPathComponent("log.txt")
    private static let old = ConfigStore.dir.appendingPathComponent("log.1.txt")

    private static let stamp: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd HH:mm:ss.SSS"
        return f
    }()

    static func write(_ text: String) {
        gate.lock()
        defer { gate.unlock() }

        let fm = FileManager.default
        try? fm.createDirectory(at: ConfigStore.dir, withIntermediateDirectories: true)

        if let size = (try? fm.attributesOfItem(atPath: file.path))?[.size] as? Int, size > rollAt {
            try? fm.removeItem(at: old)
            try? fm.moveItem(at: file, to: old)
        }

        let line = Data("\(stamp.string(from: Date()))  \(text)\n".utf8)
        FileHandle.standardError.write(line)

        if let h = try? FileHandle(forWritingTo: file) {
            h.seekToEndOfFile()
            h.write(line)
            try? h.close()
        } else {
            try? line.write(to: file)
        }
    }

    static func error(_ at: String, _ e: Error) {
        write("ERROR \(at): \(e)")
    }
}
