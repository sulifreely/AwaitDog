import AppKit
import AwaitDogCore

/// 向已在运行的 AwaitDog 实例发送单条 IPC 指令（用于二次打开 App 时唤醒已有实例的面板）。
func notifyRunningInstanceShow() {
    let path = socketPath()
    let fd = socket(AF_UNIX, SOCK_STREAM, 0)
    guard fd >= 0 else { return }
    defer { close(fd) }

    var addr = sockaddr_un()
    addr.sun_family = sa_family_t(AF_UNIX)
    addr.sun_len = UInt8(MemoryLayout<sockaddr_un>.size)
    let cap = MemoryLayout.size(ofValue: addr.sun_path)
    withUnsafeMutablePointer(to: &addr.sun_path) { sunPath in
        sunPath.withMemoryRebound(to: CChar.self, capacity: cap) { ptr in
            _ = strlcpy(ptr, path, cap)
        }
    }
    let connected = withUnsafePointer(to: &addr) { ptr in
        ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockPtr in
            connect(fd, sockPtr, socklen_t(MemoryLayout<sockaddr_un>.size))
        }
    }
    guard connected == 0 else { return }
    let line = "{\"command\":\"show\"}\n"
    _ = line.withCString { send(fd, $0, strlen($0), 0) }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var controller: StatusItemController?
    private let server = IPCServer()
    private var pendingURLs: [URL] = []

    override init() {
        super.init()
        server.onCommand = { [weak self] cmd in
            guard let self, let controller = self.controller else {
                return AwakeStatus(ok: false, active: false, mode: .both,
                                   remainingSeconds: nil, cpuPercent: 0, message: "Not initialized")
            }
            let status = controller.handle(cmd)
            if cmd.command == .quit {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                    NSApp.terminate(nil)
                }
            }
            return status
        }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // 仅构建期导出 AppIcon 时直接完成并退出，不占菜单栏/socket
        if let iconDir = ProcessInfo.processInfo.environment["AWAITDOG_EXPORT_APPICON"] {
            DogImageFactory.exportAppIconSet(to: iconDir)
            exit(0)
        }

        NSApp.setActivationPolicy(.accessory)
        let isBackground = CommandLine.arguments.contains("--background")

        guard server.start() else {
            // 已有实例在运行：若是用户双击/Spotlight 打开，唤醒已有实例弹出控制面板
            if !isBackground {
                notifyRunningInstanceShow()
            }
            NSApp.terminate(nil)
            return
        }

        let ctrl = StatusItemController()
        self.controller = ctrl
        let isExportOnly = ProcessInfo.processInfo.environment["AWAITDOG_EXPORT_FRAMES"] != nil
        ctrl.start(showPanelOnLaunch: !isBackground && !isExportOnly)

        if !pendingURLs.isEmpty {
            let urls = pendingURLs
            pendingURLs.removeAll()
            handleURLs(urls)
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        // 用户在 Finder / Spotlight / Launchpad 再次点开 App 时立即弹出控制面板
        controller?.showPanel()
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        controller?.shutdown()
        server.stop()
    }

    // URL Scheme: awaitdog://on?duration=2h | awaitdog://off | awaitdog://toggle | awaitdog://show | awaitdog://quit
    // 兼容旧品牌别名 awakecat://
    func application(_ application: NSApplication, open urls: [URL]) {
        guard controller != nil else {
            pendingURLs.append(contentsOf: urls)
            return
        }
        handleURLs(urls)
    }

    private func handleURLs(_ urls: [URL]) {
        guard let controller else { return }
        for url in urls {
            guard let scheme = url.scheme?.lowercased(),
                  scheme == "awaitdog" || scheme == "awakecat" else { continue }
            let name = (url.host ?? "").lowercased()
            let kind: AwakeCommandKind
            switch name {
            case "on": kind = .on
            case "off": kind = .off
            case "toggle": kind = .toggle
            case "quit": kind = .quit
            case "status": kind = .status
            case "show": kind = .show
            default: continue
            }
            let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
            let query = Dictionary(uniqueKeysWithValues: (components?.queryItems ?? []).compactMap { item -> (String, String)? in
                guard let v = item.value else { return nil }
                return (item.name.lowercased(), v)
            })
            var duration: Int? = nil
            if let d = query["duration"], let parsed = DurationParser.parse(d) {
                duration = Int(parsed.rounded())
            }
            var mode: AwakeMode = .both
            if let m = query["mode"] {
                switch m.lowercased() {
                case "system": mode = .systemOnly
                case "display": mode = .displayOnly
                default: mode = .both
                }
            }
            _ = controller.handle(AwakeCommand(command: kind, durationSeconds: duration, mode: mode))
            if kind == .quit {
                NSApp.terminate(nil)
            }
        }
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
