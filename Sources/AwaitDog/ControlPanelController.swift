import AppKit
import AwaitDogCore

/// 60 FPS Control Panel shown when launching or reopening AwaitDog.app.
/// Runs a display-rate 60 FPS animation loop ONLY while visible (auto-stops when closed for zero background overhead).
final class ControlPanelController: NSObject, NSWindowDelegate {
    var onEnable: ((Int?) -> Void)?
    var onDisable: (() -> Void)?
    var onModeChange: ((AwakeMode) -> Void)?
    var onQuit: (() -> Void)?

    private let panel: NSPanel
    private let snoopyView = SnoopyCanvasView(frame: .zero)
    private let statusLabel = NSTextField(labelWithString: "")
    private let detailLabel = NSTextField(labelWithString: "")
    private let toggleButton = NSButton(title: "", target: nil, action: nil)
    private let modeControl = NSSegmentedControl(labels: ["System + Display", "System Only", "Display Only"],
                                                 trackingMode: .selectOne,
                                                 target: nil,
                                                 action: nil)

    private let cpuCard = MetricCardView(
        frame: .zero,
        title: "CPU",
        accentColor: NSColor(calibratedRed: 0.23, green: 0.51, blue: 0.96, alpha: 1.0)
    )
    private let gpuCard = MetricCardView(
        frame: .zero,
        title: "GPU",
        accentColor: NSColor(calibratedRed: 0.96, green: 0.52, blue: 0.12, alpha: 1.0)
    )
    private let memCard = MetricCardView(
        frame: .zero,
        title: "MEMORY",
        accentColor: NSColor(calibratedRed: 0.08, green: 0.72, blue: 0.50, alpha: 1.0)
    )

    private var currentActive = false
    private var displayTimer: Timer?
    private var lastTickTime: CFAbsoluteTime = CFAbsoluteTimeGetCurrent()

    private static let panelWidth: CGFloat = 360
    private static let panelHeight: CGFloat = 478

    override init() {
        panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: Self.panelWidth, height: Self.panelHeight),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        super.init()

        panel.title = "AwaitDog"
        panel.delegate = self
        panel.isFloatingPanel = false
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        panel.center()

        buildUI()
    }

    var isVisible: Bool { panel.isVisible }

    func show(near statusButtonWindow: NSWindow? = nil) {
        let pSize = panel.frame.size
        if let btnWin = statusButtonWindow,
           let screen = btnWin.screen,
           btnWin.frame.width > 1,
           btnWin.frame.minY > screen.visibleFrame.midY {
            let btnFrame = btnWin.frame
            let vis = screen.visibleFrame
            var x = btnFrame.midX - pSize.width / 2
            x = min(max(x, vis.minX + 16), vis.maxX - pSize.width - 16)
            let y = min(btnFrame.minY - pSize.height - 8, vis.maxY - pSize.height - 16)
            panel.setFrameOrigin(NSPoint(x: x, y: max(y, vis.minY + 16)))
        } else if let screen = NSScreen.main ?? NSScreen.screens.first {
            let vis = screen.visibleFrame
            panel.setFrameOrigin(NSPoint(
                x: vis.maxX - pSize.width - 20,
                y: vis.maxY - pSize.height - 20
            ))
        }
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
        startDisplayLoop()
    }

    func shutdown() {
        stopDisplayLoop()
    }

    func windowWillClose(_ notification: Notification) {
        stopDisplayLoop()
    }

    func update(
        active: Bool,
        mode: AwakeMode,
        remainingText: String?,
        monitor: SystemMonitor
    ) {
        currentActive = active
        let snap = monitor.snapshot
        snoopyView.setState(active: active, cpuPercent: snap.cpuPercent)

        if active {
            if let rem = remainingText {
                statusLabel.stringValue = "Awake · \(rem) left"
            } else {
                statusLabel.stringValue = "Awake (Indefinite)"
            }
            toggleButton.title = "Turn Off Keep-Awake"
        } else {
            statusLabel.stringValue = "Sleeping (Inactive)"
            toggleButton.title = "Keep Awake (Indefinite)"
        }

        detailLabel.stringValue = "Mode: \(mode.displayName)"

        switch mode {
        case .both: modeControl.selectedSegment = 0
        case .systemOnly: modeControl.selectedSegment = 1
        case .displayOnly: modeControl.selectedSegment = 2
        }

        cpuCard.update(
            values: monitor.cpuHistory.values,
            capacity: monitor.cpuHistory.capacity,
            sampleInterval: SystemMonitor.sampleInterval,
            lastSampleTime: monitor.lastSampleTime,
            secondaryText: String(format: "Peak %.0f%%", monitor.cpuHistory.peak)
        )
        gpuCard.update(
            values: monitor.gpuHistory.values,
            capacity: monitor.gpuHistory.capacity,
            sampleInterval: SystemMonitor.sampleInterval,
            lastSampleTime: monitor.lastSampleTime,
            secondaryText: String(format: "Peak %.0f%%", monitor.gpuHistory.peak)
        )
        memCard.update(
            values: monitor.memoryHistory.values,
            capacity: monitor.memoryHistory.capacity,
            sampleInterval: SystemMonitor.sampleInterval,
            lastSampleTime: monitor.lastSampleTime,
            secondaryText: String(format: "%.1f / %.0f GB", snap.memoryUsedGB, snap.memoryTotalGB)
        )
    }

    /// Render the control panel content view to a PNG file for visual verification.
    func exportSnapshot(to path: String) {
        guard let contentView = panel.contentView else { return }
        contentView.layoutSubtreeIfNeeded()
        guard let rep = contentView.bitmapImageRepForCachingDisplay(in: contentView.bounds) else { return }
        contentView.cacheDisplay(in: contentView.bounds, to: rep)
        let img = NSImage(size: contentView.bounds.size)
        img.addRepresentation(rep)

        let outW = Int(contentView.bounds.width * 2)
        let outH = Int(contentView.bounds.height * 2)
        guard let flat = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: outW, pixelsHigh: outH,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .calibratedRGB, bytesPerRow: 0, bitsPerPixel: 0
        ) else { return }
        flat.size = contentView.bounds.size
        guard let ctx = NSGraphicsContext(bitmapImageRep: flat) else { return }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = ctx
        NSColor.windowBackgroundColor.setFill()
        contentView.bounds.fill()
        img.draw(in: contentView.bounds)
        ctx.flushGraphics()
        NSGraphicsContext.restoreGraphicsState()
        guard let png = flat.representation(using: .png, properties: [:]) else { return }
        try? png.write(to: URL(fileURLWithPath: path))
    }

    // MARK: - 60 FPS Display Loop (active only while panel is open)

    private func startDisplayLoop() {
        guard displayTimer == nil else { return }
        lastTickTime = CFAbsoluteTimeGetCurrent()
        let timer = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
            guard let self else { return }
            guard self.panel.isVisible else {
                self.stopDisplayLoop()
                return
            }
            let now = CFAbsoluteTimeGetCurrent()
            let dt = now - self.lastTickTime
            self.lastTickTime = now
            self.snoopyView.tick(dt: dt)
            self.cpuCard.tick(dt: dt)
            self.gpuCard.tick(dt: dt)
            self.memCard.tick(dt: dt)
        }
        RunLoop.main.add(timer, forMode: .common)
        displayTimer = timer
    }

    private func stopDisplayLoop() {
        displayTimer?.invalidate()
        displayTimer = nil
    }

    // MARK: - UI Layout

    private func buildUI() {
        let w = Self.panelWidth
        let h = Self.panelHeight
        let pad: CGFloat = 18
        let innerW = w - pad * 2

        let root = NSView(frame: NSRect(x: 0, y: 0, width: w, height: h))
        root.wantsLayer = true
        panel.contentView = root

        // 1. Header: 60 FPS Snoopy canvas + status
        snoopyView.frame = NSRect(x: pad, y: h - 84, width: 70, height: 70)
        root.addSubview(snoopyView)

        statusLabel.frame = NSRect(x: pad + 80, y: h - 44, width: innerW - 80, height: 22)
        statusLabel.font = .systemFont(ofSize: 15, weight: .semibold)
        statusLabel.lineBreakMode = .byTruncatingTail
        root.addSubview(statusLabel)

        detailLabel.frame = NSRect(x: pad + 80, y: h - 66, width: innerW - 80, height: 18)
        detailLabel.font = .systemFont(ofSize: 12)
        detailLabel.textColor = .secondaryLabelColor
        detailLabel.lineBreakMode = .byTruncatingTail
        root.addSubview(detailLabel)

        // 2. Keep-Awake Controls
        toggleButton.frame = NSRect(x: pad, y: h - 124, width: innerW, height: 32)
        toggleButton.bezelStyle = .rounded
        toggleButton.keyEquivalent = "\r"
        toggleButton.target = self
        toggleButton.action = #selector(didClickToggle)
        root.addSubview(toggleButton)

        let durations: [(String, Int)] = [("30 min", 1800), ("2 hours", 7200), ("8 hours", 28800)]
        let gap: CGFloat = 8
        let btnW = (innerW - gap * 2) / 3.0
        for (i, (title, secs)) in durations.enumerated() {
            let b = NSButton(title: title, target: self, action: #selector(didClickPreset(_:)))
            b.tag = secs
            b.bezelStyle = .rounded
            b.frame = NSRect(x: pad + CGFloat(i) * (btnW + gap), y: h - 160, width: btnW, height: 28)
            root.addSubview(b)
        }

        modeControl.frame = NSRect(x: pad, y: h - 196, width: innerW, height: 26)
        modeControl.segmentStyle = .rounded
        modeControl.target = self
        modeControl.action = #selector(didChangeMode)
        modeControl.selectedSegment = 0
        root.addSubview(modeControl)

        // 3. Live System Monitor Section (60 FPS scrolling curves)
        let sepTop = NSBox(frame: NSRect(x: pad, y: h - 210, width: innerW, height: 1))
        sepTop.boxType = .separator
        root.addSubview(sepTop)

        let sectionLabel = NSTextField(labelWithString: "LIVE MONITOR · 60s")
        sectionLabel.frame = NSRect(x: pad, y: h - 232, width: innerW, height: 16)
        sectionLabel.font = .systemFont(ofSize: 10.5, weight: .semibold)
        sectionLabel.textColor = .secondaryLabelColor
        root.addSubview(sectionLabel)

        let cardH: CGFloat = 60
        let cardGap: CGFloat = 8
        cpuCard.frame = NSRect(x: pad, y: h - 238 - cardH, width: innerW, height: cardH)
        gpuCard.frame = NSRect(x: pad, y: h - 238 - cardH * 2 - cardGap, width: innerW, height: cardH)
        memCard.frame = NSRect(x: pad, y: h - 238 - cardH * 3 - cardGap * 2, width: innerW, height: cardH)
        root.addSubview(cpuCard)
        root.addSubview(gpuCard)
        root.addSubview(memCard)

        // 4. Footer
        let sepBottom = NSBox(frame: NSRect(x: pad, y: 42, width: innerW, height: 1))
        sepBottom.boxType = .separator
        root.addSubview(sepBottom)

        let hint = NSTextField(labelWithString: "Stays in Dock & menu bar when closed")
        hint.frame = NSRect(x: pad, y: 14, width: innerW - 106, height: 18)
        hint.font = .systemFont(ofSize: 11)
        hint.textColor = .tertiaryLabelColor
        root.addSubview(hint)

        let quitBtn = NSButton(title: "Quit AwaitDog", target: self, action: #selector(didClickQuit))
        quitBtn.bezelStyle = .rounded
        quitBtn.controlSize = .small
        quitBtn.frame = NSRect(x: w - pad - 100, y: 11, width: 100, height: 24)
        root.addSubview(quitBtn)
    }

    @objc private func didClickToggle() {
        if currentActive {
            onDisable?()
        } else {
            onEnable?(nil)
        }
    }

    @objc private func didClickPreset(_ sender: NSButton) {
        onEnable?(sender.tag)
    }

    @objc private func didChangeMode() {
        switch modeControl.selectedSegment {
        case 1: onModeChange?(.systemOnly)
        case 2: onModeChange?(.displayOnly)
        default: onModeChange?(.both)
        }
    }

    @objc private func didClickQuit() {
        onQuit?()
    }
}
