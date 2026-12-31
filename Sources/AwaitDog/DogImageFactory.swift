import AppKit

/// Snoopy-inspired vector renderer for AwaitDog:
/// - 5 running frames (jogging Snoopy with orange headband, fluttering dark ears, big snout, striped foot sole)
/// - 1 sleeping frame (classic Snoopy lying on his back with Zzz)
/// - Retina menu bar template icons (auto-adapts to macOS Light & Dark menu bar)
/// - Full-color control panel animation & native macOS AppIcon.icns
enum DogImageFactory {
    /// Menu bar icon size in points (compact, balanced for macOS 22pt menu bar).
    static let size = NSSize(width: 24, height: 20)

    private static let inkColor = NSColor(calibratedRed: 0.16, green: 0.15, blue: 0.14, alpha: 1.0)
    private static let headbandOrange = NSColor(calibratedRed: 0.96, green: 0.52, blue: 0.12, alpha: 1.0)
    private static let paperWhite = NSColor(calibratedRed: 0.99, green: 0.99, blue: 0.98, alpha: 1.0)

    // MARK: - Public API

    static func runningFrames() -> [NSImage] {
        (0..<5).map(runningFrame)
    }

    static func runningFrame(_ index: Int) -> NSImage {
        makeTemplateImage { ctx in
            let scale = min(size.width / 100.0, size.height / 100.0)
            let tx = (size.width - 100.0 * scale) / 2.0
            let ty = (size.height - 100.0 * scale) / 2.0
            ctx.saveGraphicsState()
            let xf = NSAffineTransform()
            xf.translateX(by: tx, yBy: ty)
            xf.scale(by: scale)
            xf.concat()
            drawRunningSnoopy(in: ctx, index: index, templateMode: true)
            ctx.restoreGraphicsState()
        }
    }

    static func sleepingFrame() -> NSImage {
        makeTemplateImage { ctx in
            let scale = min(size.width / 100.0, size.height / 100.0)
            let tx = (size.width - 100.0 * scale) / 2.0
            let ty = (size.height - 100.0 * scale) / 2.0
            ctx.saveGraphicsState()
            let xf = NSAffineTransform()
            xf.translateX(by: tx, yBy: ty)
            xf.scale(by: scale)
            xf.concat()
            drawSleepingSnoopy(in: ctx, templateMode: true)
            ctx.restoreGraphicsState()
        }
    }

    /// Full-color Snoopy artwork for the floating control panel.
    static func panelDogImage(active: Bool, frameIndex: Int) -> NSImage {
        let panelSize = NSSize(width: 68, height: 68)
        let image = NSImage(size: panelSize, flipped: false) { _ in
            guard let ctx = NSGraphicsContext.current else { return false }
            ctx.saveGraphicsState()
            // Soft circular badge behind Snoopy so white fur pops in both Light & Dark Mode
            let badgeRect = NSRect(x: 2, y: 2, width: 64, height: 64)
            NSColor(calibratedRed: 0.99, green: 0.96, blue: 0.90, alpha: 1.0).setFill()
            NSBezierPath(ovalIn: badgeRect).fill()
            NSColor(calibratedRed: 0.92, green: 0.85, blue: 0.74, alpha: 0.9).setStroke()
            let border = NSBezierPath(ovalIn: badgeRect.insetBy(dx: 0.5, dy: 0.5))
            border.lineWidth = 1.0
            border.stroke()

            let scale: CGFloat = 0.56
            let xf = NSAffineTransform()
            xf.translateX(by: (panelSize.width - 100.0 * scale) / 2.0,
                          yBy: (panelSize.height - 100.0 * scale) / 2.0)
            xf.scale(by: scale)
            xf.concat()
            if active {
                drawRunningSnoopy(in: ctx, index: frameIndex, templateMode: false)
            } else {
                drawSleepingSnoopy(in: ctx, templateMode: false)
            }
            ctx.restoreGraphicsState()
            return true
        }
        image.isTemplate = false
        return image
    }

    /// Export transparent menu bar frames + full-color preview cards + simulated Dark/Light menu bar strip.
    static func exportFrames(to directory: String) {
        let fm = FileManager.default
        try? fm.createDirectory(atPath: directory, withIntermediateDirectories: true)

        for i in 0..<5 {
            savePNG(renderBitmap(width: 48, height: 40, background: nil) { ctx in
                let scale: CGFloat = 0.40
                let xf = NSAffineTransform()
                xf.translateX(by: (48.0 - 100.0 * scale) / 2.0, yBy: 0)
                xf.scale(by: scale)
                xf.concat()
                drawRunningSnoopy(in: ctx, index: i, templateMode: true)
            }, to: URL(fileURLWithPath: directory).appendingPathComponent("run\(i).png"))
        }
        savePNG(renderBitmap(width: 48, height: 40, background: nil) { ctx in
            let scale: CGFloat = 0.40
            let xf = NSAffineTransform()
            xf.translateX(by: (48.0 - 100.0 * scale) / 2.0, yBy: 0)
            xf.scale(by: scale)
            xf.concat()
            drawSleepingSnoopy(in: ctx, templateMode: true)
        }, to: URL(fileURLWithPath: directory).appendingPathComponent("sleep.png"))

        savePNG(renderPreviewCard(active: true, frameIndex: 1),
                to: URL(fileURLWithPath: directory).appendingPathComponent("preview-run.png"))
        savePNG(renderPreviewCard(active: false, frameIndex: 0),
                to: URL(fileURLWithPath: directory).appendingPathComponent("preview-sleep.png"))
        savePNG(renderRunStripPreview(),
                to: URL(fileURLWithPath: directory).appendingPathComponent("preview-strip.png"))
    }

    /// Export macOS AppIcon.iconset PNGs for `iconutil -c icns`.
    static func exportAppIconSet(to iconsetDir: String) {
        let fm = FileManager.default
        try? fm.createDirectory(atPath: iconsetDir, withIntermediateDirectories: true)
        let specs: [(String, Int)] = [
            ("icon_16x16.png", 16),
            ("icon_16x16@2x.png", 32),
            ("icon_32x32.png", 32),
            ("icon_32x32@2x.png", 64),
            ("icon_128x128.png", 128),
            ("icon_128x128@2x.png", 256),
            ("icon_256x256.png", 256),
            ("icon_256x256@2x.png", 512),
            ("icon_512x512.png", 512),
            ("icon_512x512@2x.png", 1024),
        ]
        for (name, px) in specs {
            savePNG(renderAppIcon(pixelSize: px),
                    to: URL(fileURLWithPath: iconsetDir).appendingPathComponent(name))
        }
    }

    // MARK: - Snoopy Running Vector (100×100 coordinate space, facing left like reference)

    private static func drawRunningSnoopy(in ctx: NSGraphicsContext, index: Int, templateMode: Bool) {
        let phase = Double(index) / 5.0 * 2.0 * Double.pi
        let stride = CGFloat(sin(phase))          // -1 ... +1
        let bob = CGFloat(sin(phase * 2.0)) * 2.0 // subtle vertical bounce
        let earFlutter = CGFloat(cos(phase)) * 3.0

        let strokeW: CGFloat = templateMode ? 5.6 : 3.2
        let strokeColor: NSColor = templateMode ? .black : inkColor
        let bodyFill: NSColor? = templateMode ? nil : paperWhite

        // Helper: fill white (full color) or clear interior (template mode), then stroke outline
        func fillAndStroke(_ path: NSBezierPath, lineWidth: CGFloat = strokeW) {
            if let fill = bodyFill {
                fill.setFill()
                path.fill()
            } else {
                ctx.compositingOperation = .clear
                path.fill()
                ctx.compositingOperation = .sourceOver
            }
            strokeColor.setStroke()
            path.lineWidth = lineWidth
            path.lineCapStyle = .round
            path.lineJoinStyle = .round
            path.stroke()
        }

        // 1. Back flying ear (left-upper behind headband)
        let backEar = NSBezierPath()
        backEar.move(to: NSPoint(x: 31, y: 80 + bob))
        backEar.curve(to: NSPoint(x: 61, y: 95 + bob + earFlutter * 0.6),
                      controlPoint1: NSPoint(x: 33, y: 91 + bob),
                      controlPoint2: NSPoint(x: 49, y: 97 + bob))
        backEar.curve(to: NSPoint(x: 42, y: 80 + bob),
                      controlPoint1: NSPoint(x: 56, y: 89 + bob + earFlutter * 0.4),
                      controlPoint2: NSPoint(x: 47, y: 84 + bob))
        backEar.close()
        strokeColor.setFill()
        backEar.fill()
        if !templateMode {
            // Sketchy white streak inside back ear like reference
            let streak = NSBezierPath()
            streak.move(to: NSPoint(x: 36, y: 84 + bob))
            streak.curve(to: NSPoint(x: 55, y: 93 + bob + earFlutter * 0.5),
                         controlPoint1: NSPoint(x: 41, y: 90 + bob),
                         controlPoint2: NSPoint(x: 49, y: 93 + bob))
            paperWhite.setStroke()
            streak.lineWidth = 2.0
            streak.lineCapStyle = .round
            streak.stroke()
        }

        // 2. Front long flying ear (streaming far back-right)
        let frontEar = NSBezierPath()
        frontEar.move(to: NSPoint(x: 60, y: 80 + bob))
        frontEar.curve(to: NSPoint(x: 95, y: 97 + bob + earFlutter),
                       controlPoint1: NSPoint(x: 73, y: 86 + bob),
                       controlPoint2: NSPoint(x: 88, y: 99 + bob + earFlutter))
        frontEar.curve(to: NSPoint(x: 68, y: 76 + bob),
                       controlPoint1: NSPoint(x: 92, y: 88 + bob + earFlutter * 0.7),
                       controlPoint2: NSPoint(x: 79, y: 80 + bob))
        frontEar.close()
        strokeColor.setFill()
        frontEar.fill()
        if !templateMode {
            let streak2 = NSBezierPath()
            streak2.move(to: NSPoint(x: 71, y: 81 + bob))
            streak2.curve(to: NSPoint(x: 89, y: 93 + bob + earFlutter * 0.8),
                          controlPoint1: NSPoint(x: 79, y: 86 + bob),
                          controlPoint2: NSPoint(x: 85, y: 91 + bob + earFlutter * 0.6))
            paperWhite.setStroke()
            streak2.lineWidth = 1.8
            streak2.lineCapStyle = .round
            streak2.stroke()
        }

        // 3. Back leg (kicking behind on the right, opposite phase to front foot)
        let backSwing = -stride
        let backFootX = 81 + backSwing * 6.5
        let backFootY = 20 + max(0, backSwing) * 5.0 + bob * 0.4
        let backLeg = NSBezierPath()
        backLeg.move(to: NSPoint(x: 68, y: 24 + bob * 0.5))
        backLeg.curve(to: NSPoint(x: backFootX + 6, y: backFootY + 12),
                      controlPoint1: NSPoint(x: 76, y: 23 + bob * 0.5),
                      controlPoint2: NSPoint(x: backFootX - 1, y: backFootY + 14))
        backLeg.curve(to: NSPoint(x: backFootX + 4, y: backFootY - 10),
                      controlPoint1: NSPoint(x: backFootX + 12, y: backFootY + 6),
                      controlPoint2: NSPoint(x: backFootX + 12, y: backFootY - 7))
        backLeg.curve(to: NSPoint(x: 66, y: 18 + bob * 0.5),
                      controlPoint1: NSPoint(x: backFootX - 5, y: backFootY - 12),
                      controlPoint2: NSPoint(x: 73, y: 13 + bob * 0.5))
        backLeg.close()
        fillAndStroke(backLeg)

        // 4. Pointy little tail behind hip
        let tailWag = stride * 2.5
        let tail = NSBezierPath()
        tail.move(to: NSPoint(x: 71, y: 29 + bob * 0.5))
        tail.line(to: NSPoint(x: 79 + tailWag * 0.5, y: 42 + bob * 0.5))
        tail.line(to: NSPoint(x: 75, y: 26 + bob * 0.5))
        tail.close()
        fillAndStroke(tail, lineWidth: templateMode ? 4.4 : 2.6)

        // 5. Far arm (left edge of chest, pumping opposite to near arm)
        let farArmOffset = -stride * 3.5
        let farArm = NSBezierPath()
        farArm.move(to: NSPoint(x: 47, y: 38 + bob * 0.6))
        farArm.curve(to: NSPoint(x: 41 + farArmOffset * 0.5, y: 25 + bob * 0.6),
                     controlPoint1: NSPoint(x: 40, y: 36 + bob * 0.6),
                     controlPoint2: NSPoint(x: 38 + farArmOffset * 0.5, y: 29 + bob * 0.6))
        farArm.curve(to: NSPoint(x: 49, y: 27 + bob * 0.6),
                     controlPoint1: NSPoint(x: 44 + farArmOffset * 0.4, y: 22 + bob * 0.6),
                     controlPoint2: NSPoint(x: 48, y: 24 + bob * 0.6))
        farArm.close()
        fillAndStroke(farArm)

        // 6. Pear-shaped Snoopy body
        let body = NSBezierPath()
        body.move(to: NSPoint(x: 47, y: 41 + bob * 0.7))
        body.curve(to: NSPoint(x: 47, y: 22 + bob * 0.5),
                   controlPoint1: NSPoint(x: 44, y: 35 + bob * 0.6),
                   controlPoint2: NSPoint(x: 44, y: 27 + bob * 0.5))
        body.curve(to: NSPoint(x: 73, y: 22 + bob * 0.5),
                   controlPoint1: NSPoint(x: 52, y: 14 + bob * 0.4),
                   controlPoint2: NSPoint(x: 68, y: 15 + bob * 0.4))
        body.curve(to: NSPoint(x: 58, y: 43 + bob * 0.7),
                   controlPoint1: NSPoint(x: 76, y: 30 + bob * 0.6),
                   controlPoint2: NSPoint(x: 65, y: 39 + bob * 0.7))
        body.close()
        fillAndStroke(body)

        // 7. Front big running foot (iconic tilted striped sole on lower-left)
        let frontX = 46 + stride * 7.0
        let frontY = 12 + max(0, stride) * 4.5 + bob * 0.3
        let frontAngle: CGFloat = -28.0 + stride * 12.0
        ctx.saveGraphicsState()
        let footXf = NSAffineTransform()
        footXf.translateX(by: frontX, yBy: frontY)
        footXf.rotate(byDegrees: frontAngle)
        footXf.concat()
        let footOval = NSBezierPath(ovalIn: NSRect(x: -18, y: -9, width: 36, height: 18))
        fillAndStroke(footOval)
        // Diagonal sole tread stripes like the reference image
        if !templateMode {
            let tread = NSBezierPath()
            for dy: CGFloat in [-4.5, -1.5, 1.5, 4.5] {
                let halfW = sqrt(max(0, 1.0 - (dy * dy) / 72.0)) * 15.0
                tread.move(to: NSPoint(x: -halfW, y: dy))
                tread.line(to: NSPoint(x: halfW, y: dy))
            }
            strokeColor.setStroke()
            tread.lineWidth = 1.8
            tread.lineCapStyle = .round
            tread.stroke()
        }
        ctx.restoreGraphicsState()

        // 8. Near arm (bent in front of chest, pumping forward)
        let armSwing = stride * 4.0
        let nearArm = NSBezierPath()
        nearArm.move(to: NSPoint(x: 59, y: 41 + bob * 0.7))
        nearArm.curve(to: NSPoint(x: 72 + armSwing * 0.4, y: 39 + bob * 0.6),
                      controlPoint1: NSPoint(x: 65, y: 47 + bob * 0.7),
                      controlPoint2: NSPoint(x: 73 + armSwing * 0.4, y: 45 + bob * 0.7))
        nearArm.curve(to: NSPoint(x: 60 + armSwing * 0.6, y: 29 + bob * 0.6),
                      controlPoint1: NSPoint(x: 71 + armSwing * 0.5, y: 32 + bob * 0.6),
                      controlPoint2: NSPoint(x: 66 + armSwing * 0.6, y: 28 + bob * 0.6))
        nearArm.curve(to: NSPoint(x: 60, y: 38 + bob * 0.7),
                      controlPoint1: NSPoint(x: 56 + armSwing * 0.4, y: 31 + bob * 0.6),
                      controlPoint2: NSPoint(x: 57, y: 36 + bob * 0.7))
        fillAndStroke(nearArm)

        // 9. Black collar
        let collar = NSBezierPath()
        collar.move(to: NSPoint(x: 44, y: 41 + bob * 0.8))
        collar.line(to: NSPoint(x: 58, y: 44 + bob * 0.8))
        strokeColor.setStroke()
        collar.lineWidth = templateMode ? 5.5 : 3.6
        collar.lineCapStyle = .round
        collar.stroke()

        // 10. Iconic Snoopy Head (huge rounded snout facing left + dome skull)
        let head = NSBezierPath()
        head.move(to: NSPoint(x: 55, y: 45 + bob))
        // Back of head up to headband
        head.curve(to: NSPoint(x: 71, y: 74 + bob),
                   controlPoint1: NSPoint(x: 71, y: 50 + bob),
                   controlPoint2: NSPoint(x: 77, y: 63 + bob))
        // Forehead / crown under headband
        head.curve(to: NSPoint(x: 28, y: 77 + bob),
                   controlPoint1: NSPoint(x: 62, y: 84 + bob),
                   controlPoint2: NSPoint(x: 39, y: 84 + bob))
        // Snout top descending to round nose tip
        head.curve(to: NSPoint(x: 6, y: 57 + bob),
                   controlPoint1: NSPoint(x: 16, y: 74 + bob),
                   controlPoint2: NSPoint(x: 6, y: 67 + bob))
        // Bottom of snout curving under to cheek
        head.curve(to: NSPoint(x: 37, y: 46 + bob),
                   controlPoint1: NSPoint(x: 6, y: 46 + bob),
                   controlPoint2: NSPoint(x: 20, y: 42 + bob))
        // Jaw to neck
        head.curve(to: NSPoint(x: 55, y: 45 + bob),
                   controlPoint1: NSPoint(x: 45, y: 46 + bob),
                   controlPoint2: NSPoint(x: 50, y: 43 + bob))
        head.close()
        fillAndStroke(head)

        // 11. Happy curved smile
        let smile = NSBezierPath()
        smile.move(to: NSPoint(x: 37, y: 47 + bob))
        smile.curve(to: NSPoint(x: 57, y: 58 + bob),
                    controlPoint1: NSPoint(x: 47, y: 48 + bob),
                    controlPoint2: NSPoint(x: 54, y: 52 + bob))
        strokeColor.setStroke()
        smile.lineWidth = templateMode ? 4.2 : 2.6
        smile.lineCapStyle = .round
        smile.stroke()

        // 12. Big solid oval Snoopy nose
        let nose = NSBezierPath(ovalIn: NSRect(x: 14, y: 55 + bob, width: 13.5, height: 7.5))
        strokeColor.setFill()
        nose.fill()

        // 13. Twin vertical oval eyes
        let eyeL = NSBezierPath(ovalIn: NSRect(x: 31.5, y: 64 + bob, width: 4.2, height: 6.8))
        let eyeR = NSBezierPath(ovalIn: NSRect(x: 39.5, y: 65 + bob, width: 4.2, height: 6.8))
        strokeColor.setFill()
        eyeL.fill()
        eyeR.fill()

        // 14. Signature Orange Headband
        let band = NSBezierPath()
        band.move(to: NSPoint(x: 26, y: 76 + bob))
        band.curve(to: NSPoint(x: 71, y: 73 + bob),
                   controlPoint1: NSPoint(x: 42, y: 79 + bob),
                   controlPoint2: NSPoint(x: 58, y: 77 + bob))
        band.line(to: NSPoint(x: 70, y: 80 + bob))
        band.curve(to: NSPoint(x: 27, y: 83 + bob),
                   controlPoint1: NSPoint(x: 57, y: 84 + bob),
                   controlPoint2: NSPoint(x: 41, y: 86 + bob))
        band.close()

        if templateMode {
            // Solid bold headband silhouette in monochrome menu bar
            strokeColor.setFill()
            band.fill()
        } else {
            headbandOrange.setFill()
            band.fill()
            strokeColor.setStroke()
            band.lineWidth = 2.8
            band.lineJoinStyle = .round
            band.stroke()
        }
    }

    // MARK: - Snoopy Sleeping Vector (classic lying-on-back pose + Zzz)

    private static func drawSleepingSnoopy(in ctx: NSGraphicsContext, templateMode: Bool) {
        let strokeW: CGFloat = templateMode ? 5.6 : 3.2
        let strokeColor: NSColor = templateMode ? .black : inkColor
        let bodyFill: NSColor? = templateMode ? nil : paperWhite

        func fillAndStroke(_ path: NSBezierPath, lineWidth: CGFloat = strokeW) {
            if let fill = bodyFill {
                fill.setFill()
                path.fill()
            } else {
                ctx.compositingOperation = .clear
                path.fill()
                ctx.compositingOperation = .sourceOver
            }
            strokeColor.setStroke()
            path.lineWidth = lineWidth
            path.lineCapStyle = .round
            path.lineJoinStyle = .round
            path.stroke()
        }

        // 1. Resting feet on the right sticking up
        let foot = NSBezierPath(ovalIn: NSRect(x: 78, y: 20, width: 15, height: 28))
        fillAndStroke(foot)

        // 2. Round horizontal sleeping belly
        let belly = NSBezierPath(ovalIn: NSRect(x: 36, y: 16, width: 46, height: 26))
        fillAndStroke(belly)

        // 3. Little paw resting peacefully on belly
        let paw = NSBezierPath(ovalIn: NSRect(x: 50, y: 31, width: 14, height: 9))
        fillAndStroke(paw, lineWidth: templateMode ? 4.4 : 2.6)

        // 4. Collar
        let collar = NSBezierPath()
        collar.move(to: NSPoint(x: 38, y: 18))
        collar.line(to: NSPoint(x: 38, y: 38))
        strokeColor.setStroke()
        collar.lineWidth = templateMode ? 5.2 : 3.4
        collar.lineCapStyle = .round
        collar.stroke()

        // 5. Classic Snoopy head lying back on his doghouse, big round snout pointing UP
        let head = NSBezierPath()
        head.move(to: NSPoint(x: 38, y: 21))
        // Rounded back of skull resting on the ground
        head.curve(to: NSPoint(x: 10, y: 31),
                   controlPoint1: NSPoint(x: 24, y: 15),
                   controlPoint2: NSPoint(x: 10, y: 21))
        // Smooth dome rising into big rounded snout pointing up
        head.curve(to: NSPoint(x: 18, y: 66),
                   controlPoint1: NSPoint(x: 9, y: 45),
                   controlPoint2: NSPoint(x: 9, y: 61))
        // Big rounded snout tip at top
        head.curve(to: NSPoint(x: 35, y: 55),
                   controlPoint1: NSPoint(x: 27, y: 71),
                   controlPoint2: NSPoint(x: 37, y: 65))
        // Gentle cheek/jaw curve back to neck
        head.curve(to: NSPoint(x: 38, y: 36),
                   controlPoint1: NSPoint(x: 34, y: 46),
                   controlPoint2: NSPoint(x: 38, y: 41))
        head.close()
        fillAndStroke(head)

        // 6. Big round black nose on top-left of upright snout
        let nose = NSBezierPath(ovalIn: NSRect(x: 14.5, y: 60, width: 11.5, height: 8))
        strokeColor.setFill()
        nose.fill()

        // 7. Peaceful closed eye + tiny happy sleeping smile
        let closedEye = NSBezierPath()
        closedEye.move(to: NSPoint(x: 21, y: 45))
        closedEye.curve(to: NSPoint(x: 28, y: 47),
                        controlPoint1: NSPoint(x: 24, y: 43),
                        controlPoint2: NSPoint(x: 27, y: 44))
        strokeColor.setStroke()
        closedEye.lineWidth = templateMode ? 4.4 : 2.6
        closedEye.lineCapStyle = .round
        closedEye.stroke()

        // 8. Orange headband wrapping forehead (vertical/tilted band since Snoopy is lying back)
        let band = NSBezierPath()
        band.move(to: NSPoint(x: 14, y: 41))
        band.curve(to: NSPoint(x: 18, y: 18),
                   controlPoint1: NSPoint(x: 15, y: 33),
                   controlPoint2: NSPoint(x: 16, y: 24))
        band.line(to: NSPoint(x: 11, y: 21))
        band.curve(to: NSPoint(x: 10, y: 42),
                   controlPoint1: NSPoint(x: 9.5, y: 27),
                   controlPoint2: NSPoint(x: 9.5, y: 35))
        band.close()
        if templateMode {
            strokeColor.setFill()
            band.fill()
        } else {
            headbandOrange.setFill()
            band.fill()
            strokeColor.setStroke()
            band.lineWidth = 2.4
            band.lineJoinStyle = .round
            band.stroke()
        }

        // 9. Long dark ear draped lazily off the left side behind headband
        let ear = NSBezierPath()
        ear.move(to: NSPoint(x: 12, y: 30))
        ear.curve(to: NSPoint(x: 4, y: 10),
                  controlPoint1: NSPoint(x: 5, y: 26),
                  controlPoint2: NSPoint(x: 2, y: 17))
        ear.curve(to: NSPoint(x: 18, y: 18),
                  controlPoint1: NSPoint(x: 8, y: 6),
                  controlPoint2: NSPoint(x: 15, y: 11))
        ear.close()
        strokeColor.setFill()
        ear.fill()

        // 10. Floating Zzz above sleeping belly
        drawZ(origin: NSPoint(x: 53, y: 58), w: 10, h: 11, width: templateMode ? 5.0 : 3.2, color: strokeColor)
        drawZ(origin: NSPoint(x: 68, y: 73), w: 15, h: 16, width: templateMode ? 5.6 : 3.8, color: strokeColor)
    }

    // MARK: - App Icon & Preview Cards

    private static func renderAppIcon(pixelSize: Int) -> Data? {
        renderBitmap(width: pixelSize, height: pixelSize, background: nil) { ctx in
            let s = CGFloat(pixelSize)
            let pad = s * 0.08
            let box = NSRect(x: pad, y: pad, width: s - pad * 2, height: s - pad * 2)
            let radius = box.width * 0.225
            let bgPath = NSBezierPath(roundedRect: box, xRadius: radius, yRadius: radius)

            // Warm cream-white comic card background with subtle orange rim accent
            let gradient = NSGradient(
                starting: NSColor(calibratedRed: 1.0, green: 0.99, blue: 0.96, alpha: 1.0),
                ending: NSColor(calibratedRed: 0.98, green: 0.93, blue: 0.84, alpha: 1.0)
            )
            gradient?.draw(in: bgPath, angle: -75)

            // Crisp warm border
            NSColor(calibratedRed: 0.94, green: 0.56, blue: 0.16, alpha: 0.35).setStroke()
            bgPath.lineWidth = max(1.0, s * 0.018)
            bgPath.stroke()

            // Draw full-color running Snoopy centered inside squircle
            ctx.saveGraphicsState()
            let scaleFactor = (box.width * 0.84) / 100.0
            let tx = (s - 100.0 * scaleFactor) / 2.0
            let ty = (s - 100.0 * scaleFactor) / 2.0
            let xf = NSAffineTransform()
            xf.translateX(by: tx, yBy: ty)
            xf.scale(by: scaleFactor)
            xf.concat()
            drawRunningSnoopy(in: ctx, index: 1, templateMode: false)
            ctx.restoreGraphicsState()
        }
    }

    private static func renderPreviewCard(active: Bool, frameIndex: Int) -> Data? {
        let w = 360, h = 360
        return renderBitmap(width: w, height: h, background: NSColor(calibratedRed: 0.99, green: 0.98, blue: 0.95, alpha: 1.0)) { ctx in
            let scale: CGFloat = 2.9
            let xf = NSAffineTransform()
            xf.translateX(by: (CGFloat(w) - 100.0 * scale) / 2.0,
                          yBy: (CGFloat(h) - 100.0 * scale) / 2.0)
            xf.scale(by: scale)
            xf.concat()
            if active {
                drawRunningSnoopy(in: ctx, index: frameIndex, templateMode: false)
            } else {
                drawSleepingSnoopy(in: ctx, templateMode: false)
            }
        }
    }

    /// 5-frame animation strip + simulated Light/Dark menu bar preview.
    private static func renderRunStripPreview() -> Data? {
        let w = 600, h = 200
        return renderBitmap(width: w, height: h, background: NSColor(calibratedRed: 0.98, green: 0.97, blue: 0.95, alpha: 1.0)) { ctx in
            // Top row: 5 full-color running frames
            for i in 0..<5 {
                ctx.saveGraphicsState()
                let scale: CGFloat = 1.05
                let xf = NSAffineTransform()
                xf.translateX(by: CGFloat(i) * 116.0 + 18.0, yBy: 82.0)
                xf.scale(by: scale)
                xf.concat()
                drawRunningSnoopy(in: ctx, index: i, templateMode: false)
                ctx.restoreGraphicsState()
            }
            // Bottom-left: simulated Light menu bar strip
            NSColor(calibratedWhite: 0.92, alpha: 1.0).setFill()
            NSBezierPath(roundedRect: NSRect(x: 20, y: 16, width: 265, height: 46), xRadius: 8, yRadius: 8).fill()
            for i in 0..<5 {
                guard let img = renderBitmapImage(width: 48, height: 40, draw: { inner in
                    let xf = NSAffineTransform()
                    xf.translateX(by: 4, yBy: 0)
                    xf.scale(by: 0.40)
                    xf.concat()
                    drawRunningSnoopy(in: inner, index: i, templateMode: true)
                }) else { continue }
                img.draw(in: NSRect(x: 30 + i * 50, y: 19, width: 48, height: 40))
            }
            // Bottom-right: simulated Dark menu bar strip (white-tinted silhouette)
            NSColor(calibratedWhite: 0.14, alpha: 1.0).setFill()
            NSBezierPath(roundedRect: NSRect(x: 315, y: 16, width: 265, height: 46), xRadius: 8, yRadius: 8).fill()
            for i in 0..<5 {
                guard let maskImg = renderBitmapImage(width: 48, height: 40, draw: { inner in
                    let xf = NSAffineTransform()
                    xf.translateX(by: 4, yBy: 0)
                    xf.scale(by: 0.40)
                    xf.concat()
                    drawRunningSnoopy(in: inner, index: i, templateMode: true)
                    // Tint opaque pixels white to simulate macOS Dark Mode menu bar
                    inner.compositingOperation = .sourceIn
                    NSColor.white.setFill()
                    NSRect(x: 0, y: 0, width: 120, height: 120).fill()
                }) else { continue }
                maskImg.draw(in: NSRect(x: 325 + i * 50, y: 19, width: 48, height: 40))
            }
        }
    }

    // MARK: - Low-level Helpers

    private static func makeTemplateImage(draw: @escaping (NSGraphicsContext) -> Void) -> NSImage {
        let image = NSImage(size: size, flipped: false) { _ in
            guard let ctx = NSGraphicsContext.current else { return false }
            draw(ctx)
            return true
        }
        image.isTemplate = true
        return image
    }

    private static func renderBitmapImage(width: Int, height: Int, draw: (NSGraphicsContext) -> Void) -> NSImage? {
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: width, pixelsHigh: height,
            bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false,
            colorSpaceName: .calibratedRGB,
            bytesPerRow: 0, bitsPerPixel: 0
        ) else { return nil }
        rep.size = NSSize(width: width, height: height)
        guard let ctx = NSGraphicsContext(bitmapImageRep: rep) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = ctx
        draw(ctx)
        ctx.flushGraphics()
        NSGraphicsContext.restoreGraphicsState()
        let img = NSImage(size: NSSize(width: width, height: height))
        img.addRepresentation(rep)
        return img
    }

    private static func renderBitmap(
        width: Int, height: Int,
        background: NSColor?,
        draw: (NSGraphicsContext) -> Void
    ) -> Data? {
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: width, pixelsHigh: height,
            bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false,
            colorSpaceName: .calibratedRGB,
            bytesPerRow: 0, bitsPerPixel: 0
        ) else { return nil }
        rep.size = NSSize(width: width, height: height)
        guard let ctx = NSGraphicsContext(bitmapImageRep: rep) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = ctx
        if let background {
            background.setFill()
            NSRect(x: 0, y: 0, width: width, height: height).fill()
        }
        draw(ctx)
        ctx.flushGraphics()
        NSGraphicsContext.restoreGraphicsState()
        return rep.representation(using: .png, properties: [:])
    }

    private static func savePNG(_ data: Data?, to url: URL) {
        guard let data else { return }
        try? data.write(to: url)
    }

    private static func drawZ(origin: NSPoint, w: CGFloat, h: CGFloat, width: CGFloat, color: NSColor) {
        let path = NSBezierPath()
        path.move(to: NSPoint(x: origin.x, y: origin.y + h))
        path.line(to: NSPoint(x: origin.x + w, y: origin.y + h))
        path.line(to: origin)
        path.line(to: NSPoint(x: origin.x + w, y: origin.y))
        color.setStroke()
        path.lineWidth = width
        path.lineCapStyle = .round
        path.lineJoinStyle = .round
        path.stroke()
    }
}
