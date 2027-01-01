import Foundation
import AwaitDogCore

// Ignore SIGPIPE so closed peer returns EPIPE instead of killing CLI
signal(SIGPIPE, SIG_IGN)

let usage = """
AwaitDog — RunCat-style menu bar keep-awake utility for macOS

Usage:
  awaitdog on [--for <duration>] [--system-only | --display-only | --both] [--json]
      Enable keep-awake (default: System + Display, indefinite).
      Duration examples: 2h, 30m, 90s, 3600, 1h30m, 1.5h, inf
  awaitdog off [--json]         Disable keep-awake
  awaitdog toggle [options]     Toggle keep-awake state
  awaitdog status [--json]      Show current status (--json for scripts/AI)
  awaitdog show                 Open the floating control panel
  awaitdog quit                 Quit AwaitDog
  awaitdog --version            Print version
  awaitdog --help               Show this help

No arguments: launch AwaitDog in background (if not running) and print status.
URL Scheme:   awaitdog://on?duration=2h&mode=system | awaitdog://off | awaitdog://toggle | awaitdog://show | awaitdog://quit
Exit codes:   0 = success, 1 = runtime error, 2 = invalid arguments
"""

func eprint(_ text: String) {
    FileHandle.standardError.write(Data((text + "\n").utf8))
}

// MARK: - Socket client

func connectSocket(path: String) -> Int32 {
    let fd = socket(AF_UNIX, SOCK_STREAM, 0)
    guard fd >= 0 else { return -1 }

    var timeout = timeval(tv_sec: 3, tv_usec: 0)
    setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))

    var addr = sockaddr_un()
    addr.sun_family = sa_family_t(AF_UNIX)
    addr.sun_len = UInt8(MemoryLayout<sockaddr_un>.size)
    let sunPathCapacity = MemoryLayout.size(ofValue: addr.sun_path)
    withUnsafeMutablePointer(to: &addr.sun_path) { sunPath in
        sunPath.withMemoryRebound(to: CChar.self, capacity: sunPathCapacity) { ptr in
            _ = strlcpy(ptr, path, sunPathCapacity)
        }
    }
    let result = withUnsafePointer(to: &addr) { ptr in
        ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockPtr in
            connect(fd, sockPtr, socklen_t(MemoryLayout<sockaddr_un>.size))
        }
    }
    if result != 0 {
        close(fd)
        return -1
    }
    return fd
}

func sendOnce(_ cmd: AwakeCommand) -> AwakeStatus? {
    let debug = ProcessInfo.processInfo.environment["AWAITDOG_DEBUG"] != nil
    let fd = connectSocket(path: socketPath())
    if debug { eprint("[debug] connect fd=\(fd)") }
    guard fd >= 0 else { return nil }
    defer { close(fd) }

    guard let data = try? JSONEncoder().encode(cmd) else { return nil }
    var payload = data
    payload.append(10)
    if debug { eprint("[debug] sending \(payload.count) bytes: \(String(data: payload, encoding: .utf8) ?? "?")") }
    let sent = payload.withUnsafeBytes { raw -> Int in
        guard let ptr = raw.baseAddress?.assumingMemoryBound(to: CChar.self) else { return -1 }
        return send(fd, ptr, payload.count, 0)
    }
    if debug { eprint("[debug] sent=\(sent) errno=\(errno)") }
    guard sent == payload.count else { return nil }

    var received = Data()
    var buffer = [UInt8](repeating: 0, count: 4096)
    while received.count < 65_536 {
        let n = recv(fd, &buffer, buffer.count, 0)
        if debug { eprint("[debug] recv n=\(n) errno=\(errno)") }
        if n <= 0 { break }
        received.append(buffer, count: n)
        if buffer[..<n].contains(10) { break }
    }
    guard let line = String(data: received, encoding: .utf8)?.split(separator: "\n").first else { return nil }
    return try? JSONDecoder().decode(AwakeStatus.self, from: Data(String(line).utf8))
}

func launchApp(background: Bool) {
    let fm = FileManager.default
    var candidates = ["/Applications/AwaitDog.app",
                      NSHomeDirectory() + "/Applications/AwaitDog.app"]
    let exeDir = URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent().path
    candidates.append(exeDir + "/AwaitDog.app")
    candidates.append(exeDir + "/../../../AwaitDog.app")

    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/open")
    var args: [String] = []
    if background {
        args.append("-g")
    }
    if let app = candidates.first(where: { fm.fileExists(atPath: $0) }) {
        args.append(app)
    } else {
        args.append(contentsOf: ["-a", "AwaitDog"])
    }
    if background {
        args.append(contentsOf: ["--args", "--background"])
    }
    process.arguments = args
    try? process.run()
}

/// Send command; auto-launch AwaitDog.app if not running (except for `quit`).
func send(_ cmd: AwakeCommand) -> AwakeStatus? {
    if let resp = sendOnce(cmd) { return resp }
    if cmd.command == .quit { return nil }
    launchApp(background: cmd.command != .show)
    let deadline = Date().addingTimeInterval(3.0)
    while Date() < deadline {
        Thread.sleep(forTimeInterval: 0.1)
        if let resp = sendOnce(cmd) { return resp }
    }
    return nil
}

// MARK: - Output

func formatRemaining(_ seconds: Int) -> String {
    if seconds >= 3600 {
        return String(format: "%d:%02d:%02d", seconds / 3600, (seconds % 3600) / 60, seconds % 60)
    }
    return String(format: "%02d:%02d", seconds / 60, seconds % 60)
}

func humanStatus(_ status: AwakeStatus) -> String {
    let cpu = Int(status.cpuPercent.rounded())
    let gpu = Int(status.gpuPercent.rounded())
    let mem = Int(status.memoryPercent.rounded())
    let memDetail = status.memoryTotalGB > 0
        ? String(format: " (%.1f/%.0f GB)", status.memoryUsedGB, status.memoryTotalGB)
        : ""
    let metrics = "CPU \(cpu)% · GPU \(gpu)% · MEM \(mem)%\(memDetail)"
    if status.active {
        if let remaining = status.remainingSeconds {
            return "🐶 AwaitDog: Awake (\(status.mode.displayName)) · \(formatRemaining(remaining)) left · \(metrics)"
        }
        return "🐶 AwaitDog: Awake (\(status.mode.displayName), indefinite) · \(metrics)"
    }
    return "😴 AwaitDog: Sleeping · \(metrics)"
}

func printStatus(_ status: AwakeStatus, json: Bool) {
    if json {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        if let data = try? encoder.encode(status), let s = String(data: data, encoding: .utf8) {
            print(s)
            return
        }
    }
    print(humanStatus(status))
    if let message = status.message, !status.ok {
        eprint("Error: \(message)")
    }
}

// MARK: - Arg parsing

struct Options {
    var durationSeconds: Int? = nil
    var hasDuration = false
    var mode: AwakeMode = .both
    var json = false
}

func parseOptions(_ args: [String]) -> (Options?, Int) {
    var opts = Options()
    var i = 0
    while i < args.count {
        let arg = args[i]
        func value(afterInline prefix: String) -> String? {
            if arg.hasPrefix(prefix + "=") {
                return String(arg.dropFirst(prefix.count + 1))
            }
            return nil
        }
        if let v = value(afterInline: "--for") ?? value(afterInline: "--duration") {
            if ["inf", "infinity", "never", "none", "∞"].contains(v.lowercased()) {
                opts.hasDuration = true
                opts.durationSeconds = nil
            } else if let parsed = DurationParser.parse(v) {
                opts.hasDuration = true
                opts.durationSeconds = Int(parsed.rounded())
            } else {
                eprint("Invalid duration: \(v) (examples: 2h, 30m, 90s, 1h30m)")
                return (nil, 2)
            }
        } else if arg == "--for" || arg == "--duration" || arg == "-t" {
            guard i + 1 < args.count else {
                eprint("Missing duration value (example: --for 2h)")
                return (nil, 2)
            }
            let v = args[i + 1]
            i += 1
            if ["inf", "infinity", "never", "none", "∞"].contains(v.lowercased()) {
                opts.hasDuration = true
                opts.durationSeconds = nil
            } else if let parsed = DurationParser.parse(v) {
                opts.hasDuration = true
                opts.durationSeconds = Int(parsed.rounded())
            } else {
                eprint("Invalid duration: \(v) (examples: 2h, 30m, 90s, 1h30m)")
                return (nil, 2)
            }
        } else if arg == "--display-only" || arg == "--display" {
            opts.mode = .displayOnly
        } else if arg == "--system-only" || arg == "--system" {
            opts.mode = .systemOnly
        } else if arg == "--both" {
            opts.mode = .both
        } else if arg == "--json" || arg == "-json" {
            opts.json = true
        } else {
            eprint("Unknown option: \(arg)")
            eprint(usage)
            return (nil, 2)
        }
        i += 1
    }
    return (opts, 0)
}

func run(_ cmd: AwakeCommand, json: Bool) -> Int32 {
    guard let status = send(cmd) else {
        eprint("Could not connect to AwaitDog (tried launching the app; please retry)")
        return 1
    }
    if cmd.command == .quit {
        if json { printStatus(status, json: true) } else { print("👋 AwaitDog quit") }
        return status.ok ? 0 : 1
    }
    printStatus(status, json: json)
    return status.ok ? 0 : 1
}

// MARK: - Main

let argv = Array(CommandLine.arguments.dropFirst())

if argv.isEmpty {
    exit(run(AwakeCommand(command: .status), json: false))
}

let first = argv[0].lowercased()
let rest = Array(argv.dropFirst())

switch first {
case "-h", "--help", "help":
    print(usage)
    exit(0)

case "--version", "-version", "-v", "version":
    if rest.contains("--json") {
        print("{\"version\":\"\(awaitDogVersion)\"}")
    } else {
        print("AwaitDog \(awaitDogVersion)")
    }
    exit(0)

case "on":
    let (parsed, code) = parseOptions(rest)
    guard let opts = parsed else { exit(Int32(code)) }
    exit(run(AwakeCommand(command: .on, durationSeconds: opts.durationSeconds, mode: opts.mode), json: opts.json))

case "toggle":
    let (parsed, code) = parseOptions(rest)
    guard let opts = parsed else { exit(Int32(code)) }
    exit(run(AwakeCommand(command: .toggle, durationSeconds: opts.durationSeconds, mode: opts.mode), json: opts.json))

case "off":
    let (parsed, code) = parseOptions(rest)
    guard let opts = parsed else { exit(Int32(code)) }
    exit(run(AwakeCommand(command: .off), json: opts.json))

case "status":
    let (parsed, code) = parseOptions(rest)
    guard let opts = parsed else { exit(Int32(code)) }
    exit(run(AwakeCommand(command: .status), json: opts.json))

case "show":
    let (parsed, code) = parseOptions(rest)
    guard let opts = parsed else { exit(Int32(code)) }
    exit(run(AwakeCommand(command: .show), json: opts.json))

case "quit":
    if sendOnce(AwakeCommand(command: .quit)) != nil {
        print("👋 AwaitDog quit")
    } else {
        print("AwaitDog is not running")
    }
    exit(0)

default:
    eprint("Unknown command: \(argv[0])")
    eprint(usage)
    exit(2)
}
