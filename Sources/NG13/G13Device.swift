import Foundation
import IOKit.hid

// the G13 over IOHIDManager, no seize, no logitech anything. checked with the probe:
//   in  report 1, 8 bytes incl the id: id, stick x, stick y, 40 key bits
//   out report 3, 992 bytes: lcd frame
//   feature 5 = m-key leds, feature 7 = backlight rgb
// the report id is the first byte of every buffer, both ways
//
// the manager lives on its own thread's run loop so a busy ui never holds up a key.
// plug/unplug come in as matching/removal callbacks, no polling
final class G13Device {
    private static let vid = 0x046D
    private static let pid = 0xC21C
    private static let reportLen = 8

    // both called on the hid thread
    var onReport: (([UInt8]) -> Void)?
    var onChange: ((Bool) -> Void)?

    private let gate = NSLock()
    private var dev: IOHIDDevice?
    private var manager: IOHIDManager?
    private var runLoop: CFRunLoop?
    private let buf = UnsafeMutablePointer<UInt8>.allocate(capacity: 64)
    private var writeLogged = false
    private var gotReport = false

    var connected: Bool {
        gate.lock()
        defer { gate.unlock() }
        return dev != nil
    }

    func start() {
        let t = Thread { [unowned self] in self.run() }
        t.name = "g13-hid"
        t.qualityOfService = .userInteractive
        t.start()
    }

    func stop() {
        gate.lock()
        let m = manager, rl = runLoop
        dev = nil
        gate.unlock()

        if let m { IOHIDManagerClose(m, IOOptionBits(kIOHIDOptionsTypeNone)) }
        if let rl { CFRunLoopStop(rl) }
    }

    private func run() {
        let m = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        IOHIDManagerSetDeviceMatching(m, [kIOHIDVendorIDKey: G13Device.vid, kIOHIDProductIDKey: G13Device.pid] as CFDictionary)

        let me = Unmanaged.passUnretained(self).toOpaque()
        IOHIDManagerRegisterDeviceMatchingCallback(m, { ctx, _, _, d in
            Unmanaged<G13Device>.fromOpaque(ctx!).takeUnretainedValue().attach(d)
        }, me)
        IOHIDManagerRegisterDeviceRemovalCallback(m, { ctx, _, _, d in
            Unmanaged<G13Device>.fromOpaque(ctx!).takeUnretainedValue().detach(d)
        }, me)

        IOHIDManagerScheduleWithRunLoop(m, CFRunLoopGetCurrent(), CFRunLoopMode.defaultMode.rawValue)

        gate.lock()
        manager = m
        runLoop = CFRunLoopGetCurrent()
        gate.unlock()

        let access = IOHIDCheckAccess(kIOHIDRequestTypeListenEvent)
        Log.write("g13: input monitoring \(access == kIOHIDAccessTypeGranted ? "granted" : access == kIOHIDAccessTypeDenied ? "denied" : "unknown")")

        // never asked yet = no reports at all. this pops the system prompt once
        if access != kIOHIDAccessTypeGranted {
            let ok = IOHIDRequestAccess(kIOHIDRequestTypeListenEvent)
            Log.write("g13: asked for input monitoring, \(ok ? "granted" : "not yet")")
        }

        let r = IOHIDManagerOpen(m, IOOptionBits(kIOHIDOptionsTypeNone))
        if r != kIOReturnSuccess { Log.write("g13: manager open failed 0x\(String(UInt32(bitPattern: r), radix: 16))") }

        Log.write("g13: watching for 046D:C21C")
        CFRunLoopRun()
        Log.write("g13: hid thread done")
    }

    private func attach(_ d: IOHIDDevice) {
        gate.lock()
        // one g13 at a time, a second one gets ignored
        if dev != nil {
            gate.unlock()
            return
        }
        dev = d
        writeLogged = false
        gotReport = false
        gate.unlock()

        let me = Unmanaged.passUnretained(self).toOpaque()
        IOHIDDeviceRegisterInputReportCallback(d, buf, 64, { ctx, _, _, _, _, report, len in
            guard len == G13Device.reportLen, report[0] == 1 else { return }
            let me = Unmanaged<G13Device>.fromOpaque(ctx!).takeUnretainedValue()
            if !me.gotReport {
                me.gotReport = true
                Log.write("g13: first report in")
            }
            me.onReport?(Array(UnsafeBufferPointer(start: report, count: len)))
        }, me)

        let loc = (IOHIDDeviceGetProperty(d, kIOHIDLocationIDKey as CFString) as? NSNumber)?.intValue ?? 0
        Log.write("g13: connected (location 0x\(String(loc, radix: 16)))")
        onChange?(true)
    }

    private func detach(_ d: IOHIDDevice) {
        gate.lock()
        guard let cur = dev, CFEqual(cur, d) else {
            gate.unlock()
            return
        }
        dev = nil
        gate.unlock()

        Log.write("g13: unplugged")
        onChange?(false)
    }

    func setFeature(_ report: [UInt8]) { send(kIOHIDReportTypeFeature, report) }

    func writeFrame(_ frame: [UInt8]) { send(kIOHIDReportTypeOutput, frame) }

    // byte 0 is the report id and stays in the buffer
    private func send(_ type: IOHIDReportType, _ bytes: [UInt8]) {
        gate.lock()
        defer { gate.unlock() }
        guard let d = dev, !bytes.isEmpty else { return }

        let r = bytes.withUnsafeBufferPointer { IOHIDDeviceSetReport(d, type, CFIndex(bytes[0]), $0.baseAddress!, $0.count) }
        if r == kIOReturnSuccess || writeLogged { return }

        writeLogged = true
        Log.write("g13: report \(bytes[0]) type \(type.rawValue) failed 0x\(String(UInt32(bitPattern: r), radix: 16))")
    }
}
