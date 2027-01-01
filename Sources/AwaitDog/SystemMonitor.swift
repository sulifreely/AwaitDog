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

/// High-frequency (4 Hz) native system telemetry sampler with 60-second ring histories (240 points).
/// - CPU: Mach host_processor_info
/// - GPU: IOKit IOAccelerator PerformanceStatistics (rootless on Apple Silicon)
/// - Memory: Mach host_statistics64
final class SystemMonitor {
    static let sampleInterval: TimeInterval = 0.25
    static let historyCapacity: Int = 240 // 60 seconds @ 4 Hz

    private let cpuMonitor = CPUMonitor()
    private var hasSmoothed = false
    private var smoothCPU: Double = 0
    private var smoothGPU: Double = 0

    private(set) var snapshot = SystemSnapshot()
    private(set) var lastSampleTime: CFAbsoluteTime = CFAbsoluteTimeGetCurrent()

    private(set) var cpuHistory = MetricRingBuffer(capacity: historyCapacity)
    private(set) var gpuHistory = MetricRingBuffer(capacity: historyCapacity)
    private(set) var memoryHistory = MetricRingBuffer(capacity: historyCapacity)

    /// Establish CPU tick baseline and immediately populate GPU & Memory.
    func prime() {
        _ = cpuMonitor.sample()
        let gpu = sampleGPU()
        let (memPct, usedGB, totalGB) = sampleMemory()
        smoothCPU = 0
        smoothGPU = gpu
        hasSmoothed = false

        snapshot = SystemSnapshot(
            cpuPercent: 0,
            gpuPercent: gpu,
            memoryPercent: memPct,
            memoryUsedGB: usedGB,
            memoryTotalGB: totalGB
        )
        lastSampleTime = CFAbsoluteTimeGetCurrent()
        // Wait for the first 0.25s real CPU delta before appending to cpuHistory (avoids an artificial 0% startup cliff)
        gpuHistory.append(gpu)
        memoryHistory.append(memPct)
    }

    @discardableResult
    func sample() -> SystemSnapshot {
        let rawCPU = cpuMonitor.sample()
        let rawGPU = sampleGPU()
        let (memPct, usedGB, totalGB) = sampleMemory()

        // Light EMA smoothing removes 4 Hz jitter while remaining snappy to spikes
        if !hasSmoothed {
            smoothCPU = rawCPU
            smoothGPU = rawGPU
            hasSmoothed = true
        } else {
            let alpha = 0.48
            smoothCPU += (rawCPU - smoothCPU) * alpha
            smoothGPU += (rawGPU - smoothGPU) * alpha
        }

        snapshot = SystemSnapshot(
            cpuPercent: smoothCPU,
            gpuPercent: smoothGPU,
            memoryPercent: memPct,
            memoryUsedGB: usedGB,
            memoryTotalGB: totalGB
        )
        lastSampleTime = CFAbsoluteTimeGetCurrent()
        cpuHistory.append(smoothCPU)
        gpuHistory.append(smoothGPU)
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
