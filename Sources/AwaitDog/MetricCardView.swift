import AppKit

/// Compact live telemetry card showing a metric label, tabular numeric readout,
/// and a smooth 60-second scrolling area curve (0–100%).
final class MetricCardView: NSView {
    private let title: String
    private let accentColor: NSColor

    private var values: [Double] = []
    private var capacity: Int = 60
    private var primaryText: String = "0%"
    private var secondaryText: String = ""

    init(frame: NSRect, title: String, accentColor: NSColor) {
        self.title = title
        self.accentColor = accentColor
        super.init(frame: frame)
        wantsLayer = false
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(values: [Double], capacity: Int, primaryText: String, secondaryText: String = "") {
        self.values = values
        self.capacity = max(2, capacity)
        self.primaryText = primaryText
        self.secondaryText = secondaryText
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }

        let bounds = self.bounds
        let cardPath = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 8, yRadius: 8)

        // Adaptive card surface & hairline border
        NSColor.controlBackgroundColor.withAlphaComponent(0.65).setFill()
        cardPath.fill()
        NSColor.separatorColor.withAlphaComponent(0.45).setStroke()
        cardPath.lineWidth = 1.0
        cardPath.stroke()

        // Top header row: colored dot + title (left) + numeric readout (right)
        let topY = bounds.height - 20
        let dotRect = NSRect(x: 10, y: topY + 3, width: 7, height: 7)
        accentColor.setFill()
        NSBezierPath(ovalIn: dotRect).fill()

        let titleAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 11, weight: .semibold),
            .foregroundColor: NSColor.labelColor,
        ]
        (title as NSString).draw(at: NSPoint(x: 22, y: topY), withAttributes: titleAttrs)

        let primaryAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .semibold),
            .foregroundColor: NSColor.labelColor,
        ]
        let primarySize = (primaryText as NSString).size(withAttributes: primaryAttrs)
        let primaryX = bounds.width - 10 - primarySize.width
        (primaryText as NSString).draw(at: NSPoint(x: primaryX, y: topY - 1), withAttributes: primaryAttrs)

        if !secondaryText.isEmpty {
            let secAttrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.monospacedDigitSystemFont(ofSize: 10.5, weight: .regular),
                .foregroundColor: NSColor.secondaryLabelColor,
            ]
            let secSize = (secondaryText as NSString).size(withAttributes: secAttrs)
            (secondaryText as NSString).draw(at: NSPoint(x: primaryX - secSize.width - 6, y: topY), withAttributes: secAttrs)
        }

        // Chart plot rect
        let plot = NSRect(x: 10, y: 7, width: bounds.width - 20, height: bounds.height - 31)
        guard plot.width > 10, plot.height > 8 else { return }

        // Subtle chart backdrop + 50% dashed reference line
        ctx.saveGState()
        let plotClip = NSBezierPath(roundedRect: plot, xRadius: 4, yRadius: 4)
        NSColor.textBackgroundColor.withAlphaComponent(0.35).setFill()
        plotClip.fill()
        plotClip.addClip()

        let midY = plot.minY + plot.height * 0.5
        let gridPath = NSBezierPath()
        gridPath.move(to: NSPoint(x: plot.minX, y: midY))
        gridPath.line(to: NSPoint(x: plot.maxX, y: midY))
        NSColor.separatorColor.withAlphaComponent(0.35).setStroke()
        gridPath.lineWidth = 0.75
        let dash: [CGFloat] = [2.5, 2.5]
        gridPath.setLineDash(dash, count: 2, phase: 0)
        gridPath.stroke()

        // Plot right-aligned time series (latest value at right edge, inset so live dot never clips)
        if !values.isEmpty {
            let count = values.count
            let insetX: CGFloat = 4.5
            let insetY: CGFloat = 4.5
            let usableW = max(1, plot.width - insetX * 2)
            let usableH = max(1, plot.height - insetY * 2)
            let stepX = usableW / CGFloat(max(1, capacity - 1))
            let startX = (plot.maxX - insetX) - CGFloat(count - 1) * stepX
            let baseY = plot.minY + insetY

            var points: [NSPoint] = []
            points.reserveCapacity(count)
            for (i, raw) in values.enumerated() {
                let pct = min(100.0, max(0.0, raw)) / 100.0
                let x = startX + CGFloat(i) * stepX
                let y = baseY + CGFloat(pct) * usableH
                points.append(NSPoint(x: x, y: y))
            }

            let linePath = smoothPath(through: points)

            // Vertical gradient fill under curve
            if points.count >= 2 {
                let fillPath = linePath.copy() as! NSBezierPath
                fillPath.line(to: NSPoint(x: points.last!.x, y: plot.minY))
                fillPath.line(to: NSPoint(x: points.first!.x, y: plot.minY))
                fillPath.close()

                ctx.saveGState()
                fillPath.addClip()
                let gradient = NSGradient(
                    starting: accentColor.withAlphaComponent(0.32),
                    ending: accentColor.withAlphaComponent(0.02)
                )
                gradient?.draw(in: plot, angle: -90)
                ctx.restoreGState()
            }

            // Crisp curve stroke
            accentColor.setStroke()
            linePath.lineWidth = 1.75
            linePath.lineCapStyle = .round
            linePath.lineJoinStyle = .round
            linePath.stroke()

            // Live current-value dot at right edge
            if let last = points.last {
                let halo = NSRect(x: last.x - 3.8, y: last.y - 3.8, width: 7.6, height: 7.6)
                accentColor.withAlphaComponent(0.28).setFill()
                NSBezierPath(ovalIn: halo).fill()

                let dot = NSRect(x: last.x - 2.2, y: last.y - 2.2, width: 4.4, height: 4.4)
                accentColor.setFill()
                NSBezierPath(ovalIn: dot).fill()
            }
        }
        ctx.restoreGState()
    }

    /// Catmull-Rom / midpoint quadratic smoothing so the 1Hz sparkline flows naturally without overshoot.
    private func smoothPath(through points: [NSPoint]) -> NSBezierPath {
        let path = NSBezierPath()
        guard let first = points.first else { return path }
        path.move(to: first)
        if points.count == 1 {
            path.line(to: NSPoint(x: first.x + 0.1, y: first.y))
            return path
        }
        if points.count == 2 {
            path.line(to: points[1])
            return path
        }
        for i in 1..<points.count {
            let prev = points[i - 1]
            let curr = points[i]
            let mid = NSPoint(x: (prev.x + curr.x) * 0.5, y: (prev.y + curr.y) * 0.5)
            if i == 1 {
                path.line(to: mid)
            } else {
                path.curve(to: mid, controlPoint1: prev, controlPoint2: prev)
            }
        }
        path.line(to: points.last!)
        return path
    }
}
