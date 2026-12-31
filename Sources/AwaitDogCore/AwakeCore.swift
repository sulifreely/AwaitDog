import Foundation

/// AwaitDog 版本号（GUI 与 CLI 共用）。
public let awaitDogVersion = "1.0.0"

/// 保活模式：持有哪类 IOKit 电源断言。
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

/// IPC / URL / CLI 共用的指令种类。
public enum AwakeCommandKind: String, Codable, Equatable {
    case on, off, toggle, status, quit, ping, show
}

/// 一行 JSON 指令（CLI/URL → App）。
public struct AwakeCommand: Codable, Equatable {
    public var command: AwakeCommandKind
    /// 保活时长（秒）；nil 表示无限期（或该指令不涉及）。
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

/// App 回给 CLI 的一行 JSON 状态。
public struct AwakeStatus: Codable, Equatable {
    public var ok: Bool
    public var active: Bool
    public var mode: AwakeMode
    /// 保活剩余秒数；nil 表示无限期或未保活。
    public var remainingSeconds: Int?
    public var cpuPercent: Double
    public var version: String
    public var message: String?

    public init(
        ok: Bool, active: Bool, mode: AwakeMode,
        remainingSeconds: Int?, cpuPercent: Double,
        version: String = awaitDogVersion, message: String? = nil
    ) {
        self.ok = ok
        self.active = active
        self.mode = mode
        self.remainingSeconds = remainingSeconds
        self.cpuPercent = cpuPercent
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
        try c.encode(version, forKey: .version)
        try c.encodeIfPresent(message, forKey: .message)
    }

    enum CodingKeys: String, CodingKey {
        case ok, active, mode, remainingSeconds, cpuPercent, version, message
    }
}

/// 时长字符串解析：`2h` / `30m` / `90s` / `3600` / `1h30m` / `1.5h` / `2h15m10s`。
public enum DurationParser {
    public static func parse(_ raw: String) -> TimeInterval? {
        let s = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !s.isEmpty, !s.hasPrefix("-") else { return nil }

        // 纯数字 = 秒
        if let v = Double(s), v > 0, v.isFinite {
            return v
        }

        var total: TimeInterval = 0
        var sawComponent = false
        var i = s.startIndex

        while i < s.endIndex {
            // 读取数字部分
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
            guard i < s.endIndex else { return nil } // 只有数字但前面已解析失败/纯数字已处理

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

/// RunCat 式变速：CPU 越高，动画帧间隔越短（狗跑得越快）。
public enum CPUSpeed {
    public static let minInterval: TimeInterval = 0.06
    public static let maxInterval: TimeInterval = 0.34

    public static func frameInterval(cpuPercent: Double) -> TimeInterval {
        let clamped = min(100, max(0, cpuPercent))
        return min(maxInterval, max(minInterval, 0.34 - clamped * 0.0028))
    }
}

/// 本地 IPC socket 路径（每用户一份）。
public func socketPath(uid: uid_t = getuid()) -> String {
    "/tmp/awaitdog-\(uid).sock"
}
