import Foundation

/// Shared version string for AwaitDog GUI and CLI.
public let awaitDogVersion = "1.2.0"

/// Keep-awake assertion mode.
public enum AwakeMode: String, Codable, Equatable, CaseIterable {
    case both
    case systemOnly = "system"
    case displayOnly = "display"

    public var displayName: String {
        switch self {
        case .both: return "System + Display"
        case .systemOnly: return "System Only"
        case .displayOnly: return "Display Only"
        }
    }
}

/// IPC / URL / CLI command kinds.
public enum AwakeCommandKind: String, Codable, Equatable {
    case on, off, toggle, status, quit, ping, show
}

/// Single-line JSON command (CLI/URL -> App).
public struct AwakeCommand: Codable, Equatable {
    public var command: AwakeCommandKind
    /// Duration in seconds; nil means indefinite (or not applicable).
    public var durationSeconds: Int?
    public var mode: AwakeMode

    public init(command: AwakeCommandKind, durationSeconds: Int? = nil, mode: AwakeMode = .both) {
        self.command = command
        self.durationSeconds = durationSeconds
        self.mode = mode
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.command = try c.decode(AwakeCommandKind.self, forKey: .command)
        self.durationSeconds = try c.decodeIfPresent(Int.self, forKey: .durationSeconds)
        self.mode = try c.decodeIfPresent(AwakeMode.self, forKey: .mode) ?? .both
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(command, forKey: .command)
        try c.encodeIfPresent(durationSeconds, forKey: .durationSeconds)
        try c.encode(mode, forKey: .mode)
    }

    enum CodingKeys: String, CodingKey {
        case command, durationSeconds, mode
    }
}

/// Single-line JSON status reply (App -> CLI).
public struct AwakeStatus: Codable, Equatable {
    public var ok: Bool
    public var active: Bool
    public var mode: AwakeMode
    /// Remaining keep-awake seconds; nil if indefinite or inactive.
    public var remainingSeconds: Int?
    public var cpuPercent: Double
    public var gpuPercent: Double
    public var memoryPercent: Double
    public var memoryUsedGB: Double
    public var memoryTotalGB: Double
    public var version: String
    public var message: String?

    public init(
        ok: Bool, active: Bool, mode: AwakeMode,
        remainingSeconds: Int?, cpuPercent: Double,
        gpuPercent: Double = 0,
        memoryPercent: Double = 0,
        memoryUsedGB: Double = 0,
        memoryTotalGB: Double = 0,
        version: String = awaitDogVersion, message: String? = nil
    ) {
        self.ok = ok
        self.active = active
        self.mode = mode
        self.remainingSeconds = remainingSeconds
        self.cpuPercent = cpuPercent
        self.gpuPercent = gpuPercent
        self.memoryPercent = memoryPercent
        self.memoryUsedGB = memoryUsedGB
        self.memoryTotalGB = memoryTotalGB
        self.version = version
        self.message = message
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.ok = try c.decodeIfPresent(Bool.self, forKey: .ok) ?? false
        self.active = try c.decodeIfPresent(Bool.self, forKey: .active) ?? false
        self.mode = try c.decodeIfPresent(AwakeMode.self, forKey: .mode) ?? .both
        self.remainingSeconds = try c.decodeIfPresent(Int.self, forKey: .remainingSeconds)
        self.cpuPercent = try c.decodeIfPresent(Double.self, forKey: .cpuPercent) ?? 0
        self.gpuPercent = try c.decodeIfPresent(Double.self, forKey: .gpuPercent) ?? 0
        self.memoryPercent = try c.decodeIfPresent(Double.self, forKey: .memoryPercent) ?? 0
        self.memoryUsedGB = try c.decodeIfPresent(Double.self, forKey: .memoryUsedGB) ?? 0
        self.memoryTotalGB = try c.decodeIfPresent(Double.self, forKey: .memoryTotalGB) ?? 0
        self.version = try c.decodeIfPresent(String.self, forKey: .version) ?? awaitDogVersion
        self.message = try c.decodeIfPresent(String.self, forKey: .message)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(ok, forKey: .ok)
        try c.encode(active, forKey: .active)
        try c.encode(mode, forKey: .mode)
        try c.encodeIfPresent(remainingSeconds, forKey: .remainingSeconds)
        try c.encode(cpuPercent, forKey: .cpuPercent)
        try c.encode(gpuPercent, forKey: .gpuPercent)
        try c.encode(memoryPercent, forKey: .memoryPercent)
        try c.encode(memoryUsedGB, forKey: .memoryUsedGB)
        try c.encode(memoryTotalGB, forKey: .memoryTotalGB)
        try c.encode(version, forKey: .version)
        try c.encodeIfPresent(message, forKey: .message)
    }

    enum CodingKeys: String, CodingKey {
        case ok, active, mode, remainingSeconds
        case cpuPercent, gpuPercent, memoryPercent, memoryUsedGB, memoryTotalGB
        case version, message
    }
}

/// Fixed-capacity ring buffer for 0...100% live telemetry history.
public struct MetricRingBuffer: Equatable {
    public let capacity: Int
    public private(set) var values: [Double] = []

    public init(capacity: Int = 60) {
        self.capacity = max(1, capacity)
        self.values.reserveCapacity(self.capacity)
    }

    public mutating func append(_ raw: Double) {
        let clamped = raw.isFinite ? min(100.0, max(0.0, raw)) : 0.0
        if values.count >= capacity {
            values.removeFirst(values.count - capacity + 1)
        }
        values.append(clamped)
    }

    public var latest: Double {
        values.last ?? 0.0
    }

    public var peak: Double {
        values.max() ?? 0.0
    }
}

/// Parse duration strings: `2h`, `30m`, `90s`, `3600`, `1h30m`, `1.5h`, `2h15m10s`.
public enum DurationParser {
    public static func parse(_ raw: String) -> TimeInterval? {
        let s = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !s.isEmpty, !s.hasPrefix("-") else { return nil }

        if let v = Double(s), v > 0, v.isFinite {
            return v
        }

        var total: TimeInterval = 0
        var sawComponent = false
        var i = s.startIndex

        while i < s.endIndex {
            var numStr = ""
            var sawDot = false
            while i < s.endIndex {
                let ch = s[i]
                if ch.isNumber {
                    numStr.append(ch)
                } else if ch == "." && !sawDot {
                    sawDot = true
                    numStr.append(ch)
                } else {
                    break
                }
                i = s.index(after: i)
            }
            guard !numStr.isEmpty, let value = Double(numStr) else { return nil }
            guard i < s.endIndex else { return nil }

            let unit = s[i]
            let multiplier: TimeInterval
            switch unit {
            case "h": multiplier = 3600
            case "m": multiplier = 60
            case "s": multiplier = 1
            case "d": multiplier = 86400
            default: return nil
            }
            total += value * multiplier
            sawComponent = true
            i = s.index(after: i)
        }

        guard sawComponent, total > 0 else { return nil }
        return total
    }
}

/// RunCat-style speed mapping: higher CPU -> faster stride cadence.
public enum CPUSpeed {
    public static let minInterval: TimeInterval = 0.06
    public static let maxInterval: TimeInterval = 0.34

    public static let minCyclesPerSecond: Double = 1.25
    public static let maxCyclesPerSecond: Double = 3.60

    public static func frameInterval(cpuPercent: Double) -> TimeInterval {
        let clamped = min(100, max(0, cpuPercent))
        return min(maxInterval, max(minInterval, 0.34 - clamped * 0.0028))
    }

    /// Continuous stride frequency (full run cycles per second) for 60 FPS phase-driven animation.
    public static func cyclesPerSecond(cpuPercent: Double) -> Double {
        let t = min(100.0, max(0.0, cpuPercent)) / 100.0
        return minCyclesPerSecond + t * (maxCyclesPerSecond - minCyclesPerSecond)
    }
}

/// Per-user local Unix socket path.
public func socketPath(uid: uid_t = getuid()) -> String {
    "/tmp/awaitdog-\(uid).sock"
}
