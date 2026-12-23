import AppKit
import UserNotifications

@main
final class App: NSObject, NSApplicationDelegate, NSMenuDelegate {
    // a second copy posts this and quits, the running one opens settings
    static let wakeName = Notification.Name("local.ng13.showSettings")

    // NSApplication only holds its delegate weakly
    private static var keep: App?

    private var item: NSStatusItem!
    private var statusLine: NSMenuItem!
    private var profileLine: NSMenuItem!
    private var startLine: NSMenuItem!
    private var axLine: NSMenuItem!

    private let device = G13Device()
    private var engine: Engine!
    private let settings = SettingsWindow()
    private var file = ConfigFile()
    private var running = ""
    private var bank = 0
    private var held: UInt64 = 0
    private var lcdKey = ""
    // what the lcd shows right now. starts as the saved mode, the G13 screen functions
    // step it round without touching the file
    private var lcdShow = LcdMode.clock
    private var lightOff = false
    private var tick: Timer?

    static func main() {
        let app = NSApplication.shared
        let d = App()
        keep = d
        app.delegate = d
        app.setActivationPolicy(.accessory)
        app.run()
    }

    func applicationDidFinishLaunching(_ note: Notification) {
        // two copies would both send every key
        if let id = Bundle.main.bundleIdentifier {
            let others = NSRunningApplication.runningApplications(withBundleIdentifier: id).filter { $0 != .current }
            if !others.isEmpty {
                DistributedNotificationCenter.default().postNotificationName(App.wakeName, object: nil, userInfo: nil, deliverImmediately: true)
                exit(0)
            }
        }

        Log.write("starting \(App.version) on macOS \(ProcessInfo.processInfo.operatingSystemVersionString)")

        file = ConfigStore.load()
        running = file.active().name
        Live.shared.profile = running

        engine = Engine(file: file, profile: file.active())
        lcdShow = file.lcdMode
        engine.onAction = { [weak self] a in
            DispatchQueue.main.async { self?.deviceAction(a) }
        }
        engine.onBank = { [weak self] b in
            DispatchQueue.main.async { self?.bankChanged(b) }
        }
        engine.start()

        // posting keys needs this, without it macOS drops them and says nothing
        if Output.allowed {
            Log.write("accessibility: granted")
        } else {
            Log.write("accessibility: not granted, asking")
            Output.ask()
        }

        // settings or any of our windows in front = dont type into ourselves
        let nc = NotificationCenter.default
        nc.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            self?.engine.muted = true
        }
        nc.addObserver(forName: NSApplication.didResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
            self?.engine.muted = false
        }

        DistributedNotificationCenter.default().addObserver(self, selector: #selector(wake), name: App.wakeName, object: nil)

        buildItem()

        device.onChange = { [weak self] up in
            DispatchQueue.main.async { self?.connectionChanged(up) }
        }
        device.onReport = { [weak self] r in self?.report(r) }
        device.start()

        // clock on the lcd. only pushes a frame when the text changes
        // tick = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in self?.refreshLcd(false) }
        // stats sample on the same tick so the settings preview has numbers even with no G13
        tick = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            SysStats.shared.sample()
            self?.refreshLcd(false)
        }

        if let err = ConfigStore.loadError {
            notify("Settings file couldn't be read", "Defaults are loaded. The old file is next to config.json as config.json.bad.")
            Log.write("told the user about: \(err)")
        }

        // nothing set up yet, go straight to the keys
        if ConfigStore.firstRun { openSettings() }
    }

    func applicationWillTerminate(_ note: Notification) {
        engine.stop()
        device.writeFrame(Lcd.blank())
        device.stop()
        Log.write("exit")
    }

    // menu bar

    private func buildItem() {
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        // item.button?.image = App.glyph()
        // item.button?.appearsDisabled = true
        item.button?.image = App.glyph(live: false)
        item.button?.toolTip = "NG13 · G13 not found"

        let menu = NSMenu()
        menu.delegate = self
        menu.autoenablesItems = false

        let title = NSMenuItem(title: "NG13", action: nil, keyEquivalent: "")
        title.isEnabled = false
        menu.addItem(title)
        menu.addItem(.separator())

        // info lines. enabled with no action so they read as normal text, not greyed
        statusLine = NSMenuItem(title: "", action: nil, keyEquivalent: "")
        menu.addItem(statusLine)

        profileLine = NSMenuItem(title: "", action: nil, keyEquivalent: "")
        menu.addItem(profileLine)

        axLine = NSMenuItem(title: "Allow NG13 to send keys…", action: #selector(openAccessibility), keyEquivalent: "")
        axLine.target = self
        menu.addItem(axLine)

        menu.addItem(.separator())

        let settingsItem = NSMenuItem(title: "Settings…", action: #selector(openSettings), keyEquivalent: ",")
        settingsItem.target = self
        menu.addItem(settingsItem)

        startLine = NSMenuItem(title: "Start at login", action: #selector(toggleStart), keyEquivalent: "")
        startLine.target = self
        menu.addItem(startLine)

        let about = NSMenuItem(title: "About NG13", action: #selector(showAbout), keyEquivalent: "")
        about.target = self
        menu.addItem(about)

        menu.addItem(.separator())

        let quit = NSMenuItem(title: "Quit NG13", action: #selector(quit), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)

        item.menu = menu
    }

    func menuWillOpen(_ menu: NSMenu) {
        // statusLine.title = device.connected ? "● G13 connected" : "○ G13 not found"
        let up = device.connected
        let font = NSFont.menuFont(ofSize: 0)
        let line = NSMutableAttributedString(string: up ? "● " : "○ ", attributes: [.font: font, .foregroundColor: up ? NSColor.systemGreen : NSColor.secondaryLabelColor])
        line.append(NSAttributedString(string: up ? "G13 connected" : "G13 not found", attributes: [.font: font, .foregroundColor: NSColor.labelColor]))
        statusLine.attributedTitle = line
        profileLine.title = "profile: \(running) · M\(bank + 1)"
        startLine.state = AutoStart.enabled ? .on : .off
        axLine.isHidden = Output.allowed
    }

    @objc private func openAccessibility() {
        if Output.ask() { return }
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }

    private func bankChanged(_ b: Int) {
        bank = b
        Live.shared.bank = b
        applyLights()
        refreshLcd(true)
    }

    private func connectionChanged(_ up: Bool) {
        Log.write("icon -> \(up ? "live" : "grey"), button \(item.button == nil ? "missing" : "ok")")
        // item.button?.appearsDisabled = !up
        // ^ never un-greyed once set, swap images instead
        item.button?.image = App.glyph(live: up)
        item.button?.toolTip = up ? "NG13 · \(running) · M\(bank + 1)" : "NG13 · G13 not found"
        Live.shared.connected = up
        engine.connected = up
        if up {
            applyLights()
            refreshLcd(true)
        } else {
            Live.shared.held = 0
            lcdKey = ""
        }
    }

    // backlight to the bank colour, the matching m-key led on
    private func applyLights() {
        let p = file.find(running) ?? file.active()
        let (r, g, b) = Colours.rgb(p.banks[bank].color)
        // device.setFeature([7, r, g, b, 0])
        device.setFeature(lightOff ? [7, 0, 0, 0, 0] : [7, r, g, b, 0])
        device.setFeature([5, UInt8(1 << bank), 0, 0, 0])
    }

    // G13 functions off a key. banks never get here, the engine does those
    private func deviceAction(_ a: DeviceAction) {
        // let all = LcdMode.allCases
        let all = LcdMode.allCases.filter { $0 != .fps }
        let at = all.firstIndex(of: lcdShow) ?? 0
        switch a {
        case .lcdNext: lcdShow = all[(at + 1) % all.count]
        case .lcdPrev: lcdShow = all[(at + all.count - 1) % all.count]
        case .lcdClock: lcdShow = .clock
        case .lcdLogo: lcdShow = .logo
        case .lcdCpu: lcdShow = .cpu
        case .lcdMemory: lcdShow = .memory
        case .lcdSystem: lcdShow = .system
        case .backlight:
            lightOff.toggle()
            applyLights()
            Log.write("backlight \(lightOff ? "off" : "on")")
            return
        default: return
        }
        Log.write("lcd -> \(lcdShow.rawValue)")
        // the tick keeps the stats fresh, a resample here would be a few ms of cpu
        refreshLcd(true)
    }

    private func refreshLcd(_ force: Bool) {
        guard device.connected else { return }
        // let big = Lcd.big(file.lcdClock)
        let body = Lcd.body(lcdShow)
        let key = "\(running)|\(bank)|\(Lcd.key(body))"
        if !force && key == lcdKey { return }
        lcdKey = key
        device.writeFrame(Lcd.pack(Lcd.render(profile: running, bank: bank, body: body)))
    }

    // hid thread. the engine sends the keys and flips banks, this feeds the settings strip
    private func report(_ r: [UInt8]) {
        engine.report(r)

        let x = Int(r[1]), y = Int(r[2])
        // let now = G13Keys.bits(r) & G13Keys.live
        let now = (G13Keys.bits(r) & G13Keys.live) | engine.stickDirs()
        let was = held
        held = now

        // // M1-M3 just pressed = bank switch
        // var newBank: Int?
        // for i in 0..<3 {
        //     let bit = UInt64(1) << UInt64(G13Keys.m1 + i)
        //     if now & bit != 0 && was & bit == 0 { newBank = i }
        // }

        if now != was { Log.write("held: \(G13Keys.names(now))") }

        DispatchQueue.main.async {
            let live = Live.shared
            if live.held != now { live.held = now }
            if live.stickX != x { live.stickX = x }
            if live.stickY != y { live.stickY = y }
        }
    }

    @objc private func wake() {
        Log.write("second launch, wants settings")
        openSettings()
    }

    @objc private func openSettings() {
        // saving runs the profile on screen so you can try it right there
        settings.show(file: file, running: running, bank: bank) { [weak self] f, editing in
            guard let self else { return }
            let p = f.find(editing) ?? f.active()
            let next = p.name
            // a different profile starts on M1, the same one keeps its bank
            self.engine.apply(f, p)
            self.bank = self.engine.bank
            Live.shared.bank = self.bank
            self.file = f
            self.lcdShow = f.lcdMode
            self.running = next
            Live.shared.profile = self.running
            self.applyLights()
            self.refreshLcd(true)
            Log.write("settings saved, running '\(self.running)'")
        }
    }

    @objc private func toggleStart() {
        AutoStart.set(!AutoStart.enabled)
    }

    @objc private func showAbout() {
        NSApp.activate(ignoringOtherApps: true)
        let a = NSAlert()
        a.messageText = "NG13"
        a.informativeText = "Version \(App.version)\n\nRuns a Logitech G13 without Logitech software.\n" +
            "M1 / M2 / M3 switch banks, each with its own keys and backlight.\n\n" +
            "Config: \(ConfigStore.file.path)\nLog: \(Log.file.path)"
        a.addButton(withTitle: "OK")
        a.runModal()
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }

    private func notify(_ title: String, _ text: String) {
        let center = UNUserNotificationCenter.current()
        center.requestAuthorization(options: [.alert]) { ok, _ in
            guard ok else { return }
            let c = UNMutableNotificationContent()
            c.title = title
            c.body = text
            center.add(UNNotificationRequest(identifier: UUID().uuidString, content: c, trigger: nil))
        }
    }

    static var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
    }

    // little G13, drawn on the same 32 grid as the windows tray icon. template image so
    // the menu bar colours it, holes for the screen keys and stick
    static func glyph(live: Bool) -> NSImage {
        let img = NSImage(size: NSSize(width: 18, height: 18), flipped: true) { _ in
            let k = 18.0 / 32.0
            let t = NSAffineTransform()
            t.scale(by: k)
            t.concat()

            NSColor.black.setFill()
            NSBezierPath(roundedRect: NSRect(x: 2, y: 3, width: 28, height: 20), xRadius: 4, yRadius: 4).fill()
            NSBezierPath(ovalIn: NSRect(x: 7, y: 17, width: 20, height: 13)).fill()

            NSGraphicsContext.current?.compositingOperation = .destinationOut
            NSBezierPath(rect: NSRect(x: 9, y: 5, width: 14, height: 5)).fill()

            // three rows of keys
            for row in 0..<3 {
                for col in 0..<5 {
                    NSBezierPath(rect: NSRect(x: 5 + col * 5, y: 12 + row * 4, width: 3, height: 2)).fill()
                }
            }

            // stick
            NSBezierPath(ovalIn: NSRect(x: 21, y: 24, width: 5, height: 5)).fill()

            // faded when theres no g13. done last so the overlaps dont stack up darker
            if !live {
                NSGraphicsContext.current?.compositingOperation = .destinationIn
                NSColor.black.withAlphaComponent(0.3).setFill()
                NSRect(x: 0, y: 0, width: 32, height: 32).fill()
            }
            return true
        }
        img.isTemplate = true
        return img
    }
}
