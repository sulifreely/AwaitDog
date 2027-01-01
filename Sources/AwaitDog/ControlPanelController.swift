import AppKit
import AwaitDogCore

/// Control panel shown when launching or reopening AwaitDog.app.
/// Displays keep-awake controls plus real-time CPU, GPU, and Memory numbers & 60s curves.
/// Closing this window keeps AwaitDog running in the Dock and menu bar; click Quit to exit completely.
final class ControlPanelController: NSObject {
    var onEnable: ((Int?) -> Void)?
    var onDisable: (() -> Void)?
    var onModeChange: ((AwakeMode) -> Void)?
    var onQuit: (() -> Void)?

    private let panel: NSPanel
    private let dogView = NSImageView()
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
    private let panelRunningFrames = (0..<5).map { DogImageFactory.panelDogImage(active: true, frameIndex: $0) }
    private let panelSleepingImage = DogImageFactory.panelDogImage(active: false, frameIndex: 0)

    private static let panelWidth: CGFloat = 360
    private static let panelHeight: CGFloat = 472

    override init() {
        panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: Self.panelWidth, height: Self.panelHeight),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        super.init()

        panel.title = "AwaitDog"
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
    }

    func update(
        active: Bool,
        mode: AwakeMode,
        remainingText: String?,
        monitor: SystemMonitor,
        frameIndex: Int
    ) {
        currentActive = active
        dogView.image = active
            ? panelRunningFrames[frameIndex % panelRunningFrames.count]
            : panelSleepingImage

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

        let snap = monitor.snapshot
        cpuCard.update(
            values: monitor.cpuHistory.values,
            capacity: monitor.cpuHistory.capacity,
            primaryText: String(format: "%.0f%%", snap.cpuPercent),
            secondaryText: String(format: "Peak %.0f%%", monitor.cpuHistory.peak)
        )
        gpuCard.update(
            values: monitor.gpuHistory.values,
            capacity: monitor.gpuHistory.capacity,
            primaryText: String(format: "%.0f%%", snap.gpuPercent),
            secondaryText: String(format: "Peak %.0f%%", monitor.gpuHistory.peak)
        )
        memCard.update(
            values: monitor.memoryHistory.values,
            capacity: monitor.memoryHistory.capacity,
            primaryText: String(format: "%.0f%%", snap.memoryPercent),
            secondaryText: String(format: "%.1f / %.0f GB", snap.memoryUsedGB, snap.memoryTotalGB)
        )
    }

    func updateFrame(active: Bool, frameIndex: Int) {
        guard panel.isVisible else { return }
        dogView.image = active
            ? panelRunningFrames[frameIndex % panelRunningFrames.count]
            : panelSleepingImage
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

    // MARK: - UI Layout (top-down coordinates converted to bottom-left AppKit Y)

    private func buildUI() {
        let w = Self.panelWidth
        let h = Self.panelHeight
        let pad: CGFloat = 18
        let innerW = w - pad * 2

        let root = NSView(frame: NSRect(x: 0, y: 0, width: w, height: h))
        panel.contentView = root

        // 1. Header: Snoopy animation + status
        dogView.frame = NSRect(x: pad, y: h - 82, width: 68, height: 68)
        dogView.imageScaling = .scaleProportionallyUpOrDown
        dogView.image = panelSleepingImage
        root.addSubview(dogView)

        statusLabel.frame = NSRect(x: pad + 78, y: h - 44, width: innerW - 78, height: 22)
        statusLabel.font = .systemFont(ofSize: 15, weight: .semibold)
        statusLabel.lineBreakMode = .byTruncatingTail
        root.addSubview(statusLabel)

        detailLabel.frame = NSRect(x: pad + 78, y: h - 66, width: innerW - 78, height: 18)
        detailLabel.font = .systemFont(ofSize: 12)
        detailLabel.textColor = .secondaryLabelColor
        detailLabel.lineBreakMode = .byTruncatingTail
        root.addSubview(detailLabel)

        // 2. Keep-Awake Controls
        toggleButton.frame = NSRect(x: pad, y: h - 122, width: innerW, height: 32)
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
            b.frame = NSRect(x: pad + CGFloat(i) * (btnW + gap), y: h - 158, width: btnW, height: 28)
            root.addSubview(b)
        }

        modeControl.frame = NSRect(x: pad, y: h - 194, width: innerW, height: 26)
        modeControl.segmentStyle = .rounded
        modeControl.target = self
        modeControl.action = #selector(didChangeMode)
        modeControl.selectedSegment = 0
        root.addSubview(modeControl)

        // 3. Live System Monitor Section (CPU / GPU / Memory cards with 60s curves)
        let sepTop = NSBox(frame: NSRect(x: pad, y: h - 208, width: innerW, height: 1))
        sepTop.boxType = .separator
        root.addSubview(sepTop)

        let sectionLabel = NSTextField(labelWithString: "LIVE MONITOR · 60s")
        sectionLabel.frame = NSRect(x: pad, y: h - 230, width: innerW, height: 16)
        sectionLabel.font = .systemFont(ofSize: 10.5, weight: .semibold)
        sectionLabel.textColor = .secondaryLabelColor
        root.addSubview(sectionLabel)

        let cardH: CGFloat = 58
        let cardGap: CGFloat = 8
        cpuCard.frame = NSRect(x: pad, y: h - 236 - cardH, width: innerW, height: cardH)
        gpuCard.frame = NSRect(x: pad, y: h - 236 - cardH * 2 - cardGap, width: innerW, height: cardH)
        memCard.frame = NSRect(x: pad, y: h - 236 - cardH * 3 - cardGap * 2, width: innerW, height: cardH)
        root.addSubview(cpuCard)
        root.addSubview(gpuCard)
        root.addSubview(memCard)

        // 4. Footer: hint + Quit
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
