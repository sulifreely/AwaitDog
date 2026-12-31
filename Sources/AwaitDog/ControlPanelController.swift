import AppKit
import AwaitDogCore

/// Floating control panel shown when launching or reopening AwaitDog.app.
/// Closing this panel keeps AwaitDog running in the menu bar; click Quit to exit completely.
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

    private var currentActive = false
    private let panelRunningFrames = (0..<5).map { DogImageFactory.panelDogImage(active: true, frameIndex: $0) }
    private let panelSleepingImage = DogImageFactory.panelDogImage(active: false, frameIndex: 0)

    override init() {
        panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 340, height: 248),
            styleMask: [.titled, .closable, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        super.init()

        panel.title = "AwaitDog"
        panel.isFloatingPanel = true
        panel.level = .floating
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

    func update(active: Bool, mode: AwakeMode, remainingText: String?, cpuPercent: Double, frameIndex: Int) {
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

        let cpu = Int(cpuPercent.rounded())
        detailLabel.stringValue = "CPU \(cpu)% · Mode: \(mode.displayName)"

        switch mode {
        case .both: modeControl.selectedSegment = 0
        case .systemOnly: modeControl.selectedSegment = 1
        case .displayOnly: modeControl.selectedSegment = 2
        }
    }

    func updateFrame(active: Bool, frameIndex: Int) {
        guard panel.isVisible else { return }
        dogView.image = active
            ? panelRunningFrames[frameIndex % panelRunningFrames.count]
            : panelSleepingImage
    }

    // MARK: - UI Layout

    private func buildUI() {
        let root = NSView(frame: NSRect(x: 0, y: 0, width: 340, height: 248))
        panel.contentView = root

        // Header: dog animation + live status
        dogView.frame = NSRect(x: 18, y: 170, width: 68, height: 68)
        dogView.imageScaling = .scaleProportionallyUpOrDown
        dogView.image = panelSleepingImage
        root.addSubview(dogView)

        statusLabel.frame = NSRect(x: 98, y: 206, width: 224, height: 22)
        statusLabel.font = .systemFont(ofSize: 15, weight: .semibold)
        statusLabel.lineBreakMode = .byTruncatingTail
        root.addSubview(statusLabel)

        detailLabel.frame = NSRect(x: 98, y: 184, width: 224, height: 18)
        detailLabel.font = .systemFont(ofSize: 12)
        detailLabel.textColor = .secondaryLabelColor
        detailLabel.lineBreakMode = .byTruncatingTail
        root.addSubview(detailLabel)

        // Primary toggle button
        toggleButton.frame = NSRect(x: 18, y: 132, width: 304, height: 32)
        toggleButton.bezelStyle = .rounded
        toggleButton.keyEquivalent = "\r"
        toggleButton.target = self
        toggleButton.action = #selector(didClickToggle)
        root.addSubview(toggleButton)

        // Preset duration buttons
        let durations: [(String, Int)] = [("30 min", 1800), ("2 hours", 7200), ("8 hours", 28800)]
        let btnW: CGFloat = 96
        let gap: CGFloat = 8
        for (i, (title, secs)) in durations.enumerated() {
            let b = NSButton(title: title, target: self, action: #selector(didClickPreset(_:)))
            b.tag = secs
            b.bezelStyle = .rounded
            b.frame = NSRect(x: 18 + CGFloat(i) * (btnW + gap), y: 94, width: btnW, height: 28)
            root.addSubview(b)
        }

        // Assertion mode selector
        modeControl.frame = NSRect(x: 18, y: 54, width: 304, height: 26)
        modeControl.segmentStyle = .rounded
        modeControl.target = self
        modeControl.action = #selector(didChangeMode)
        modeControl.selectedSegment = 0
        root.addSubview(modeControl)

        // Footer: hint + Quit
        let sep = NSBox(frame: NSRect(x: 18, y: 42, width: 304, height: 1))
        sep.boxType = .separator
        root.addSubview(sep)

        let hint = NSTextField(labelWithString: "Stays in the menu bar when closed")
        hint.frame = NSRect(x: 18, y: 14, width: 204, height: 18)
        hint.font = .systemFont(ofSize: 11)
        hint.textColor = .tertiaryLabelColor
        root.addSubview(hint)

        let quitBtn = NSButton(title: "Quit AwaitDog", target: self, action: #selector(didClickQuit))
        quitBtn.bezelStyle = .rounded
        quitBtn.controlSize = .small
        quitBtn.frame = NSRect(x: 222, y: 11, width: 100, height: 24)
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
