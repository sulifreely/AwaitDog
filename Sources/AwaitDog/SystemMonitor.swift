import Foundation
import IOKit
import AwaitDogCore

/// Point-in-time snapshot of system CPU, GPU, and Memory usage.
struct SystemSnapshot {
    var cpuPercent: Double = 0
    var gpuPercent: Double = 0
    var memoryPercent: Double = 0
    var memoryUsedGB: Double = 0
    var memoryTotalGB: Double = 0
}

/// Samples CPU (Mach host_processor_info), GPU (IOKit IOAccelerator PerformanceStatistics),
/// and Memory (Mach host_statistics64) once per second, maintaining 60-second ring histories.
final class SystemMonitor {
    private let cpuMonitor = CPUMonitor()

    private(set) var snapshot = SystemSnapshot()
    private(set) var cpuHistory = MetricRingBuffer(capacity: 60)
    private(set) var gpuHistory = MetricRingBuffer(capacity: 60)
    private(set) var memoryHistory = MetricRingBuffer(capacity: 60)

    /// Establish CPU tick baseline and immediately sample GPU & Memory so initial UI is populated.
    func prime() {
        _ = cpuMonitor.sample()
        let gpu = sampleGPU()
        let (memPct, usedGB, totalGB) = sampleMemory()
        snapshot = SystemSnapshot(
            cpuPercent: 0,
            gpuPercent: gpu,
            memoryPercent: memPct,
            memoryUsedGB: usedGB,
            memoryTotalGB: totalGB
        )
        cpuHistory.append(0)
        gpuHistory.append(gpu)
        memoryHistory.append(memPct)
    }

    @discardableResult
    func sample() -> SystemSnapshot {
        let cpu = cpuMonitor.sample()
        let gpu = sampleGPU()
        let (memPct, usedGB, totalGB) = sampleMemory()

        snapshot = SystemSnapshot(
            cpuPercent: cpu,
            gpuPercent: gpu,
            memoryPercent: memPct,
            memoryUsedGB: usedGB,
            memoryTotalGB: totalGB
        )
        cpuHistory.append(cpu)
        gpuHistory.append(gpu)
        memoryHistory.append(memPct)
        return snapshot
    }

    // MARK: - GPU (IOAccelerator, no root required)

    private func sampleGPU() -> Double {
        var iter: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOAccelerator"), &iter) == KERN_SUCCESS else {
            return snapshot.gpuPercent
        }
        defer { IOObjectRelease(iter) }

        var bestUtil: Double?
        var service = IOIteratorNext(iter)
        while service != 0 {
            defer {
                IOObjectRelease(service)
                service = IOIteratorNext(iter)
            }
            var props: Unmanaged<CFMutableDictionary>?
            guard IORegistryEntryCreateCFProperties(service, &props, kCFAllocatorDefault, 0) == KERN_SUCCESS,
                  let dict = props?.takeRetainedValue() as? [String: Any],
                  let perf = dict["PerformanceStatistics"] as? [String: Any] else {
                continue
            }
            let raw = (perf["Device Utilization %"] as? NSNumber)?.doubleValue
                ?? (perf["Renderer Utilization %"] as? NSNumber)?.doubleValue
                ?? (perf["Tiler Utilization %"] as? NSNumber)?.doubleValue
            if let value = raw {
                bestUtil = max(bestUtil ?? 0, min(100, max(0, value)))
            }
        }
        return bestUtil ?? snapshot.gpuPercent
    }

    // MARK: - Memory (Mach host_statistics64)

    private func sampleMemory() -> (percent: Double, usedGB: Double, totalGB: Double) {
        var vmStats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.size / MemoryLayout<integer_t>.size)
        let kr = withUnsafeMutablePointer(to: &vmStats) { ptr in
            ptr.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { intPtr in
                host_statistics64(mach_host_self(), HOST_VM_INFO64, intPtr, &count)
            }
        }
        let totalBytes = ProcessInfo.processInfo.physicalMemory
        let gb = 1024.0 * 1024.0 * 1024.0
        let totalGB = Double(totalBytes) / gb
        guard kr == KERN_SUCCESS, totalBytes > 0 else {
            return (snapshot.memoryPercent, snapshot.memoryUsedGB, totalGB)
        }

        var pageSize: vm_size_t = 0
        host_page_size(mach_host_self(), &pageSize)
        let ps = UInt64(pageSize)
        let active = UInt64(vmStats.active_count) * ps
        let wired = UInt64(vmStats.wire_count) * ps
        let compressed = UInt64(vmStats.compressor_page_count) * ps
        let usedBytes = min(totalBytes, active + wired + compressed)
        let usedGB = Double(usedBytes) / gb
        let pct = min(100.0, max(0.0, Double(usedBytes) / Double(totalBytes) * 100.0))
        return (pct, usedGB, totalGB)
    }
}
