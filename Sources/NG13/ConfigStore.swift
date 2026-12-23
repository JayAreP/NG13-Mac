import Foundation

enum ConfigStore {
    static let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("NG13", isDirectory: true)

    static let file = dir.appendingPathComponent("config.json")

    // file was there but wouldnt read. the menu bar says so once
    private(set) static var loadError: String?

    private(set) static var firstRun = false

    static func load() -> ConfigFile {
        guard FileManager.default.fileExists(atPath: file.path) else {
            firstRun = true
            Log.write("no config yet, defaults")
            return .defaults()
        }

        do {
            var c = try JSONDecoder().decode(ConfigFile.self, from: Data(contentsOf: file))
            c.normalize()
            Log.write("config loaded, \(c.profiles.count) profile(s), default '\(c.activeProfile)'")
            return c
        } catch {
            // busted json. start from defaults but keep the old file next door
            Log.error("config load", error)
            loadError = "\(error)"

            let bad = dir.appendingPathComponent("config.json.bad")
            try? FileManager.default.removeItem(at: bad)
            try? FileManager.default.copyItem(at: file, to: bad)
            return .defaults()
        }
    }

    static func save(_ c: ConfigFile) throws {
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        let enc = JSONEncoder()
        // enc.outputFormatting = [.prettyPrinted, .withoutEscapingSlashes]
        // ^ key order came out different evry save
        enc.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        let data = try enc.encode(c)

        // tmp then rename, rename is atomic so nothing ever sees half a file
        let tmp = dir.appendingPathComponent("config.json.tmp")
        try data.write(to: tmp)
        if rename(tmp.path, file.path) != 0 {
            throw CocoaError(.fileWriteUnknown, userInfo: [NSFilePathErrorKey: file.path, NSUnderlyingErrorKey: POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)])
        }
        Log.write("config saved")
    }
}
