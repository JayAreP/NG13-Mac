import AppKit
import SwiftUI
import UniformTypeIdentifiers

// the settings window, laid out like the canvas mockup: header, icon rail, the page,
// the G13 on the right, live strip and save along the bottom
struct Shell: View {
    static let width: CGFloat = 1280
    static let height: CGFloat = 820

    @ObservedObject var model: SettingsModel
    @ObservedObject var live = Live.shared

    @State private var page = 0
    @State private var selected = "G1"
    @State private var keysOk = Output.allowed

    private let poll = Timer.publish(every: 2, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(spacing: 0) {
            header
            Rectangle().fill(Theme.line).frame(height: 1)

            HStack(spacing: 0) {
                rail
                Rectangle().fill(Theme.line).frame(width: 1)

                Group {
                    switch page {
                    case 0: KeyEditor(model: model, keyId: selected)
                    case 1: StickPage(model: model)
                    case 2: ProfilesPage(model: model)
                    case 3: SystemPage(model: model, keysOk: keysOk)
                    default: AboutPage()
                    }
                }
                .frame(width: 520, alignment: .topLeading)
                .frame(maxHeight: .infinity, alignment: .top)

                Rectangle().fill(Theme.line).frame(width: 1)

                StageView(model: model, selected: page == 0 ? selected : "") { id in
                    selected = id
                    page = 0
                }
                .padding(14)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(RadialGradient(colors: [Theme.hex(0x1A1E25), Theme.bg], center: .center, startRadius: 0, endRadius: 520))
            }

            Rectangle().fill(Theme.line).frame(height: 1)
            footer
        }
        .frame(width: Shell.width, height: Shell.height)
        .background(Theme.bg)
        // M1-M3 on the G13 flips the bank here too, when its the profile on screen
        .onChange(of: live.bank) { b in
            if live.profile.caseInsensitiveCompare(model.editing) == .orderedSame { model.bank = b }
        }
        .onReceive(poll) { _ in keysOk = Output.allowed }
    }

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 5) {
                Text("G13 GAMEBOARD").font(.system(size: 16, weight: .bold)).tracking(0.6).foregroundColor(Theme.text)
                Text("NG13 · BANK M\(model.bank + 1)").font(.system(size: 11, weight: .semibold)).tracking(2).foregroundColor(Theme.dim)
            }
            .frame(width: 300, alignment: .leading)

            Spacer()

            Menu {
                ForEach(model.file.profiles, id: \.name) { p in
                    Button(p.name) { model.pick(p.name) }
                }
                Divider()
                Button("New profile") { model.newProfile() }
                Button("Manage profiles…") { page = 2 }
            } label: {
                HStack {
                    Text(model.profile.name.uppercased()).font(.system(size: 13, weight: .semibold)).tracking(2)
                    Spacer()
                    Image(systemName: "chevron.down").font(.system(size: 11, weight: .bold))
                }
                .foregroundColor(Theme.text)
                .padding(.horizontal, 22)
                .frame(width: 380, height: 44)
                .background(Capsule().fill(Theme.hex(0x12151A)))
                .overlay(Capsule().strokeBorder(Theme.hex(0x2F343D), lineWidth: 1))
                .contentShape(Capsule())
            }
            // .menuStyle(.borderlessButton)
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            .fixedSize()

            Spacer()

            HStack(spacing: 12) {
                Text(live.connected ? "Connected" : "G13 not found")
                    .font(.system(size: 13))
                    .foregroundColor(live.connected ? Theme.good : Theme.dim)
                if keysOk {
                    Text("Keys allowed")
                        .font(.system(size: 12)).foregroundColor(Theme.soft)
                        .padding(.horizontal, 12).frame(height: 30)
                        .background(Capsule().fill(Theme.tile))
                } else {
                    Button { allowKeys() } label: {
                        Text("Allow keys…")
                            .font(.system(size: 12, weight: .semibold)).foregroundColor(Color.black.opacity(0.85))
                            .padding(.horizontal, 12).frame(height: 30)
                            .background(Capsule().fill(Theme.warn))
                    }
                    .buttonStyle(.plain)
                    .help("macOS has to allow NG13 to send keys (Accessibility)")
                }
            }
            .frame(width: 300, alignment: .trailing)
        }
        .padding(.horizontal, 26)
        .frame(height: 76)
    }

    private var rail: some View {
        VStack(spacing: 0) {
            railItem(0, "keyboard", "KEYS")
            railItem(1, "circle.circle", "STICK")
            railItem(2, "square.stack.3d.up", "PROFILES")
            railItem(3, "gearshape", "SYSTEM")
            Spacer()
            railItem(4, "info.circle", "ABOUT")
        }
        .padding(.vertical, 8)
        .frame(width: 96)
        .background(Theme.rail)
    }

    private func railItem(_ i: Int, _ icon: String, _ title: String) -> some View {
        Button { page = i } label: {
            VStack(spacing: 7) {
                Image(systemName: icon).font(.system(size: 21, weight: .light))
                Text(title).font(.system(size: 9.5, weight: .semibold)).tracking(1.4)
            }
            .foregroundColor(page == i ? Theme.text : Theme.dim)
            .frame(maxWidth: .infinity)
            .frame(height: 74)
            .overlay(alignment: .leading) {
                Rectangle().fill(page == i ? Theme.accent : Color.clear).frame(width: 3)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var footer: some View {
        HStack(spacing: 20) {
            HStack(spacing: 6) {
                Circle().fill(live.connected ? Theme.good : Theme.dim).frame(width: 7, height: 7)
                Text("G13").foregroundColor(live.connected ? Theme.good : Theme.dim)
            }
            stat("Profile", live.profile)
            stat("Bank", "M\(live.bank + 1)")
            stat("Stick", live.connected ? "\(live.stickX), \(live.stickY)" : "–")
            stat("Held", live.connected ? G13Keys.names(live.held) : "")
            Spacer()
            Text(model.dirty ? "not saved yet" : model.savedAt)
                .font(.system(size: 12)).italic().foregroundColor(Theme.dim)
            FlatButton(title: "Revert") { model.revert() }
                .disabled(!model.dirty)
                .opacity(model.dirty ? 1 : 0.5)
            FlatButton(title: "Save", prominent: true) { model.save() }
        }
        .font(.system(size: 13))
        .foregroundColor(Theme.soft)
        .padding(.horizontal, 26)
        .frame(height: 56)
        .background(Theme.rail)
    }

    private func stat(_ k: String, _ v: String) -> some View {
        HStack(spacing: 5) {
            Text(k).foregroundColor(Theme.dim)
            Text(v).fontWeight(.semibold).foregroundColor(Theme.text).lineLimit(1)
        }
    }

    private func allowKeys() {
        if Output.ask() { keysOk = true; return }
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }
}

// page title + scrolling body, same padding on every page
struct Page<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text(title).font(.system(size: 24, weight: .semibold)).foregroundColor(Theme.text)
                content
            }
            .padding(.horizontal, 30)
            .padding(.vertical, 26)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

struct StickPage: View {
    @ObservedObject var model: SettingsModel
    @ObservedObject var live = Live.shared

    var body: some View {
        Page(title: "Stick") {
            Card {
                Theme.label("Stick does")
                HStack(spacing: 8) {
                    Chip(title: "Off", on: model.profile.stick.mode == .off) { model.profile.stick.mode = .off }
                    Chip(title: "Mouse", on: model.profile.stick.mode == .mouse) { model.profile.stick.mode = .mouse }
                    Chip(title: "Keys", on: model.profile.stick.mode == .keys) { model.profile.stick.mode = .keys }
                }
                Text(note).font(.system(size: 12)).foregroundColor(Theme.dim)

                slider("Deadzone", value: $model.profile.stick.deadzone, range: 5...90, step: 1, unit: "%")
                slider("Mouse speed", value: $model.profile.stick.mouseSpeed, range: 100...5000, step: 50, unit: " pt/s")
                    .opacity(model.profile.stick.mode == .mouse ? 1 : 0.5)
                SwitchRow(title: "Invert up / down", on: $model.profile.stick.invertY)
            }

            Card {
                HStack {
                    Theme.label("Calibration")
                    Spacer()
                    Text(live.connected ? "x \(live.stickX)  y \(live.stickY)" : "G13 not found")
                        .font(.system(size: 12, design: .monospaced)).foregroundColor(Theme.soft)
                }
                HStack {
                    Text("Centre  \(model.file.centerX), \(model.file.centerY)").foregroundColor(Theme.text)
                    Spacer()
                    FlatButton(title: "Set centre") {
                        model.file.centerX = min(max(live.stickX, 1), 254)
                        model.file.centerY = min(max(live.stickY, 1), 254)
                    }
                    .disabled(!live.connected)
                    .opacity(live.connected ? 1 : 0.5)
                }
                .font(.system(size: 14))
                Text("Let go of the stick, then click.").font(.system(size: 12)).foregroundColor(Theme.dim)
            }
        }
    }

    private var note: String {
        switch model.profile.stick.mode {
        case .keys: return "Up, down, left and right press keys. Click the arrows round the stick on the right to set them."
        case .mouse: return "The stick moves the pointer. Directions are ignored."
        default: return "The stick does nothing."
        }
    }

    private func slider(_ title: String, value: Binding<Int>, range: ClosedRange<Int>, step: Int, unit: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title).foregroundColor(Theme.text)
                Spacer()
                Text("\(value.wrappedValue)\(unit)").font(.system(size: 13, weight: .semibold)).foregroundColor(Theme.text)
            }
            .font(.system(size: 14))
            Slider(value: Binding(get: { Double(value.wrappedValue) }, set: { value.wrappedValue = Int($0) }),
                   in: Double(range.lowerBound)...Double(range.upperBound), step: Double(step))
                .tint(Theme.accent)
        }
    }
}

struct ProfilesPage: View {
    @ObservedObject var model: SettingsModel
    @State private var confirmDelete = false

    var body: some View {
        Page(title: "Profiles") {
            VStack(spacing: 8) {
                ForEach(model.file.profiles, id: \.name) { p in
                    let on = p.name.caseInsensitiveCompare(model.editing) == .orderedSame
                    let isDefault = model.file.activeProfile.caseInsensitiveCompare(p.name) == .orderedSame
                    Button { model.pick(p.name) } label: {
                        HStack {
                            Text(p.name).font(.system(size: 14, weight: on ? .semibold : .regular)).foregroundColor(Theme.text)
                            Spacer()
                            Text(isDefault ? "DEFAULT" : p.appName)
                                .font(.system(size: 11, weight: isDefault ? .bold : .regular))
                                .tracking(isDefault ? 1.4 : 0)
                                .foregroundColor(isDefault ? Theme.accent : Theme.dim)
                        }
                        .padding(.horizontal, 14)
                        .frame(height: 44)
                        .background(RoundedRectangle(cornerRadius: 4).fill(on ? Theme.accent.opacity(0.12) : Theme.tile))
                        .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(on ? Theme.accent : Theme.edge, lineWidth: 1))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }

            HStack(spacing: 8) {
                FlatButton(title: "New") { model.newProfile() }
                FlatButton(title: "Copy") { model.copyProfile() }
                FlatButton(title: "Delete") { confirmDelete = true }
                    .disabled(model.file.profiles.count <= 1)
                    .opacity(model.file.profiles.count <= 1 ? 0.5 : 1)
                Spacer()
                FlatButton(title: "Make default") { model.makeDefault() }
                    .disabled(model.isDefault)
                    .opacity(model.isDefault ? 0.5 : 1)
            }

            Card {
                Theme.label("Name")
                DarkField(placeholder: "profile name", text: $model.nameDraft) { model.commitName() }

                Theme.label("Switches to it when this app is in front")
                HStack(spacing: 8) {
                    Text(model.profile.appName.isEmpty ? "No app, only used as the default" : model.profile.appName)
                        .font(.system(size: 14))
                        .foregroundColor(model.profile.appName.isEmpty ? Theme.dim : Theme.text)
                        .help(model.profile.exePath)
                    Spacer()
                    FlatButton(title: "Choose…") { chooseApp() }
                    FlatButton(title: "Clear") { model.profile.exePath = "" }
                        .disabled(model.profile.exePath.isEmpty)
                        .opacity(model.profile.exePath.isEmpty ? 0.5 : 1)
                }
            }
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
    let keysOk: Bool
    @State private var lgsUp = Lgs.running

    private let poll = Timer.publish(every: 2, on: .main, in: .common).autoconnect()

    static let lcdModes: [(LcdMode, String)] = [(.clock, "Clock"), (.logo, "NG13"), (.cpu, "CPU"), (.memory, "Memory"), (.system, "CPU + Mem")]

    private var lcdNote: String {
        switch model.file.lcdMode {
        case .clock: return "Profile and bank up top, the time underneath."
        case .logo: return "Profile and bank up top, NG13 underneath."
        case .cpu: return "How busy the processor is, all cores together. Updates every second."
        case .memory: return "Memory in use, the same idea as Activity Monitor's Memory Used."
        case .system: return "CPU and memory on two rows."
        case .fps: return "FPS is Windows only (RivaTuner). The Mac has no way to read another app's frame rate."
        }
    }

    var body: some View {
        Page(title: "System") {
            Card {
                SwitchRow(title: "Start at login", on: $model.autoStart)
                // SwitchRow(title: "Clock on the LCD", note: "Off shows NG13 instead", on: $model.file.lcdClock)
            }

            Card {
                Theme.label("LCD shows")
                HStack(spacing: 8) {
                    ForEach(SystemPage.lcdModes, id: \.0) { m, name in
                        Chip(title: name, on: model.file.lcdMode == m) { model.file.lcdMode = m }
                    }
                }
                Text(lcdNote).font(.system(size: 12)).foregroundColor(Theme.dim)
            }

            Card {
                Theme.label("Sending keys")
                HStack {
                    Text(keysOk ? "Allowed" : "Not allowed yet")
                        .font(.system(size: 14))
                        .foregroundColor(keysOk ? Theme.good : Theme.warn)
                    Spacer()
                    if !keysOk {
                        FlatButton(title: "Open Accessibility…") {
                            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
                        }
                    }
                }
                Text("macOS drops every key NG13 sends until it's switched on in Privacy & Security › Accessibility.")
                    .font(.system(size: 12)).foregroundColor(Theme.dim)
            }

            Card {
                Theme.label("Logitech software")
                HStack {
                    Text(lgsUp ? "Running" : "Not running")
                        .font(.system(size: 14))
                        .foregroundColor(lgsUp ? Theme.warn : Theme.text)
                    Spacer()
                    FlatButton(title: "Close it") {
                        Lgs.close()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { lgsUp = Lgs.running }
                    }
                    .disabled(!lgsUp)
                    .opacity(lgsUp ? 1 : 0.5)
                }
                Text("It reads the G13 too, so keys fire twice while it's up.")
                    .font(.system(size: 12)).foregroundColor(Theme.dim)
            }

            Card {
                Theme.label("Config and log")
                HStack {
                    Text(ConfigStore.dir.path)
                        .font(.system(size: 12, design: .monospaced)).foregroundColor(Theme.soft)
                        .lineLimit(1).truncationMode(.middle)
                        .textSelection(.enabled)
                    Spacer()
                    FlatButton(title: "Open folder") {
                        try? FileManager.default.createDirectory(at: ConfigStore.dir, withIntermediateDirectories: true)
                        NSWorkspace.shared.open(ConfigStore.dir)
                    }
                }
            }
        }
        .onReceive(poll) { _ in lgsUp = Lgs.running }
    }
}

struct AboutPage: View {
    var body: some View {
        Page(title: "About") {
            Card {
                Text("NG13").font(.system(size: 18, weight: .semibold)).foregroundColor(Theme.text)
                Text("Version \(App.version)").foregroundColor(Theme.soft)
                Text("Runs a Logitech G13 without Logitech software. M1, M2 and M3 switch banks, each with its own keys and backlight.")
                    .font(.system(size: 13)).foregroundColor(Theme.dim)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Card {
                Theme.label("Files")
                VStack(alignment: .leading, spacing: 6) {
                    Text(ConfigStore.file.path)
                    Text(Log.file.path)
                }
                .font(.system(size: 12, design: .monospaced))
                .foregroundColor(Theme.soft)
                .textSelection(.enabled)
            }
        }
    }
}
