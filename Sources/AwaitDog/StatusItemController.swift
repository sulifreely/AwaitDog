import AppKit
import AwaitDogCore

/// Coordinates menu bar status item, keep-awake state machine, animation, live telemetry, menu, and control panel.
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
    private var animTimer: Timer?
    private var frameIndex = 0
    private let runningFrames = DogImageFactory.runningFrames()
    private let sleepingImage = DogImageFactory.sleepingFrame()

    override init() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.autosaveName = "com.yanguangjie.awaitdog.statusItem"
        statusItem.isVisible = true
        super.init()

        if let button = statusItem.button {
            button.image = sleepingImage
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
        let t = Timer(timeInterval: 1.0, repeats: true) { [weak self] _ in
            guard let self else { return }
            self.systemMonitor.sample()
            self.updateUI()
        }
        RunLoop.main.add(t, forMode: .common)
        sampleTimer = t

        updateUI()
        scheduleNextFrame(immediate: true)

        if let dir = ProcessInfo.processInfo.environment["AWAITDOG_EXPORT_FRAMES"]
            ?? ProcessInfo.processInfo.environment["AWAKECAT_EXPORT_FRAMES"] {
            DogImageFactory.exportFrames(to: dir)
        }
        if showPanelOnLaunch {
            showPanel()
        }
        if let panelOut = ProcessInfo.processInfo.environment["AWAITDOG_EXPORT_PANEL"] {
            // Collect several real samples first so the live curves are clearly visible in the snapshot
            DispatchQueue.main.asyncAfter(deadline: .now() + 3.2) { [weak self] in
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
        animTimer?.invalidate()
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
        frameIndex = 0
        updateUI()
        scheduleNextFrame(immediate: true)
    }

    private func setInactive() {
        active = false
        expiresAt = nil
        expiryTimer?.invalidate()
        expiryTimer = nil
        power.release()
        statusItem.button?.image = sleepingImage
        updateUI()
    }

    private func setModeOnly(_ newMode: AwakeMode) {
        mode = newMode
        if active {
            power.apply(mode: mode)
        }
        updateUI()
    }

    // MARK: - Animation & UI sync

    private func scheduleNextFrame(immediate: Bool) {
        animTimer?.invalidate()
        let interval = active ? CPUSpeed.frameInterval(cpuPercent: systemMonitor.snapshot.cpuPercent) : 0.5
        let delay = immediate ? 0.0 : interval
        let t = Timer(timeInterval: delay, repeats: false) { [weak self] _ in
            guard let self else { return }
            if self.active {
                self.frameIndex = (self.frameIndex + 1) % self.runningFrames.count
                self.statusItem.button?.image = self.runningFrames[self.frameIndex]
            } else {
                self.statusItem.button?.image = self.sleepingImage
            }
            self.panelController.updateFrame(active: self.active, frameIndex: self.frameIndex)
            self.scheduleNextFrame(immediate: false)
        }
        RunLoop.main.add(t, forMode: .common)
        animTimer = t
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
            monitor: systemMonitor,
            frameIndex: frameIndex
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
