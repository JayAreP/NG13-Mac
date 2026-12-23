import Darwin
import Foundation

// cpu and memory for the lcd. sampled once a second off the app's clock tick, cpu is
// the busy share of all cores since the last sample
final class SysStats {
    static let shared = SysStats()

    private(set) var cpu = 0
    private(set) var mem = 0

    private var lastBusy: UInt64 = 0
    private var lastTotal: UInt64 = 0
    private let total = ProcessInfo.processInfo.physicalMemory

    func sample() {
        sampleCpu()
        sampleMem()
    }

    private func sampleCpu() {
        var count: natural_t = 0
        var info: processor_info_array_t?
        var infoCount: mach_msg_type_number_t = 0
        guard host_processor_info(mach_host_self(), PROCESSOR_CPU_LOAD_INFO, &count, &info, &infoCount) == KERN_SUCCESS, let info else { return }
        defer { vm_deallocate(mach_task_self_, vm_address_t(bitPattern: info), vm_size_t(Int(infoCount) * MemoryLayout<integer_t>.stride)) }

        var busy: UInt64 = 0, all: UInt64 = 0
        for i in 0..<Int(count) {
            let base = Int(CPU_STATE_MAX) * i
            let user = UInt64(info[base + Int(CPU_STATE_USER)]), sys = UInt64(info[base + Int(CPU_STATE_SYSTEM)])
            let nice = UInt64(info[base + Int(CPU_STATE_NICE)]), idle = UInt64(info[base + Int(CPU_STATE_IDLE)])
            busy += user + sys + nice
            all += user + sys + nice + idle
        }

        // first sample has nothing to diff against
        if lastTotal > 0, all > lastTotal {
            cpu = Int((Double(busy - lastBusy) / Double(all - lastTotal) * 100).rounded())
        }
        lastBusy = busy
        lastTotal = all
    }

    // roughly what activity monitor calls memory used: app memory + wired + compressed
    private func sampleMem() {
        var stats = vm_statistics64()
        var n = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.stride / MemoryLayout<integer_t>.stride)
        let r = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(n)) { host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &n) }
        }
        guard r == KERN_SUCCESS, total > 0 else { return }

        let page = UInt64(vm_kernel_page_size)
        let app = UInt64(stats.internal_page_count) - min(UInt64(stats.internal_page_count), UInt64(stats.purgeable_count))
        let used = (app + UInt64(stats.wire_count) + UInt64(stats.compressor_page_count)) * page
        mem = min(100, Int((Double(used) / Double(total) * 100).rounded()))
    }
}
