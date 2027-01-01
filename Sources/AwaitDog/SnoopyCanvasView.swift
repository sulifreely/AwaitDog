import AppKit
import AwaitDogCore

/// Dedicated 60 FPS vector canvas for Snoopy inside the Control Panel.
/// Advances continuous stride phase smoothly according to EMA-smoothed CPU usage,
/// with occasional joyful eye blinks while running and gentle breathing + floating Zzz while sleeping.
final class SnoopyCanvasView: NSView {
    private var active: Bool = false
    private var targetCPU: Double = 0
    private var smoothedCPU: Double = 0

    private var phase: Double = 0.95
    private var zCycle: Double = 0
    private var blinkCooldown: Double = 3.2
    private var blinkTimer: Double = 0

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func setState(active: Bool, cpuPercent: Double) {
        self.active = active
        self.targetCPU = min(100, max(0, cpuPercent))
    }

    /// Advance animation by `dt` seconds (called at 60 FPS while panel is visible).
    func tick(dt: Double) {
        let clampedDT = min(0.05, max(0.001, dt))
        // Smooth CPU transitions so running cadence accelerates/decelerates organically
        let alpha = 1.0 - exp(-clampedDT * 4.0)
        smoothedCPU += (targetCPU - smoothedCPU) * alpha

        if active {
            let cps = CPUSpeed.cyclesPerSecond(cpuPercent: smoothedCPU)
            phase += clampedDT * cps * 2.0 * Double.pi
            if phase >= 2.0 * Double.pi {
                phase.formTruncatingRemainder(dividingBy: 2.0 * Double.pi)
            }

            // Natural blink every ~3.5-5 seconds
            if blinkTimer > 0 {
                blinkTimer = max(0, blinkTimer - clampedDT)
            } else {
                blinkCooldown -= clampedDT
                if blinkCooldown <= 0 {
                    blinkTimer = 0.14
                    blinkCooldown = 3.8 + Double.random(in: 0...2.0)
                }
            }
        } else {
            // Serene natural resting breath (~2.6s per full inhale-exhale cycle)
            phase += clampedDT * 0.38 * 2.0 * Double.pi
            if phase >= 2.0 * Double.pi {
                phase.formTruncatingRemainder(dividingBy: 2.0 * Double.pi)
            }
            zCycle += clampedDT * 0.34
            if zCycle >= 100.0 { zCycle = 0 }
        }

        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard let ctx = NSGraphicsContext.current else { return }
        let blink = blinkTimer > 0 ? sin((blinkTimer / 0.14) * Double.pi) : 0
        DogImageFactory.drawPanelBadge(
            in: ctx,
            rect: bounds,
            active: active,
            phase: phase,
            speedRatio: smoothedCPU / 100.0,
            blinkProgress: blink,
            zCycle: zCycle
        )
    }
}
