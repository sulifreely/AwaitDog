import AppKit
import AwaitDogCore

/// Send a `show` command to an already-running AwaitDog instance so reopening brings up its panel.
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
        // Build-time AppIcon export mode: write iconset and exit immediately
        if let iconDir = ProcessInfo.processInfo.environment["AWAITDOG_EXPORT_APPICON"] {
            DogImageFactory.exportAppIconSet(to: iconDir)
            exit(0)
        }

        let isBackground = CommandLine.arguments.contains("--background")
        let isExportOnly = ProcessInfo.processInfo.environment["AWAITDOG_EXPORT_FRAMES"] != nil

        // Show in both Dock and top system menu bar
        NSApp.setActivationPolicy(isExportOnly ? .prohibited : .regular)

        guard server.start() else {
            if !isBackground {
                notifyRunningInstanceShow()
            }
            NSApp.terminate(nil)
            return
        }

        setupMainMenu()

        let ctrl = StatusItemController()
        self.controller = ctrl
        ctrl.start(showPanelOnLaunch: !isBackground && !isExportOnly)

        if !pendingURLs.isEmpty {
            let urls = pendingURLs
            pendingURLs.removeAll()
            handleURLs(urls)
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        // Clicking the Dock icon or reopening from Spotlight/Finder brings up the control panel
        controller?.showPanel()
        return true
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        // Closing the control panel keeps AwaitDog running in Dock & menu bar
        false
    }

    func applicationWillTerminate(_ notification: Notification) {
        controller?.shutdown()
        server.stop()
    }

    // MARK: - Standard App Main Menu (supports Cmd+Q, Cmd+W, Cmd+H, Dock focus)

    private func setupMainMenu() {
        let mainMenu = NSMenu()

        let appMenuItem = NSMenuItem()
        mainMenu.addItem(appMenuItem)
        let appMenu = NSMenu(title: "AwaitDog")
        appMenu.addItem(withTitle: "Show Control Panel", action: #selector(menuShowPanel), keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Hide AwaitDog", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Quit AwaitDog", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        for item in appMenu.items where item.action == #selector(menuShowPanel) {
            item.target = self
        }
        appMenuItem.submenu = appMenu

        let windowMenuItem = NSMenuItem()
        mainMenu.addItem(windowMenuItem)
        let windowMenu = NSMenu(title: "Window")
        windowMenu.addItem(withTitle: "Close Window", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        windowMenuItem.submenu = windowMenu

        NSApp.mainMenu = mainMenu
    }

    @objc private func menuShowPanel() {
        controller?.showPanel()
    }

    // URL Scheme: awaitdog://on?duration=2h | awaitdog://off | awaitdog://toggle | awaitdog://show | awaitdog://quit
    // Legacy alias: awakecat://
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
