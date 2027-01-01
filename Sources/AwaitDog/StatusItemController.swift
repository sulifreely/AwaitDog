import AppKit
import AwaitDogCore

/// Coordinates menu bar status item (16-frame smooth Snoopy), keep-awake assertions,
/// 4 Hz live system telemetry, dropdown menu, and 60 FPS control panel.
final class StatusItemController: NSObject, NSMenuDelegate {
    private let statusItem: NSStatusItem
    private let power = PowerAssertionManager()
    private let systemMonitor = SystemMonitor()
    private let panelController = ControlPanelController()

    private(set) var active = false
    private(set) var mode: AwakeMode = .both
    private var expiresAt: Date?
    private var expiryTimer: Timer?

    private var sampleTimer: Timer?
    private var menuBarAnimTimer: Timer?
    private var menuBarPhase: Double = 0
    private var lastMenuBarTick: CFAbsoluteTime = CFAbsoluteTimeGetCurrent()
    private var lastDisplayedFrame: Int = -1

    private let runningFrames = DogImageFactory.runningFrames()
    private let sleepingFrames = DogImageFactory.sleepingFrames()

    override init() {
        statusItem = NSStatusBar.system.statusItem(withLength: 28)
        statusItem.autosaveName = "com.yanguangjie.awaitdog.statusItem"
        statusItem.isVisible = true
        super.init()

        if let button = statusItem.button {
            button.image = sleepingFrames[0]
            button.imagePosition = .imageOnly
            button.toolTip = "AwaitDog: Sleeping (inactive)"
        }
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu

        panelController.onEnable = { [weak self] seconds in
            guard let self else { return }
            self.setActive(durationSeconds: seconds, mode: self.mode)
        }
        panelController.onDisable = { [weak self] in
            self?.setInactive()
        }
        panelController.onModeChange = { [weak self] newMode in
            self?.setModeOnly(newMode)
        }
        panelController.onQuit = {
            NSApp.terminate(nil)
        }
    }

    func start(showPanelOnLaunch: Bool) {
        systemMonitor.prime()
        let t = Timer(timeInterval: SystemMonitor.sampleInterval, repeats: true) { [weak self] _ in
            guard let self else { return }
            self.systemMonitor.sample()
            self.updateUI()
        }
        RunLoop.main.add(t, forMode: .common)
        sampleTimer = t

        updateUI()
        startMenuBarSleepBreathing()

        if let dir = ProcessInfo.processInfo.environment["AWAITDOG_EXPORT_FRAMES"]
            ?? ProcessInfo.processInfo.environment["AWAKECAT_EXPORT_FRAMES"] {
            DogImageFactory.exportFrames(to: dir)
        }
        if showPanelOnLaunch {
            showPanel()
        }
        if let panelOut = ProcessInfo.processInfo.environment["AWAITDOG_EXPORT_PANEL"] {
            // Collect ~4.5s of 4Hz samples (~18 points) so the live curves show rich flowing history
            DispatchQueue.main.asyncAfter(deadline: .now() + 4.5) { [weak self] in
                guard let self else { return }
                self.updateUI()
                self.panelController.exportSnapshot(to: panelOut)
            }
        }
    }

    func showPanel() {
        updateUI()
        panelController.show(near: statusItem.button?.window)
    }

    func shutdown() {
        expiryTimer?.invalidate()
        sampleTimer?.invalidate()
        stopMenuBarAnimation()
        panelController.shutdown()
        power.release()
    }

    // MARK: - Command handling

    func handle(_ cmd: AwakeCommand) -> AwakeStatus {
        switch cmd.command {
        case .on:
            setActive(durationSeconds: cmd.durationSeconds, mode: cmd.mode)
            return snapshot(ok: true, message: active ? nil : "Failed to create power assertion")
        case .off:
            setInactive()
            return snapshot(ok: true)
        case .toggle:
            if active {
                setInactive()
            } else {
                setActive(durationSeconds: cmd.durationSeconds, mode: cmd.mode)
            }
            return snapshot(ok: true)
        case .show:
            showPanel()
            return snapshot(ok: true)
        case .status, .ping:
            return snapshot(ok: true)
        case .quit:
            shutdown()
            return snapshot(ok: true, message: "Quitting")
        }
    }

    func snapshot(ok: Bool, message: String? = nil) -> AwakeStatus {
        let s = systemMonitor.snapshot
        func round1(_ v: Double) -> Double { (v * 10).rounded() / 10 }
        return AwakeStatus(
            ok: ok,
            active: active,
            mode: mode,
            remainingSeconds: remainingSeconds,
            cpuPercent: round1(s.cpuPercent),
            gpuPercent: round1(s.gpuPercent),
            memoryPercent: round1(s.memoryPercent),
            memoryUsedGB: round1(s.memoryUsedGB),
            memoryTotalGB: round1(s.memoryTotalGB),
            version: awaitDogVersion,
            message: message
        )
    }

    var remainingSeconds: Int? {
        guard active, let expiresAt else { return nil }
        return max(0, Int(expiresAt.timeIntervalSinceNow.rounded()))
    }

    // MARK: - State

    private func setActive(durationSeconds: Int?, mode newMode: AwakeMode) {
        mode = newMode
        active = true
        power.apply(mode: mode)
        expiryTimer?.invalidate()
        if let durationSeconds, durationSeconds > 0 {
            expiresAt = Date().addingTimeInterval(TimeInterval(durationSeconds))
            let t = Timer(timeInterval: TimeInterval(durationSeconds), repeats: false) { [weak self] _ in
                self?.setInactive()
            }
            RunLoop.main.add(t, forMode: .common)
            expiryTimer = t
        } else {
            expiresAt = nil
        }
        updateUI()
        stopMenuBarAnimation()
        startMenuBarRunningAnimation()
    }

    private func setInactive() {
        active = false
        expiresAt = nil
        expiryTimer?.invalidate()
        expiryTimer = nil
        power.release()
        stopMenuBarAnimation()
        lastDisplayedFrame = -1
        statusItem.button?.image = sleepingFrames[0]
        startMenuBarSleepBreathing()
        updateUI()
    }

    private func setModeOnly(_ newMode: AwakeMode) {
        mode = newMode
        if active {
            power.apply(mode: mode)
        }
        updateUI()
    }

    // MARK: - Smooth Menu Bar Animations (24 FPS running + gentle 3.2 FPS sleeping breath)

    private func startMenuBarRunningAnimation() {
        guard menuBarAnimTimer == nil else { return }
        lastMenuBarTick = CFAbsoluteTimeGetCurrent()
        lastDisplayedFrame = -1
        let timer = Timer(timeInterval: 1.0 / 24.0, repeats: true) { [weak self] _ in
            guard let self, self.active else { return }
            let now = CFAbsoluteTimeGetCurrent()
            let dt = min(0.1, max(0.001, now - self.lastMenuBarTick))
            self.lastMenuBarTick = now

            let cps = CPUSpeed.cyclesPerSecond(cpuPercent: self.systemMonitor.snapshot.cpuPercent)
            self.menuBarPhase += dt * cps * 2.0 * Double.pi
            if self.menuBarPhase >= 2.0 * Double.pi {
                self.menuBarPhase.formTruncatingRemainder(dividingBy: 2.0 * Double.pi)
            }

            let count = self.runningFrames.count
            let idx = Int((self.menuBarPhase / (2.0 * Double.pi)) * Double(count)) % count
            if idx != self.lastDisplayedFrame {
                self.lastDisplayedFrame = idx
                self.statusItem.button?.image = self.runningFrames[idx]
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        menuBarAnimTimer = timer
    }

    private func startMenuBarSleepBreathing() {
        guard menuBarAnimTimer == nil, !active else { return }
        lastMenuBarTick = CFAbsoluteTimeGetCurrent()
        menuBarPhase = 0
        lastDisplayedFrame = 0
        // Serene ~3.2 FPS breathing cadence (~2.5s per full calm breath, <0.5% CPU)
        let timer = Timer(timeInterval: 0.31, repeats: true) { [weak self] _ in
            guard let self, !self.active else { return }
            let count = self.sleepingFrames.count
            let idx = (self.lastDisplayedFrame + 1) % count
            self.lastDisplayedFrame = idx
            self.statusItem.button?.image = self.sleepingFrames[idx]
        }
        RunLoop.main.add(timer, forMode: .common)
        menuBarAnimTimer = timer
    }

    private func stopMenuBarAnimation() {
        menuBarAnimTimer?.invalidate()
        menuBarAnimTimer = nil
    }

    private func updateUI() {
        let s = systemMonitor.snapshot
        let cpu = Int(s.cpuPercent.rounded())
        let gpu = Int(s.gpuPercent.rounded())
        let mem = Int(s.memoryPercent.rounded())
        let remText = remainingSeconds.map(formatRemaining)

        if let button = statusItem.button {
            let stats = "CPU \(cpu)% · GPU \(gpu)% · MEM \(mem)%"
            if active {
                if let remText {
                    button.toolTip = "AwaitDog: Awake · \(remText) left · \(stats)"
                } else {
                    button.toolTip = "AwaitDog: Awake · \(stats)"
                }
            } else {
                button.toolTip = "AwaitDog: Sleeping · \(stats)"
            }
        }
        panelController.update(
            active: active,
            mode: mode,
            remainingText: remText,
            monitor: systemMonitor
        )
    }

    private func formatRemaining(_ seconds: Int) -> String {
        if seconds >= 3600 {
            return String(format: "%d:%02d:%02d", seconds / 3600, (seconds % 3600) / 60, seconds % 60)
        }
        return String(format: "%02d:%02d", seconds / 60, seconds % 60)
    }

    // MARK: - Menu

    func menuWillOpen(_ menu: NSMenu) {
        menu.removeAllItems()
        let title: String
        if active, let remaining = remainingSeconds {
            title = "🐶 Awake · \(formatRemaining(remaining)) left"
        } else if active {
            title = "🐶 Awake (Indefinite)"
        } else {
            title = "😴 Sleeping (Inactive)"
        }
        let s = systemMonitor.snapshot
        menu.addItem(NSMenuItem(title: title, action: nil, keyEquivalent: ""))
        menu.addItem(NSMenuItem(
            title: String(format: "CPU %.0f%% · GPU %.0f%%", s.cpuPercent, s.gpuPercent),
            action: nil,
            keyEquivalent: ""
        ))
        menu.addItem(NSMenuItem(
            title: String(format: "Memory %.0f%% (%.1f / %.0f GB)", s.memoryPercent, s.memoryUsedGB, s.memoryTotalGB),
            action: nil,
            keyEquivalent: ""
        ))
        menu.addItem(.separator())

        menu.addItem(item("Keep Awake (Indefinite)", action: #selector(menuEnableForever), state: active && expiresAt == nil))
        menu.addItem(item("Keep Awake for 30 min", action: #selector(menuEnable30m), state: false))
        menu.addItem(item("Keep Awake for 2 hours", action: #selector(menuEnable2h), state: false))
        menu.addItem(item("Keep Awake for 8 hours", action: #selector(menuEnable8h), state: false))
        menu.addItem(item("Turn Off Keep-Awake", action: #selector(menuDisable), state: !active))
        menu.addItem(.separator())

        let modeMenu = NSMenu(title: "Mode")
        modeMenu.addItem(item("System + Display (Recommended)", action: #selector(menuModeBoth), state: mode == .both))
        modeMenu.addItem(item("System Only (Display can sleep)", action: #selector(menuModeSystem), state: mode == .systemOnly))
        modeMenu.addItem(item("Display Only", action: #selector(menuModeDisplay), state: mode == .displayOnly))
        let modeItem = NSMenuItem(title: "Mode", action: nil, keyEquivalent: "")
        modeItem.submenu = modeMenu
        menu.addItem(modeItem)
        menu.addItem(.separator())

        menu.addItem(item("Show Control Panel", action: #selector(menuShowPanel), state: false))
        menu.addItem(item("Quit AwaitDog", action: #selector(menuQuit), state: false, keyEquivalent: "q"))
    }

    private func item(_ title: String, action: Selector, state: Bool, keyEquivalent: String = "") -> NSMenuItem {
        let menuItem = NSMenuItem(title: title, action: action, keyEquivalent: keyEquivalent)
        menuItem.target = self
        menuItem.state = state ? .on : .off
        return menuItem
    }

    @objc private func menuEnableForever() { setActive(durationSeconds: nil, mode: mode) }
    @objc private func menuEnable30m() { setActive(durationSeconds: 30 * 60, mode: mode) }
    @objc private func menuEnable2h() { setActive(durationSeconds: 2 * 3600, mode: mode) }
    @objc private func menuEnable8h() { setActive(durationSeconds: 8 * 3600, mode: mode) }
    @objc private func menuDisable() { setInactive() }
    @objc private func menuModeBoth() { setModeOnly(.both) }
    @objc private func menuModeSystem() { setModeOnly(.systemOnly) }
    @objc private func menuModeDisplay() { setModeOnly(.displayOnly) }
    @objc private func menuShowPanel() { showPanel() }
    @objc private func menuQuit() { NSApp.terminate(nil) }
}
