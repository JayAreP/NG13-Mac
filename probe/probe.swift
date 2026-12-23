// phase 0 probe for the g13 on mac
// swift probe/probe.swift <cmd>
//   list                        interfaces, access, feature 6 reads, logitech procs
//   input [secs]                dump input reports
//   light with|without r g b    feature 7
//   mled with|without mask      feature 5
//   lcd with|without 992|991    output 3, checkerboard
//   lcdclear                    blank the lcd

import Foundation
import IOKit.hid
import AppKit

setvbuf(stdout, nil, _IONBF, 0)

let vid = 0x046D
let pid = 0xC21C

func hex(_ p: UnsafePointer<UInt8>, _ n: Int) -> String {
    (0..<n).map { String(format: "%02x", p[$0]) }.joined(separator: " ")
}

func access() -> String {
    switch IOHIDCheckAccess(kIOHIDRequestTypeListenEvent) {
    case kIOHIDAccessTypeGranted: return "granted"
    case kIOHIDAccessTypeDenied: return "denied"
    default: return "unknown"
    }
}

func prop(_ d: IOHIDDevice, _ key: String) -> Int {
    (IOHIDDeviceGetProperty(d, key as CFString) as? NSNumber)?.intValue ?? -1
}

let mgr = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
IOHIDManagerSetDeviceMatching(mgr, [kIOHIDVendorIDKey: vid, kIOHIDProductIDKey: pid] as CFDictionary)
IOHIDManagerScheduleWithRunLoop(mgr, CFRunLoopGetCurrent(), CFRunLoopMode.defaultMode.rawValue)

print("access before open: \(access())")
let rOpen = IOHIDManagerOpen(mgr, IOOptionBits(kIOHIDOptionsTypeNone))
print("manager open: 0x\(String(UInt32(bitPattern: rOpen), radix: 16))")
print("access after open: \(access())")

let devs = (IOHIDManagerCopyDevices(mgr) as? Set<IOHIDDevice>) ?? []
if devs.isEmpty {
    print("no g13 found")
    exit(1)
}

for d in devs {
    print(String(format: "iface page 0x%04x usage 0x%04x  in %d out %d feat %d  loc 0x%x",
                 prop(d, kIOHIDPrimaryUsagePageKey), prop(d, kIOHIDPrimaryUsageKey),
                 prop(d, kIOHIDMaxInputReportSizeKey), prop(d, kIOHIDMaxOutputReportSizeKey),
                 prop(d, kIOHIDMaxFeatureReportSizeKey), prop(d, kIOHIDLocationIDKey)))
}
let dev = devs.first!

func setReport(_ type: IOHIDReportType, _ id: Int, _ bytes: [UInt8]) {
    let r = bytes.withUnsafeBufferPointer { IOHIDDeviceSetReport(dev, type, CFIndex(id), $0.baseAddress!, $0.count) }
    print("set report type \(type.rawValue) id \(id) len \(bytes.count): 0x\(String(UInt32(bitPattern: r), radix: 16))")
}

func getFeature(_ id: Int, _ size: Int = 64) {
    var buf = [UInt8](repeating: 0, count: size)
    var len = CFIndex(buf.count)
    let r = IOHIDDeviceGetReport(dev, kIOHIDReportTypeFeature, CFIndex(id), &buf, &len)
    print("get feature \(id) buf \(size): 0x\(String(UInt32(bitPattern: r), radix: 16)) len \(len): \(hex(buf, len))")
}

let args = Array(CommandLine.arguments.dropFirst())
let cmd = args.first ?? "list"
func arg(_ i: Int) -> String { i < args.count ? args[i] : "" }
let withId = arg(1) != "without"

switch cmd {
case "list":
    for n in [4, 5, 8, 64, 258] { getFeature(6, n) }
    getFeature(6, 258)
    // logitech stuff running?
    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/bin/ps")
    p.arguments = ["-axo", "pid,comm"]
    let pipe = Pipe()
    p.standardOutput = pipe
    try? p.run()
    // p.waitUntilExit()  hung here, pipe fills before ps exits
    let out = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
    let hits = out.split(separator: "\n").filter { $0.range(of: "logitech|lghub|g hub|\\blgs\\b", options: [.regularExpression, .caseInsensitive]) != nil }
    print("logitech procs: \(hits.isEmpty ? "none" : "")")
    hits.forEach { print("  \($0)") }

case "input":
    let secs = Double(arg(1)) ?? 20
    let size = max(prop(dev, kIOHIDMaxInputReportSizeKey), 64)
    let buf = UnsafeMutablePointer<UInt8>.allocate(capacity: size)
    IOHIDDeviceRegisterInputReportCallback(dev, buf, size, { _, _, _, _, id, report, len in
        print("report id \(id) len \(len): \(hex(report, len))")
    }, nil)
    print("listening \(Int(secs))s, press stuff")
    CFRunLoopRunInMode(.defaultMode, secs, false)
    print("access after listen: \(access())")

case "light":
    let rgb = [UInt8(arg(2)) ?? 255, UInt8(arg(3)) ?? 0, UInt8(arg(4)) ?? 0]
    setReport(kIOHIDReportTypeFeature, 7, withId ? [7] + rgb + [0] : rgb + [0])

case "mled":
    let mask = UInt8(arg(2)) ?? 1
    setReport(kIOHIDReportTypeFeature, 5, withId ? [5, mask, 0, 0, 0] : [mask, 0, 0, 0])

case "lcd", "lcdclear":
    let total = Int(arg(2)) ?? 992
    var frame = [UInt8](repeating: 0, count: 992)
    frame[0] = 0x03
    if cmd == "lcd" {
        // 8x8 checkers
        for x in 0..<160 {
            for y in 0..<43 where ((x / 8) + (y / 8)) % 2 == 0 {
                frame[32 + x + (y / 8) * 160] |= UInt8(1 << (y % 8))
            }
        }
    }
    let bytes = withId ? Array(frame.prefix(total)) : Array(frame.dropFirst().prefix(total))
    setReport(kIOHIDReportTypeOutput, 3, bytes)

default:
    print("unknown cmd \(cmd)")
}

IOHIDManagerClose(mgr, IOOptionBits(kIOHIDOptionsTypeNone))
