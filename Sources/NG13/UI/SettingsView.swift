import AppKit
import SwiftUI
import UniformTypeIdentifiers

// edits go into a copy of the config. Save writes it and hands it to the app, Close
// without saving throws it away
final class SettingsModel: ObservableObject {
    @Published var file: ConfigFile
    @Published var saved: ConfigFile
    @Published var editing: String
    @Published var bank: Int
    @Published var autoStart: Bool
    @Published var nameDraft: String
    @Published var savedAt = ""

    var onSave: ((ConfigFile, String) -> Void)?

    init(file: ConfigFile, editing: String, bank: Int) {
        self.file = file
        saved = file
        self.editing = editing
        self.bank = bank
        autoStart = AutoStart.enabled
        nameDraft = editing
    }

    private var index: Int {
        file.profiles.firstIndex { $0.name.caseInsensitiveCompare(editing) == .orderedSame } ?? 0
    }

    var profile: Profile {
        get { file.profiles[index] }
        set { file.profiles[index] = newValue }
    }

    var dirty: Bool { file != saved || autoStart != AutoStart.enabled || nameDraft != profile.name }

    var isDefault: Bool { file.activeProfile.caseInsensitiveCompare(editing) == .orderedSame }

    // rename if its free, put the old name back if not
    func commitName() {
        let name = nameDraft.trimmingCharacters(in: .whitespaces)
        let p = profile
        if name == p.name {
            nameDraft = name
            return
        }

        if name.isEmpty || (file.find(name) != nil && name.caseInsensitiveCompare(p.name) != .orderedSame) {
            nameDraft = p.name
            return
        }

        if isDefault { file.activeProfile = name }
        profile.name = name
        editing = name
        nameDraft = name
    }

    func pick(_ name: String) {
        commitName()
        guard file.find(name) != nil else { return }
        editing = name
        nameDraft = profile.name
    }

    private func unique(_ stem: String) -> String {
        if file.find(stem) == nil { return stem }
        var n = 2
        while file.find("\(stem) \(n)") != nil { n += 1 }
        return "\(stem) \(n)"
    }

    func newProfile() {
        commitName()
        let p = Profile.create(unique("Profile"))
        file.profiles.append(p)
        pick(p.name)
    }

    func copyProfile() {
        commitName()
        var p = profile
        p.name = unique("\(p.name) copy")
        // two profiles fighting over one app, first one would always win
        p.exePath = ""
        file.profiles.append(p)
        pick(p.name)
    }

    func deleteProfile() {
        guard file.profiles.count > 1 else { return }
        file.profiles.remove(at: index)
        if file.find(file.activeProfile) == nil { file.activeProfile = file.profiles[0].name }
        editing = file.profiles[0].name
        nameDraft = editing
    }

    func makeDefault() {
        commitName()
        file.activeProfile = profile.name
    }

    // back to what was last saved
    func revert() {
        file = saved
        autoStart = AutoStart.enabled
        if file.find(editing) == nil { editing = file.active().name }
        nameDraft = profile.name
        savedAt = ""
    }

    func save() {
        commitName()
        // keys switched to keystroke and never given one dont need to be in the file
        for p in file.profiles.indices {
            for b in file.profiles[p].banks.indices {
                file.profiles[p].banks[b].keys = file.profiles[p].banks[b].keys.filter { !$0.value.isEmpty }
            }
        }
        file.normalize()
        if autoStart != AutoStart.enabled { AutoStart.set(autoStart) }
        autoStart = AutoStart.enabled

        do {
            try ConfigStore.save(file)
        } catch {
            Log.error("config save", error)
            savedAt = "save failed: \(error.localizedDescription)"
            return
        }

        saved = file
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss"
        savedAt = "saved \(f.string(from: Date()))"
        onSave?(file, editing)
    }
}

// one window at a time. a second Settings… just brings it forward
final class SettingsWindow: NSObject, NSWindowDelegate {
    private var window: NSWindow?
    var onClose: (() -> Void)?

    var isOpen: Bool { window != nil }

    var isKey: Bool { window?.isKeyWindow ?? false }

    func show(file: ConfigFile, running: String, bank: Int, onSave: @escaping (ConfigFile, String) -> Void) {
        NSApp.activate(ignoringOtherApps: true)

        if let w = window {
            w.makeKeyAndOrderFront(nil)
            return
        }

        let model = SettingsModel(file: file, editing: running, bank: bank)
        model.onSave = onSave

        // let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 980, height: 660),
        //                  styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
        let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: Shell.width, height: Shell.height),
                         styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
        w.title = "NG13"
        // dark always, the stock controls follow
        w.appearance = NSAppearance(named: .darkAqua)
        w.titlebarAppearsTransparent = true
        w.backgroundColor = NSColor(srgbRed: 0x0D / 255, green: 0x0F / 255, blue: 0x13 / 255, alpha: 1)
        w.isReleasedWhenClosed = false
        w.delegate = self
        // w.contentView = NSHostingView(rootView: SettingsView(model: model) { [weak w] in w?.close() })
        w.contentView = NSHostingView(rootView: Shell(model: model))
        w.center()
        w.makeKeyAndOrderFront(nil)
        window = w
        Log.write("settings open")
    }

    func windowWillClose(_ note: Notification) {
        window = nil
        Log.write("settings closed")
        onClose?()
    }
}

// old sidebar shell and pages, before the dark redesign
/*
struct PageTitle: View {
    let title: String
    var right = ""

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(.title2.bold())
            Spacer()
            Text(right).font(.callout).foregroundStyle(.secondary)
        }
        .padding(.horizontal, 18)
        .padding(.top, 14)
        .frame(width: 828)
    }
}

// same shell as windows: nav rail on the left, one page at a time, live strip and
// save / close under both
struct SettingsView: View {
    @ObservedObject var model: SettingsModel
    @ObservedObject var live = Live.shared
    var close: () -> Void

    @State private var page = 0

    private let pages = ["Keys", "Stick", "Profiles", "System"]

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                List(selection: Binding(get: { page }, set: { page = $0 ?? page })) {
                    Section("NG13") {
                        ForEach(Array(pages.enumerated()), id: \.offset) { i, name in
                            Text(name).tag(i)
                        }
                    }
                }
                .listStyle(.sidebar)
                .frame(width: 152)

                Divider()

                Group {
                    switch page {
                    case 0: BoardView(model: model)
                    case 1: StickPage(model: model)
                    case 2: ProfilesPage(model: model)
                    default: SystemPage(model: model)
                    }
                }
                .frame(width: 828, alignment: .topLeading)
                .frame(maxHeight: .infinity, alignment: .top)
            }

            Divider()
            strip
            Divider()

            HStack(spacing: 8) {
                Text(ConfigStore.file.path)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .textSelection(.enabled)
                Spacer()
                Button("Close") { close() }
                    .controlSize(.large)
                Button("Save") { model.save() }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
            }
            .padding(.horizontal, 14)
            .frame(height: 44)
        }
        .frame(width: 980, height: 660)
        // M1-M3 on the board flips the page too, when its the profile on screen
        .onChange(of: live.bank) { b in
            if live.profile.caseInsensitiveCompare(model.editing) == .orderedSame { model.bank = b }
        }
    }

    private var strip: some View {
        HStack(spacing: 10) {
            Circle()
                .fill(live.connected ? Color.green : Color.secondary.opacity(0.5))
                .frame(width: 7, height: 7)
            Text(live.connected ? "G13 · \(live.profile) · M\(live.bank + 1)" : "G13 not found")
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(.secondary)
            Text(live.connected ? G13Keys.names(live.held) : "")
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .foregroundColor(.accentColor)
            Spacer()
            Text(model.dirty ? "not saved yet" : model.savedAt)
                .font(.caption).italic()
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 14)
        .frame(height: 30)
    }
}

struct StickPage: View {
    @ObservedObject var model: SettingsModel
    @ObservedObject var live = Live.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PageTitle(title: "Stick", right: "profile: \(model.profile.name)")

            Form {
                Section {
                    Picker("Stick does", selection: $model.profile.stick.mode) {
                        Text("Off").tag(StickMode.off)
                        Text("Mouse").tag(StickMode.mouse)
                        Text("Keys (WASD style)").tag(StickMode.keys)
                    }
                    LabeledContent("Deadzone") {
                        HStack {
                            NumberField(value: $model.profile.stick.deadzone, range: 5...90)
                            Text("%").foregroundStyle(.secondary)
                        }
                    }
                    LabeledContent("Mouse speed") {
                        HStack {
                            NumberField(value: $model.profile.stick.mouseSpeed, range: 100...5000, step: 50)
                            Text("pt/s at full push, mouse mode only").foregroundStyle(.secondary)
                        }
                    }
                    Toggle("Invert up / down", isOn: $model.profile.stick.invertY)
                } footer: {
                    Text("what up / down / left / right send is on the Keys page, per bank")
                        .font(.callout).foregroundStyle(.secondary)
                }

                Section {
                    LabeledContent("Centre  (\(model.file.centerX), \(model.file.centerY))") {
                        Button("Set centre") {
                            model.file.centerX = min(max(live.stickX, 1), 254)
                            model.file.centerY = min(max(live.stickY, 1), 254)
                        }
                        .disabled(!live.connected)
                    }
                } header: {
                    HStack {
                        Text("Calibration")
                        Spacer()
                        Text(live.connected ? String(format: "x %3d  y %3d", live.stickX, live.stickY) : "")
                            .font(.system(size: 11, design: .monospaced))
                    }
                } footer: {
                    Text("let go of the stick, then click").font(.callout).foregroundStyle(.secondary)
                }
            }
            .formStyle(.grouped)
        }
    }
}

struct ProfilesPage: View {
    @ObservedObject var model: SettingsModel
    @State private var confirmDelete = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PageTitle(title: "Profiles", right: "picks itself off the app in front")

            VStack(alignment: .leading, spacing: 10) {
                List(selection: Binding(get: { model.editing }, set: { if let n = $0 { model.pick(n) } })) {
                    ForEach(model.file.profiles, id: \.name) { p in
                        HStack {
                            Text(p.name)
                            Spacer()
                            Text(model.file.activeProfile.caseInsensitiveCompare(p.name) == .orderedSame ? "default" : p.appName)
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(.secondary)
                        }
                        .tag(p.name)
                    }
                }
                .listStyle(.bordered(alternatesRowBackgrounds: true))
                .frame(height: 150)

                HStack {
                    Button("New") { model.newProfile() }
                    Button("Copy") { model.copyProfile() }
                    Button("Delete") { confirmDelete = true }
                        .disabled(model.file.profiles.count <= 1)
                    Spacer()
                    Button("Make default") { model.makeDefault() }
                        .disabled(model.isDefault)
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 12)

            Form {
                Section {
                    TextField("Name", text: $model.nameDraft)
                        .onSubmit { model.commitName() }
                    LabeledContent("App") {
                        HStack {
                            Text(model.profile.appName.isEmpty ? "none" : model.profile.appName)
                                .foregroundStyle(model.profile.appName.isEmpty ? .secondary : .primary)
                                .help(model.profile.exePath)
                            Button("Choose…") { chooseApp() }
                            Button("Clear") { model.profile.exePath = "" }
                                .disabled(model.profile.exePath.isEmpty)
                        }
                    }
                } header: {
                    HStack {
                        Text("This profile")
                        Spacer()
                        if model.isDefault {
                            Text("DEFAULT").font(.caption.bold()).foregroundColor(.accentColor)
                        }
                    }
                } footer: {
                    Text("switches to this profile while that app is in front. none = only as the default")
                        .font(.callout).foregroundStyle(.secondary)
                }
            }
            .formStyle(.grouped)
        }
        .alert("Delete the '\(model.profile.name)' profile?", isPresented: $confirmDelete) {
            Button("Delete", role: .destructive) { model.deleteProfile() }
            Button("Cancel", role: .cancel) {}
        }
    }

    private func chooseApp() {
        let panel = NSOpenPanel()
        panel.title = "Pick the app"
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.canChooseDirectories = false
        panel.treatsFilePackagesAsDirectories = false
        if panel.runModal() == .OK, let url = panel.url {
            model.profile.exePath = url.path
        }
    }
}

struct SystemPage: View {
    @ObservedObject var model: SettingsModel
    @State private var lgsUp = Lgs.running

    private let poll = Timer.publish(every: 2, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PageTitle(title: "System", right: "version \(App.version)")

            Form {
                Section("General") {
                    Toggle("Start at login", isOn: $model.autoStart)
                    Toggle(isOn: $model.file.lcdClock) {
                        Text("Clock on the LCD")
                        Text("off shows NG13 instead")
                    }
                }

                Section {
                    LabeledContent(lgsUp ? "Running" : "Not running") {
                        Button("Close it") {
                            Lgs.close()
                            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { lgsUp = Lgs.running }
                        }
                        .disabled(!lgsUp)
                    }
                    .foregroundColor(lgsUp ? .orange : nil)
                } header: {
                    Text("Logitech software")
                } footer: {
                    Text("it reads the G13 too, so keys fire twice while its up")
                        .font(.callout).foregroundStyle(.secondary)
                }

                Section("Files") {
                    LabeledContent {
                        Button("Open folder") {
                            try? FileManager.default.createDirectory(at: ConfigStore.dir, withIntermediateDirectories: true)
                            NSWorkspace.shared.open(ConfigStore.dir)
                        }
                    } label: {
                        Text("Config and log")
                        Text(ConfigStore.dir.path)
                    }
                }
            }
            .formStyle(.grouped)
        }
        .onReceive(poll) { _ in lgsUp = Lgs.running }
    }
}
*/
