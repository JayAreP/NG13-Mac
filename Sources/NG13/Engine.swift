import Foundation

// owns what the keys do. keys are handled right on the hid thread as reports land,
// the stick gets its own thread because mouse mode has to keep moving while the stick
// sits still (no report comes in while nothing changes)
final class Engine {
    private let gate = NSLock()

    // stops on key up / stops on the next press / play-once macros still going
    private var held: [Int: Active] = [:]
    private var latched: [Int: Active] = [:]
    private var oneShots: [Int: Runner] = [:]

    private var file: ConfigFile
    private var profile: Profile
    private var bankNow = 0
    private var isMuted = false
    private var isConnected = false
    private var stopped = false
    private var pressed: UInt64 = 0
    private var x = 128
    private var y = 128

    // stick directions as virtual keys 40-43, stick thread only
    private var dirOn = [false, false, false, false]
    private var dirResync = false
    private let wake = DispatchSemaphore(value: 0)
    private var stickThread: Thread?

    // hid thread, after an M key flips the bank
    var onBank: ((Int) -> Void)?

    init(file: ConfigFile, profile: Profile) {
        self.file = file
        self.profile = profile
        x = file.centerX
        y = file.centerY
    }

    var bank: Int {
        gate.lock()
        defer { gate.unlock() }
        return bankNow
    }

    // one of our windows in front. keys still light up there, nothing gets sent, and
    // anything already going (a toggled macro say) gets stopped
    var muted: Bool {
        get { gate.lock(); defer { gate.unlock() }; return isMuted }
        set {
            gate.lock()
            if newValue != isMuted {
                isMuted = newValue
                if newValue {
                    releaseHeld()
                    dirResync = true
                }
            }
            gate.unlock()
            wake.signal()
        }
    }

    var connected: Bool {
        get { gate.lock(); defer { gate.unlock() }; return isConnected }
        set {
            gate.lock()
            isConnected = newValue
            if !newValue {
                releaseHeld()
                dirResync = true
                pressed = 0
                x = file.centerX
                y = file.centerY
            }
            gate.unlock()
            wake.signal()
        }
    }

    func start() {
        let t = Thread { [unowned self] in self.stickLoop() }
        t.name = "g13-stick"
        t.qualityOfService = .userInteractive
        stickThread = t
        t.start()
    }

    // stick directions for the display. worked out off the stick, not dirOn, since
    // thats only kept up in keys mode and settings mutes us the moment its in front
    func stickDirs() -> UInt64 {
        gate.lock()
        let s = profile.stick
        let (nx, ny) = Engine.normalized(x, y, Double(file.centerX), Double(file.centerY), s.invertY)
        gate.unlock()

        let dz = Double(s.deadzone) / 100
        var m: UInt64 = 0
        if ny < -dz { m |= 1 << UInt64(G13Keys.stickUp) }
        if ny > dz { m |= 1 << UInt64(G13Keys.stickDown) }
        if nx < -dz { m |= 1 << UInt64(G13Keys.stickLeft) }
        if nx > dz { m |= 1 << UInt64(G13Keys.stickRight) }
        return m
    }

    // swap config. a new profile starts on M1, the same one keeps its bank
    func apply(_ f: ConfigFile, _ p: Profile) {
        gate.lock()
        releaseHeld()
        let same = p.name.caseInsensitiveCompare(profile.name) == .orderedSame
        file = f
        profile = p
        if !same { bankNow = 0 }
        dirResync = true
        gate.unlock()
        wake.signal()
    }

    func report(_ r: [UInt8]) {
        let bits = G13Keys.bits(r) & G13Keys.live

        gate.lock()
        let was = pressed
        pressed = bits
        x = Int(r[1])
        y = Int(r[2])
        gate.unlock()
        wake.signal()

        let down = bits & ~was
        let up = was & ~bits
        if down | up == 0 { return }

        for bit in 0..<40 {
            let m = UInt64(1) << UInt64(bit)
            if down & m != 0 {
                press(bit)
            } else if up & m != 0 {
                release(bit)
            }
        }
    }

    // app side G13 functions, lcd and light. banks the engine does itself
    var onAction: ((DeviceAction) -> Void)?

    private func press(_ bit: Int) {
        if bit >= G13Keys.m1 && bit <= G13Keys.m3 {
            setBank(bit - G13Keys.m1)
            return
        }

        // a G13 function runs after the gate is let go, setBank takes it again
        var act: DeviceAction?
        gate.lock()
        pressLocked(bit, &act)
        gate.unlock()
        if let act { device(act) }
    }

    private func device(_ a: DeviceAction) {
        switch a {
        case .bankNext: setBank((bank + 1) % 3)
        case .bankPrev: setBank((bank + 2) % 3)
        case .bank1: setBank(0)
        case .bank2: setBank(1)
        case .bank3: setBank(2)
        default: onAction?(a)
        }
    }

    // caller holds gate
    private func pressLocked(_ bit: Int, _ act: inout DeviceAction?) {
        // second press on a toggle just turns it off
        if let l = latched.removeValue(forKey: bit) {
            l.stop()
            return
        }

        // if isMuted { return }
        // guard let id = G13Keys.id(bit), let b = profile.banks[bankNow].keys[id], !b.isEmpty else { return }
        // ^ G13 functions dont type anything, so they work with settings in front too
        guard let id = G13Keys.id(bit), let b = profile.banks[bankNow].keys[id], !b.isEmpty else { return }
        if b.kind == .device {
            act = b.action
            return
        }
        if isMuted { return }

        // what goes in held is what the release stops, so it matches whatever went
        // down even if the bank flips in between
        if b.kind == .macro {
            switch b.macroMode {
            case .whileHeld:
                held[bit] = Runner.macro(b, loop: true)
            case .toggle:
                latched[bit] = Runner.macro(b, loop: true)
            case .once:
                // mashing the key doesnt stack copies of the same macro
                if let r = oneShots[bit], !r.done { return }
                oneShots[bit] = Runner.macro(b, loop: false)
            }
            return
        }

        switch b.mode {
        case .tap:
            Output.send(b, true)
            Output.send(b, false)
        case .repeat:
            held[bit] = Runner.repeating(b)
        case .toggle:
            Output.send(b, true)
            latched[bit] = HeldKey(b)
        case .hold:
            Output.send(b, true)
            held[bit] = HeldKey(b)
        }
    }

    private func release(_ bit: Int) {
        gate.lock()
        let a = held.removeValue(forKey: bit)
        gate.unlock()
        a?.stop()
    }

    // caller holds gate
    private func releaseHeld() {
        for a in held.values { a.stop() }
        for a in latched.values { a.stop() }
        for r in oneShots.values { r.stop() }
        held.removeAll()
        latched.removeAll()
        oneShots.removeAll()
    }

    private func setBank(_ b: Int) {
        gate.lock()
        releaseHeld()
        bankNow = b
        // a direction held across the switch gets pressed again on the new bank
        dirResync = true
        let name = profile.name
        gate.unlock()
        wake.signal()

        Log.write("bank M\(b + 1) on '\(name)'")
        onBank?(b)
    }

    func stop() {
        gate.lock()
        stopped = true
        releaseHeld()
        gate.unlock()
        wake.signal()
        Log.write("engine stopped")
    }

    // -1..1 each way off the calibrated rest point. y down is positive
    private static func normalized(_ rx: Int, _ ry: Int, _ cx: Double, _ cy: Double, _ invert: Bool) -> (Double, Double) {
        let fx = Double(rx), fy = Double(ry)
        let nx = fx < cx ? (fx - cx) / cx : (fx - cx) / (255 - cx)
        var ny = fy < cy ? (fy - cy) / cy : (fy - cy) / (255 - cy)
        if invert { ny = -ny }
        return (min(max(nx, -1), 1), min(max(ny, -1), 1))
    }

    // round deadzone, then rescaled so the edge of it is 0 and full throw is 1
    private static func radial(_ x: Double, _ y: Double, _ dz: Double) -> (Double, Double) {
        let mag = (x * x + y * y).squareRoot()
        if mag <= dz { return (0, 0) }
        let k = (min(mag, 1) - dz) / (1 - dz) / mag
        return (x * k, y * k)
    }

    private func stickLoop() {
        var mode = StickMode.off
        var last = 0.0, accX = 0.0, accY = 0.0
        var wasMoving = false

        while true {
            gate.lock()
            if stopped {
                gate.unlock()
                break
            }
            let s = profile.stick
            let want: StickMode = !isConnected || isMuted || s.mode == .xbox ? .off : s.mode
            let (nx, ny) = Engine.normalized(x, y, Double(file.centerX), Double(file.centerY), s.invertY)
            gate.unlock()

            if want != mode {
                leaveMode(mode)
                mode = want
            }

            var moving = false
            switch mode {
            case .keys:
                stickKeys(nx, ny, Double(s.deadzone) / 100)

            case .mouse:
                let (mx, my) = Engine.radial(nx, ny, Double(s.deadzone) / 100)
                if mx == 0 && my == 0 { break }

                let now = ProcessInfo.processInfo.systemUptime
                if !wasMoving { last = now }

                // a little curve so small pushes are fine control
                let mag = (mx * mx + my * my).squareRoot()
                let px = Double(s.mouseSpeed) * pow(mag, 1.6) * min(now - last, 0.05)
                last = now

                accX += mx / mag * px
                accY += my / mag * px
                let ix = Int(accX), iy = Int(accY)
                accX -= Double(ix)
                accY -= Double(iy)
                Output.move(ix, iy)
                moving = true

            default:
                break
            }

            if !moving {
                accX = 0
                accY = 0
            }
            wasMoving = moving

            if moving {
                _ = wake.wait(timeout: .now() + .milliseconds(8))
            } else {
                wake.wait()
            }
        }

        leaveMode(mode)
    }

    private func leaveMode(_ mode: StickMode) {
        if mode == .keys {
            for i in 0..<4 { setDir(i, false) }
        }
    }

    // per axis deadzone here, a round one makes diagonals too easy to hit by accident
    private func stickKeys(_ nx: Double, _ ny: Double, _ dz: Double) {
        // bank or profile just changed and releaseHeld let go of everything. forget
        // what we thought was down so whatevers still pushed goes again on the new bank
        gate.lock()
        let resync = dirResync
        dirResync = false
        gate.unlock()
        if resync { dirOn = [false, false, false, false] }

        setDir(0, ny < -dz)
        setDir(1, ny > dz)
        setDir(2, nx < -dz)
        setDir(3, nx > dz)
    }

    // the directions go through press/release like a real key, so repeat, toggle and
    // macros all work on the stick too
    private func setDir(_ dir: Int, _ on: Bool) {
        if dirOn[dir] == on { return }
        dirOn[dir] = on

        let bit = G13Keys.stickUp + dir
        if on {
            press(bit)
        } else {
            release(bit)
        }
    }
}
