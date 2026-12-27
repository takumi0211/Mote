import AppKit
import Darwin

struct CPUCounter {
    private var previous: [UInt32]?

    mutating func sample() -> Double? {
        var info = host_cpu_load_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout.size(ofValue: info) / MemoryLayout<integer_t>.size)
        let host = mach_host_self()
        defer { mach_port_deallocate(mach_task_self_, host) }

        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics(host, HOST_CPU_LOAD_INFO, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return nil }

        let ticks = info.cpu_ticks
        let current = [ticks.0, ticks.1, ticks.2, ticks.3]
        let baseline = previous
        previous = current
        guard let baseline else { return nil }
        return Self.load(current: current, baseline: baseline)
    }

    /// Busy fraction (0...1) between two tick snapshots, or nil if they are not comparable.
    static func load(current: [UInt32], baseline: [UInt32]) -> Double? {
        let idle = Int(CPU_STATE_IDLE)
        guard current.count == baseline.count, current.indices.contains(idle) else { return nil }

        // Wrapping subtraction handles counter rollover. A delta over half the range
        // means the counter moved backwards, so the interval is discarded.
        let deltas = zip(current, baseline).map { $0.0 &- $0.1 }
        guard deltas.allSatisfy({ $0 <= UInt32.max / 2 }) else { return nil }

        let total = deltas.reduce(UInt64(0)) { $0 + UInt64($1) }
        guard total > 0 else { return nil }
        return Double(total - UInt64(deltas[idle])) / Double(total)
    }
}

struct Capacity {
    let used: UInt64
    let total: UInt64

    var fraction: Double {
        // Avoid NaN or infinity for an empty total, and never exceed 1.
        guard total > 0 else { return 0 }
        return Double(min(used, total)) / Double(total)
    }

    var description: String {
        let gibibyte = 1_073_741_824.0
        return String(format: "%.1f / %.1f GiB", Double(used) / gibibyte, Double(total) / gibibyte)
    }

    static func storage() -> Capacity? {
        // On APFS, the startup disk's writable files live on the paired Data volume.
        let dataVolume = "/System/Volumes/Data"
        let path = FileManager.default.fileExists(atPath: dataVolume) ? dataVolume : "/"
        guard let attributes = try? FileManager.default.attributesOfFileSystem(forPath: path),
            let total = (attributes[.systemSize] as? NSNumber)?.uint64Value,
            let free = (attributes[.systemFreeSize] as? NSNumber)?.uint64Value,
            total > 0
        else { return nil }
        return Capacity(used: total - min(free, total), total: total)
    }
}

struct MemorySample {
    let capacity: Capacity
    let app, wired, compressed: UInt64

    static func swapUsed() -> UInt64? {
        var swap = xsw_usage()
        var size = MemoryLayout.size(ofValue: swap)
        guard sysctlbyname("vm.swapusage", &swap, &size, nil, 0) == 0 else { return nil }
        return swap.xsu_used
    }

    static func read() -> MemorySample? {
        var info = vm_statistics64_data_t()
        var count = mach_msg_type_number_t(MemoryLayout.size(ofValue: info) / MemoryLayout<integer_t>.size)
        let host = mach_host_self()
        defer { mach_port_deallocate(mach_task_self_, host) }

        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(host, HOST_VM_INFO64, $0, &count)
            }
        }
        let total = ProcessInfo.processInfo.physicalMemory
        guard result == KERN_SUCCESS, total > 0 else { return nil }

        return make(
            internalPages: info.internal_page_count, purgeablePages: info.purgeable_count,
            wiredPages: info.wire_count, compressedPages: info.compressor_page_count,
            pageSize: UInt32(vm_kernel_page_size), total: total)
    }

    /// Cap each addition at the remaining physical capacity.
    static func make(
        internalPages: UInt32, purgeablePages: UInt32, wiredPages: UInt32,
        compressedPages: UInt32, pageSize: UInt32, total: UInt64
    ) -> MemorySample {
        // Anonymous memory minus purgeable pages, plus wired and compressed memory.
        let appPages = internalPages - min(purgeablePages, internalPages)
        let page = UInt64(pageSize)
        let app = UInt64(appPages) * page
        let wired = UInt64(wiredPages) * page
        let compressed = UInt64(compressedPages) * page
        let used = [app, wired, compressed].reduce(UInt64(0)) { $0 + min(total - $0, $1) }
        return MemorySample(
            capacity: Capacity(used: used, total: total),
            app: app, wired: wired, compressed: compressed)
    }
}

func chipTemperatureText() -> String? {
    var celsius = 0.0
    guard readChipTemperature(&celsius), celsius.isFinite else { return nil }
    return String(format: "%.1f °C", celsius)
}
