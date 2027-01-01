import Foundation
import AwaitDogCore

var failures = 0

func check(_ condition: Bool, _ name: String) {
    print((condition ? "PASS" : "FAIL") + " " + name)
    if !condition { failures += 1 }
}

func approx(_ a: Double?, _ b: Double, _ eps: Double = 0.0001) -> Bool {
    guard let a else { return false }
    return abs(a - b) < eps
}

// MARK: - DurationParser

check(DurationParser.parse("2h") == 7200, "parse 2h")
check(DurationParser.parse("30m") == 1800, "parse 30m")
check(DurationParser.parse("90s") == 90, "parse 90s")
check(DurationParser.parse("3600") == 3600, "parse 3600")
check(DurationParser.parse("1h30m") == 5400, "parse 1h30m")
check(DurationParser.parse("1.5h") == 5400, "parse 1.5h")
check(DurationParser.parse("2h15m10s") == 8110, "parse 2h15m10s")
check(DurationParser.parse(" 45m ") == 2700, "parse ' 45m ' trimmed")
check(DurationParser.parse("") == nil, "parse empty -> nil")
check(DurationParser.parse("abc") == nil, "parse abc -> nil")
check(DurationParser.parse("2x") == nil, "parse 2x -> nil")
check(DurationParser.parse("-5m") == nil, "parse -5m -> nil")
check(DurationParser.parse("h30") == nil, "parse h30 -> nil")

// MARK: - CPUSpeed

check(approx(CPUSpeed.frameInterval(cpuPercent: 0), 0.34), "interval cpu0 -> 0.34")
check(approx(CPUSpeed.frameInterval(cpuPercent: 100), 0.06), "interval cpu100 -> 0.06")
check(approx(CPUSpeed.frameInterval(cpuPercent: 50), 0.20), "interval cpu50 -> 0.20")
check(approx(CPUSpeed.frameInterval(cpuPercent: -10), 0.34), "interval cpu-10 clamped")
check(approx(CPUSpeed.frameInterval(cpuPercent: 250), 0.06), "interval cpu250 clamped")
check(approx(CPUSpeed.cyclesPerSecond(cpuPercent: 0), 1.25), "cyclesPerSecond cpu0 -> 1.25")
check(approx(CPUSpeed.cyclesPerSecond(cpuPercent: 100), 3.60), "cyclesPerSecond cpu100 -> 3.60")
check(approx(CPUSpeed.cyclesPerSecond(cpuPercent: 50), 2.425), "cyclesPerSecond cpu50 -> 2.425")
check(approx(CPUSpeed.cyclesPerSecond(cpuPercent: -20), 1.25), "cyclesPerSecond clamped low")
check(approx(CPUSpeed.cyclesPerSecond(cpuPercent: 300), 3.60), "cyclesPerSecond clamped high")

// MARK: - MetricRingBuffer

var ring = MetricRingBuffer(capacity: 3)
check(ring.values.isEmpty && ring.latest == 0 && ring.peak == 0, "ring empty defaults")
ring.append(-5)
ring.append(42.5)
ring.append(150)
check(ring.values == [0, 42.5, 100], "ring clamps values to 0...100")
check(ring.latest == 100 && ring.peak == 100, "ring latest and peak")
ring.append(25)
check(ring.values == [42.5, 100, 25], "ring evicts oldest past capacity")
check(ring.latest == 25 && ring.peak == 100, "ring latest updates after eviction")
ring.append(.nan)
check(ring.latest == 0, "ring sanitizes NaN to 0")

// MARK: - Codable round trip

let cmd = AwakeCommand(command: .on, durationSeconds: 7200, mode: .both)
if let data = try? JSONEncoder().encode(cmd),
   let back = try? JSONDecoder().decode(AwakeCommand.self, from: data) {
    check(back == cmd, "AwakeCommand codable round trip")
} else {
    check(false, "AwakeCommand codable round trip")
}

let status = AwakeStatus(
    ok: true, active: true, mode: .both,
    remainingSeconds: 7190, cpuPercent: 23.5,
    gpuPercent: 41.2, memoryPercent: 52.8,
    memoryUsedGB: 33.8, memoryTotalGB: 64.0,
    version: "1.1.0", message: nil
)
if let data = try? JSONEncoder().encode(status),
   let back = try? JSONDecoder().decode(AwakeStatus.self, from: data) {
    check(back == status, "AwakeStatus codable round trip with GPU & Memory")
} else {
    check(false, "AwakeStatus codable round trip with GPU & Memory")
}

// Backward compatibility: older status JSON without GPU/Memory fields still decodes
let legacyStatus = #"{"ok":true,"active":false,"mode":"both","cpuPercent":12.3,"version":"1.0.0"}"#
if let s = try? JSONDecoder().decode(AwakeStatus.self, from: Data(legacyStatus.utf8)) {
    check(s.cpuPercent == 12.3 && s.gpuPercent == 0 && s.memoryPercent == 0,
          "AwakeStatus legacy JSON compatibility")
} else {
    check(false, "AwakeStatus legacy JSON compatibility")
}

// Partial command JSON
let partial = #"{"command":"off"}"#
if let c = try? JSONDecoder().decode(AwakeCommand.self, from: Data(partial.utf8)) {
    check(c.command == .off && c.durationSeconds == nil && c.mode == .both,
          "AwakeCommand partial JSON defaults")
} else {
    check(false, "AwakeCommand partial JSON defaults")
}

// show command round trip
let showCmd = AwakeCommand(command: .show)
if let data = try? JSONEncoder().encode(showCmd),
   let back = try? JSONDecoder().decode(AwakeCommand.self, from: data) {
    check(back.command == .show, "AwakeCommand show round trip")
} else {
    check(false, "AwakeCommand show round trip")
}

// MARK: - socketPath

check(socketPath(uid: 501).hasSuffix("-501.sock"), "socketPath suffix")
check(socketPath(uid: 501).hasPrefix("/tmp/awaitdog"), "socketPath prefix")

print(failures == 0 ? "\nALL PASS" : "\n\(failures) FAILURE(S)")
exit(failures == 0 ? 0 : 1)
