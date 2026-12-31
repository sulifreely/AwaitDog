import Foundation

/// 每秒采样一次全系统 CPU 占用（host_processor_info）。
final class CPUMonitor {
    private(set) var cpuPercent: Double = 0
    private var previous: (user: UInt64, system: UInt64, idle: UInt64, nice: UInt64)?

    @discardableResult
    func sample() -> Double {
        var processorCount: mach_msg_type_number_t = 0
        var processorInfo: processor_info_array_t?
        var processorInfoCount: mach_msg_type_number_t = 0

        let result = host_processor_info(
            mach_host_self(),
            PROCESSOR_CPU_LOAD_INFO,
            &processorCount,
            &processorInfo,
            &processorInfoCount
        )
        guard result == KERN_SUCCESS, let info = processorInfo else {
            return cpuPercent
        }
        defer {
            let size = vm_size_t(processorInfoCount) * vm_size_t(MemoryLayout<integer_t>.size)
            _ = vm_deallocate(mach_task_self_, vm_address_t(bitPattern: info), size)
        }

        var user: UInt64 = 0, system: UInt64 = 0, idle: UInt64 = 0, nice: UInt64 = 0
        let ticksPerCPU = Int(CPU_STATE_MAX)
        let total = Int(processorInfoCount)
        var i = 0
        while i + ticksPerCPU <= total {
            user += UInt64(UInt32(bitPattern: info[i + Int(CPU_STATE_USER)]))
            system += UInt64(UInt32(bitPattern: info[i + Int(CPU_STATE_SYSTEM)]))
            idle += UInt64(UInt32(bitPattern: info[i + Int(CPU_STATE_IDLE)]))
            nice += UInt64(UInt32(bitPattern: info[i + Int(CPU_STATE_NICE)]))
            i += ticksPerCPU
        }

        defer { previous = (user, system, idle, nice) }
        guard let prev = previous else { return cpuPercent }

        let totalDelta = (user - prev.user) + (system - prev.system)
            + (idle - prev.idle) + (nice - prev.nice)
        guard totalDelta > 0 else { return cpuPercent }

        let busyDelta = (user - prev.user) + (system - prev.system) + (nice - prev.nice)
        let percent = Double(busyDelta) / Double(totalDelta) * 100.0
        cpuPercent = min(100, max(0, percent))
        return cpuPercent
    }
}
