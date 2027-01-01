import AppKit

/// High-craft continuous vector Snoopy renderer (orange sweatband Peanuts style).
/// - Biomechanically accurate bipedal running cycle:
///   * Contralateral arm-leg coordination (opposite arm swings with opposite leg)
///   * 2-bone analytical knee IK + D-shaped foot trajectory (ground-locked stance, arched knee-drive recovery)
///   * Authentic 3/4 perspective (foreshortened far limbs with subtle warm depth tint, perspective-tilted striped sole)
///   * Torso squash/stretch, forward sprint lean with horizontal gaze stabilization, inertial ear & tail follow-through
/// - Anatomically natural asymmetric sleeping breath (inhale → soft pause → relaxed exhale → rest)
///   both at 60 FPS in the Control Panel and gently at ~3.2 FPS in the top menu bar.
enum DogImageFactory {
    static let size = NSSize(width: 24, height: 20)
    static let menuBarFrameCount = 16
    static let menuBarSleepFrameCount = 8

    // Signature Peanuts / Comic palette
    private static let inkColor = NSColor(calibratedRed: 0.145, green: 0.14, blue: 0.13, alpha: 1.0)
    private static let paperWhite = NSColor(calibratedRed: 0.996, green: 0.992, blue: 0.976, alpha: 1.0)
    private static let farLimbTint = NSColor(calibratedRed: 0.935, green: 0.922, blue: 0.892, alpha: 1.0)
    private static let headbandOrange = NSColor(calibratedRed: 0.965, green: 0.545, blue: 0.115, alpha: 1.0)
    private static let headbandHighlight = NSColor(calibratedRed: 1.00, green: 0.72, blue: 0.30, alpha: 1.0)
    private static let headbandShadow = NSColor(calibratedRed: 0.82, green: 0.39, blue: 0.05, alpha: 1.0)
    private static let subtleShade = NSColor(calibratedRed: 0.88, green: 0.86, blue: 0.82, alpha: 0.60)
    private static let badgeGradient = NSGradient(
        starting: NSColor(calibratedRed: 1.00, green: 0.985, blue: 0.945, alpha: 1.0),
        ending: NSColor(calibratedRed: 0.975, green: 0.935, blue: 0.855, alpha: 1.0)
    )

    // MARK: - Menu Bar Template Frames (16 running + 8 sleeping breathing)

    static func runningFrames() -> [NSImage] {
        (0..<menuBarFrameCount).map { i in
            let phase = Double(i) / Double(menuBarFrameCount) * 2.0 * Double.pi
            return runningFrame(phase: phase)
        }
    }

    static func runningFrame(phase: Double) -> NSImage {
        makeTemplateImage { ctx in
            let scale = min(size.width / 100.0, size.height / 100.0)
            let tx = (size.width - 100.0 * scale) / 2.0
            let ty = (size.height - 100.0 * scale) / 2.0
            ctx.saveGraphicsState()
            let xf = NSAffineTransform()
            xf.translateX(by: tx, yBy: ty)
            xf.scale(by: scale)
            xf.concat()
            drawRunningSnoopy(in: ctx, phase: phase, speedRatio: 0.45, blinkProgress: 0, templateMode: true)
            ctx.restoreGraphicsState()
        }
    }

    static func sleepingFrames() -> [NSImage] {
        (0..<menuBarSleepFrameCount).map { i in
            let phase = Double(i) / Double(menuBarSleepFrameCount) * 2.0 * Double.pi
            return sleepingFrame(breathPhase: phase)
        }
    }

    static func sleepingFrame(breathPhase: Double = 0) -> NSImage {
        makeTemplateImage { ctx in
            let scale = min(size.width / 100.0, size.height / 100.0)
            let tx = (size.width - 100.0 * scale) / 2.0
            let ty = (size.height - 100.0 * scale) / 2.0
            ctx.saveGraphicsState()
            let xf = NSAffineTransform()
            xf.translateX(by: tx, yBy: ty)
            xf.scale(by: scale)
            xf.concat()
            drawSleepingSnoopy(in: ctx, breathPhase: breathPhase, zCycle: nil, templateMode: true)
            ctx.restoreGraphicsState()
        }
    }

    /// Direct vector draw into the 60 FPS SnoopyCanvasView (zero intermediate bitmap allocation).
    static func drawPanelBadge(
        in ctx: NSGraphicsContext,
        rect: NSRect,
        active: Bool,
        phase: Double,
        speedRatio: Double,
        blinkProgress: Double,
        zCycle: Double
    ) {
        ctx.saveGraphicsState()
        let badgeRect = rect.insetBy(dx: 2, dy: 2)

        let circle = NSBezierPath(ovalIn: badgeRect)
        badgeGradient?.draw(in: circle, angle: -75)

        let ringColor = active
            ? headbandOrange.withAlphaComponent(0.55)
            : NSColor(calibratedRed: 0.84, green: 0.78, blue: 0.69, alpha: 0.75)
        ringColor.setStroke()
        let border = NSBezierPath(ovalIn: badgeRect.insetBy(dx: 0.6, dy: 0.6))
        border.lineWidth = active ? 1.4 : 1.0
        border.stroke()

        circle.addClip()

        let scale = (badgeRect.width * 0.79) / 100.0
        let xf = NSAffineTransform()
        xf.translateX(by: rect.midX - 50.0 * scale - 1.2 * scale,
                      yBy: rect.midY - 50.0 * scale - 2.0 * scale)
        xf.scale(by: scale)
        xf.concat()

        if active {
            drawRunningSnoopy(
                in: ctx,
                phase: phase,
                speedRatio: speedRatio,
                blinkProgress: blinkProgress,
                templateMode: false
            )
        } else {
            drawSleepingSnoopy(
                in: ctx,
                breathPhase: phase,
                zCycle: zCycle,
                templateMode: false
            )
        }
        ctx.restoreGraphicsState()
    }

    // MARK: - Exports (Visual Verification & Build Iconset)

    static func exportFrames(to directory: String) {
        let fm = FileManager.default
        try? fm.createDirectory(atPath: directory, withIntermediateDirectories: true)

        for i in 0..<8 {
            let phase = Double(i) / 8.0 * 2.0 * Double.pi
            savePNG(renderBitmap(width: 48, height: 40, background: nil) { ctx in
                let scale: CGFloat = 0.40
                let xf = NSAffineTransform()
                xf.translateX(by: (48.0 - 100.0 * scale) / 2.0, yBy: 0)
                xf.scale(by: scale)
                xf.concat()
                drawRunningSnoopy(in: ctx, phase: phase, speedRatio: 0.55, blinkProgress: 0, templateMode: true)
            }, to: URL(fileURLWithPath: directory).appendingPathComponent("run\(i).png"))
        }
        savePNG(renderBitmap(width: 48, height: 40, background: nil) { ctx in
            let scale: CGFloat = 0.40
            let xf = NSAffineTransform()
            xf.translateX(by: (48.0 - 100.0 * scale) / 2.0, yBy: 0)
            xf.scale(by: scale)
            xf.concat()
            drawSleepingSnoopy(in: ctx, breathPhase: 1.5, zCycle: nil, templateMode: true)
        }, to: URL(fileURLWithPath: directory).appendingPathComponent("sleep.png"))

        // Hero stride pose (near leg driving forward, contralateral near arm pulling back)
        savePNG(renderPreviewCard(active: true, phase: 0.15),
                to: URL(fileURLWithPath: directory).appendingPathComponent("dog-run-preview.png"))
        savePNG(renderPreviewCard(active: false, phase: 2.2),
                to: URL(fileURLWithPath: directory).appendingPathComponent("dog-sleep-preview.png"))
        savePNG(renderRunStripPreview(),
                to: URL(fileURLWithPath: directory).appendingPathComponent("dog-strip-preview.png"))
    }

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

    // MARK: - Biomechanical 3/4 Running Snoopy (100×100 space, facing left, ground at y = 5.5)

    private static func drawRunningSnoopy(
        in ctx: NSGraphicsContext,
        phase: Double,
        speedRatio: Double,
        blinkProgress: Double,
        templateMode: Bool
    ) {
        let speed = min(1.0, max(0.0, speedRatio))
        let groundY: CGFloat = 5.5

        // Two vertical bounces per full 2-step stride cycle:
        // Contact near p = 0, π -> Down/Load (lowest) near 0.22π, 1.22π -> Push-off/Flight apex near 0.72π, 1.72π
        let comWave = CGFloat(sin(phase * 2.0 - 0.92 * Double.pi)) // -1 at Down/Load, +1 at Flight apex
        let lift = max(0, comWave)
        let squash = max(0, -comWave)
        let bob = comWave * (2.6 + CGFloat(speed) * 1.4)

        // Subtle torso squash-and-stretch (volume-preserving)
        let torsoScaleY: CGFloat = 1.0 + (lift - squash) * 0.032
        let torsoScaleX: CGFloat = 1.0 / sqrt(torsoScaleY)

        // Subtle pelvic/shoulder counter-rotation along the gait cycle
        let strideCos = CGFloat(cos(phase))

        // Secondary follow-through: ears & tail trail head/hip bounce with inertial delay
        let earWhip1 = CGFloat(sin(phase - 0.65)) * (3.0 + CGFloat(speed) * 2.2)
        let earWhip2 = CGFloat(sin(phase * 2.0 - 1.15)) * (2.0 + CGFloat(speed) * 1.0)
        let tailWave = CGFloat(sin(phase - 0.45)) * 3.8

        let strokeW: CGFloat = templateMode ? 5.2 : 2.85
        let detailW: CGFloat = templateMode ? 3.5 : 1.75
        let strokeColor: NSColor = templateMode ? .black : inkColor

        func fillAndStroke(_ path: NSBezierPath, fill: NSColor = paperWhite, lineWidth: CGFloat = strokeW) {
            if templateMode {
                ctx.compositingOperation = .clear
                path.fill()
                ctx.compositingOperation = .sourceOver
            } else {
                fill.setFill()
                path.fill()
            }
            strokeColor.setStroke()
            path.lineWidth = lineWidth
            path.lineCapStyle = .round
            path.lineJoinStyle = .round
            path.stroke()
        }

        // 0. Perspective Ground Contact Shadow (pinned strictly on ground plane; widens/darkens on Down, shrinks at Flight)
        if !templateMode {
            let shadowScale = 1.0 + squash * 0.14 - lift * 0.28
            let shadowAlpha = 0.13 + Double(squash) * 0.04 - Double(lift) * 0.055
            let sw = 46.0 * shadowScale
            let sh = 6.2 * shadowScale
            let shadowCenterX = 54.0 - strideCos * 2.2
            NSColor(calibratedRed: 0.20, green: 0.16, blue: 0.12, alpha: shadowAlpha).setFill()
            NSBezierPath(ovalIn: NSRect(x: shadowCenterX - sw * 0.5, y: groundY - sh * 0.55, width: sw, height: sh)).fill()

            // Dynamic comic wind streaks when CPU speeds up
            if speed > 0.35 {
                let streakAlpha = min(0.42, (speed - 0.35) * 0.65)
                let shift = CGFloat(sin(phase * 2.0)) * 2.8
                NSColor(calibratedRed: 0.35, green: 0.32, blue: 0.28, alpha: streakAlpha).setStroke()
                let streaks = NSBezierPath()
                streaks.move(to: NSPoint(x: 84 + shift, y: 56))
                streaks.line(to: NSPoint(x: 95 + shift, y: 56))
                streaks.move(to: NSPoint(x: 87 - shift * 0.6, y: 47))
                streaks.line(to: NSPoint(x: 96 - shift * 0.6, y: 47))
                streaks.lineWidth = 1.75
                streaks.lineCapStyle = .round
                streaks.stroke()
            }
        }

        // Helper: 2-bone analytical knee IK (always bends forward/left in facing-left 3/4 space)
        func solveKnee(hip: NSPoint, ankle: NSPoint, thighLen: CGFloat, shinLen: CGFloat) -> NSPoint {
            let dx = ankle.x - hip.x
            let dy = ankle.y - hip.y
            let rawDist = hypot(dx, dy)
            let d = min(thighLen + shinLen - 0.35, max(3.5, rawDist))
            let cosA = min(1.0, max(-1.0, (thighLen * thighLen + d * d - shinLen * shinLen) / (2.0 * thighLen * d)))
            let a = acos(cosA)
            let baseAngle = atan2(dy, dx)
            // Bending knee forward/left corresponds to subtracting angle `a` from downward vector (-π/2 -> -π)
            let candidate1 = NSPoint(x: hip.x + cos(baseAngle - a) * thighLen,
                                     y: hip.y + sin(baseAngle - a) * thighLen)
            let candidate2 = NSPoint(x: hip.x + cos(baseAngle + a) * thighLen,
                                     y: hip.y + sin(baseAngle + a) * thighLen)
            // Forward-left knee always has smaller X (more to the left)
            return candidate1.x <= candidate2.x ? candidate1 : candidate2
        }

        // Helper: Articulated anatomical leg + perspective foot/striped sole
        // p = 0: forward reach (left), p = π/2: recovery swing, p = π: rear push-off (right), p = 3π/2: stance pull-through
        //Wait: make sure stance moves LEFT -> RIGHT (pushing ground backward!) and swing moves RIGHT -> LEFT (recovering forward!):
        // Let x(p) = -cos(p) * amp -> dx/dp = +sin(p) * amp!
        // When sin(p) > 0 (p ∈ (0, π)): x increases (moving LEFT -> RIGHT = GROUND STANCE / PUSH-OFF!)
        // When sin(p) < 0 (p ∈ (π, 2π)): x decreases (moving RIGHT -> LEFT = AIRBORNE RECOVERY SWING!)
        func drawLeg(phaseOffset: Double, isNear: Bool) {
            let p = phase + phaseOffset
            let cp = CGFloat(cos(p))
            let sp = CGFloat(sin(p))

            // 3/4 perspective scale & hip socket offset
            let depthScale: CGFloat = isNear ? 1.0 : 0.87
            let limbFill: NSColor = isNear ? paperWhite : farLimbTint
            let hipX: CGFloat = (isNear ? 58.0 : 51.5) - cp * 1.4
            let hipY: CGFloat = (isNear ? 28.5 : 29.8) + bob * 0.65
            let hip = NSPoint(x: hipX, y: hipY)

            // D-shaped running foot trajectory:
            // - Stance (sp >= 0): sweeps backward (left -> right) near ground plane, heel lifts on late push-off
            // - Swing  (sp < 0): high arched knee-drive recovery forward (right -> left)
            let strideAmp: CGFloat = (13.8 + CGFloat(speed) * 4.2) * depthScale
            let footCenterX = (isNear ? 55.5 : 51.0) - cp * strideAmp

            let footHalfH: CGFloat = 6.2 * depthScale
            let baseAnkleY = groundY + footHalfH + (isNear ? 0.0 : 1.6) // far foot slightly higher on ground plane (3/4 perspective!)

            let footLift: CGFloat
            if sp < 0 {
                // Airborne recovery arc: high clearance peaking mid-swing
                let swingT = -sp // 0 .. 1
                footLift = pow(swingT, 0.78) * (9.5 + CGFloat(speed) * 3.0) * depthScale
            } else {
                // Ground stance: planted low, then heel rolls up cleanly on push-off as cp -> -1
                let pushLift = pow(max(0, -cp), 2.1) * 4.8 * depthScale
                let strikeLift = pow(max(0, cp), 2.6) * 2.4 * depthScale
                footLift = pushLift + strikeLift
            }
            let ankleY = max(baseAnkleY, baseAnkleY + footLift + lift * 2.0 * depthScale)
            let ankle = NSPoint(x: footCenterX, y: ankleY)

            // 2-bone analytical knee IK
            let thighLen: CGFloat = 11.2 * depthScale
            let shinLen: CGFloat = 10.6 * depthScale
            let knee = solveKnee(hip: hip, ankle: ankle, thighLen: thighLen, shinLen: shinLen)

            // Draw continuous anatomical upper/lower leg silhouette (hip -> knee -> ankle)
            let thighW: CGFloat = 5.4 * depthScale
            let ankleW: CGFloat = 3.6 * depthScale
            let dx1 = knee.x - hip.x, dy1 = knee.y - hip.y
            let len1 = max(0.01, hypot(dx1, dy1))
            let nx1 = -dy1 / len1, ny1 = dx1 / len1 // normal perpendicular to thigh

            let dx2 = ankle.x - knee.x, dy2 = ankle.y - knee.y
            let len2 = max(0.01, hypot(dx2, dy2))
            let nx2 = -dy2 / len2, ny2 = dx2 / len2

            let legPath = NSBezierPath()
            let hFront = NSPoint(x: hip.x - nx1 * thighW, y: hip.y - ny1 * thighW)
            let hBack = NSPoint(x: hip.x + nx1 * thighW, y: hip.y + ny1 * thighW)
            let kFront = NSPoint(x: knee.x - (nx1 + nx2) * 0.52 * (thighW * 0.85),
                                 y: knee.y - (ny1 + ny2) * 0.52 * (thighW * 0.85))
            let kBack = NSPoint(x: knee.x + (nx1 + nx2) * 0.52 * (thighW * 0.78),
                                y: knee.y + (ny1 + ny2) * 0.52 * (thighW * 0.78))
            let aFront = NSPoint(x: ankle.x - nx2 * ankleW, y: ankle.y - ny2 * ankleW)
            let aBack = NSPoint(x: ankle.x + nx2 * ankleW, y: ankle.y + ny2 * ankleW)

            legPath.move(to: hFront)
            legPath.curve(to: aFront, controlPoint1: kFront, controlPoint2: kFront)
            legPath.line(to: aBack)
            legPath.curve(to: hBack, controlPoint1: kBack, controlPoint2: kBack)
            legPath.close()

            // Fill full leg shape, then stroke only front & back contours (open hip blends seamlessly into torso!)
            if templateMode {
                ctx.compositingOperation = .clear
                legPath.fill()
                ctx.compositingOperation = .sourceOver
            } else {
                limbFill.setFill()
                legPath.fill()
            }
            let legOutline = NSBezierPath()
            legOutline.move(to: hFront)
            legOutline.curve(to: aFront, controlPoint1: kFront, controlPoint2: kFront)
            legOutline.move(to: aBack)
            legOutline.curve(to: hBack, controlPoint1: kBack, controlPoint2: kBack)
            strokeColor.setStroke()
            legOutline.lineWidth = strokeW * (isNear ? 0.96 : 0.90)
            legOutline.lineCapStyle = .round
            legOutline.lineJoinStyle = .round
            legOutline.stroke()

            // Perspective Snoopy Foot & Striped Sole
            // Foot pitch:
            // - Forward reach (cp > 0): toes lifted up (-26°), showing classic striped sole in 3/4 view!
            // - Mid-stance (sp > 0.5, cp ≈ 0): planted flat (~0°) on the ground plane!
            // - Rear push-off (cp < 0): heel lifted high (+34°..+48°), pushing off toes!
            let footAngle: CGFloat
            if sp >= 0 {
                // Stance: heel strike (-20°) -> flat (0°) -> toe push-off (+40°)
                footAngle = -cp * 24.0 + max(0, -cp) * 18.0
            } else {
                // Recovery swing: trailing toe (+26°) rotating forward into dorsiflexed reach (-24°)
                footAngle = -cp * 28.0 + (-sp) * 8.0
            }

            // Perspective foreshortening of foot oval:
            // When foot reaches forward toward viewer-left, sole tilts slightly open; when pushing back, slightly sleeker
            let footW: CGFloat = (26.5 + cp * 2.5) * depthScale
            let footH: CGFloat = (12.8 + max(0, cp) * 1.8) * depthScale

            // Position foot so ankle connects cleanly to the rear-top of the foot (anatomical heel/instep!)
            ctx.saveGraphicsState()
            let footXf = NSAffineTransform()
            footXf.translateX(by: ankle.x - 3.0 * depthScale, yBy: ankle.y - 2.6 * depthScale)
            footXf.rotate(byDegrees: footAngle)
            footXf.concat()

            let footRect = NSRect(x: -footW * 0.56, y: -footH * 0.50, width: footW, height: footH)
            let footOval = NSBezierPath(ovalIn: footRect)
            fillAndStroke(footOval, fill: limbFill, lineWidth: strokeW * (isNear ? 1.0 : 0.92))

            // Iconic Snoopy striped sole (visible in 3/4 perspective on whichever foot reaches forward!)
            if !templateMode {
                let soleVisibility = max(0, cp * 0.9 + 0.30)
                if soleVisibility > 0.32 {
                    ctx.saveGraphicsState()
                    footOval.addClip()
                    let tread = NSBezierPath()
                    for dy: CGFloat in [-3.4, -1.1, 1.2, 3.5] {
                        tread.move(to: NSPoint(x: footRect.minX + 1.5, y: dy * depthScale))
                        tread.line(to: NSPoint(x: footRect.maxX - 1.5, y: dy * depthScale))
                    }
                    let depthAlpha = isNear ? 1.0 : 0.72
                    strokeColor.withAlphaComponent(min(1.0, Double(soleVisibility) * 1.15) * depthAlpha).setStroke()
                    tread.lineWidth = 1.55 * depthScale
                    tread.lineCapStyle = .round
                    tread.stroke()
                    ctx.restoreGraphicsState()
                } else {
                    // Subtle comic toe-crease ticks on upper paw when viewing side/top of foot
                    let toes = NSBezierPath()
                    toes.move(to: NSPoint(x: footRect.minX + 3.2, y: -1.6 * depthScale))
                    toes.line(to: NSPoint(x: footRect.minX + 6.8, y: 0.4 * depthScale))
                    toes.move(to: NSPoint(x: footRect.minX + 4.8, y: -3.6 * depthScale))
                    toes.line(to: NSPoint(x: footRect.minX + 8.0, y: -1.6 * depthScale))
                    strokeColor.setStroke()
                    toes.lineWidth = detailW * depthScale
                    toes.lineCapStyle = .round
                    toes.stroke()
                }
            }
            ctx.restoreGraphicsState()
        }

        // Helper: Contralateral bent runner's arm (shoulder -> bent elbow -> forearm -> paw)
        // armPhaseOffset = π for near arm (opposite to near leg!), 0 for far arm (opposite to far leg!)
        func drawArm(phaseOffset: Double, isNear: Bool) {
            let ap = phase + phaseOffset
            let ca = CGFloat(cos(ap)) // +1 = arm pumps FORWARD (left), -1 = arm drives BACKWARD (right)
            let depthScale: CGFloat = isNear ? 1.0 : 0.87
            let armFill: NSColor = isNear ? paperWhite : farLimbTint

            // Shoulder rotates subtly with counter-torso twist
            let shoulder = NSPoint(
                x: (isNear ? 58.0 : 47.0) - ca * 1.5,
                y: (isNear ? 40.2 : 40.0) + bob * 0.72
            )

            // TRUE contralateral swing:
            // ca = +1 (forward pump) -> positive angle -> elbow moves LEFT (-x)
            // ca = -1 (back drive)   -> negative angle -> elbow moves RIGHT (+x)
            let upperSwingRad = -0.06 + ca * (0.62 + CGFloat(speed) * 0.16)
            let upperLen: CGFloat = 10.2 * depthScale
            let elbow = NSPoint(
                x: shoulder.x - sin(upperSwingRad) * upperLen,
                y: shoulder.y - cos(upperSwingRad) * upperLen
            )

            // Runner's elbow stays authentically bent (~85°–105° forward toward left)
            let elbowFlexRad: CGFloat = 1.46 + max(0, ca) * 0.24
            let foreAngleRad = upperSwingRad + elbowFlexRad
            let foreLen: CGFloat = 9.4 * depthScale
            let paw = NSPoint(
                x: elbow.x - sin(foreAngleRad) * foreLen,
                y: elbow.y - cos(foreAngleRad) * foreLen
            )

            // Draw sleek comic arm tube + rounded Snoopy paw (open shoulder seam so near arm blends smoothly into torso!)
            let armW: CGFloat = 3.9 * depthScale
            let udx = elbow.x - shoulder.x, udy = elbow.y - shoulder.y
            let ulen = max(0.01, hypot(udx, udy))
            let unx = -udy / ulen, uny = udx / ulen

            let fdx = paw.x - elbow.x, fdy = paw.y - elbow.y
            let flen = max(0.01, hypot(fdx, fdy))
            let fnx = -fdy / flen, fny = fdx / flen

            let sA = NSPoint(x: shoulder.x + unx * armW, y: shoulder.y + uny * armW)
            let sB = NSPoint(x: shoulder.x - unx * armW, y: shoulder.y - uny * armW)
            let eOuter = NSPoint(x: elbow.x + (unx + fnx) * 0.62 * armW, y: elbow.y + (uny + fny) * 0.62 * armW)
            let eInner = NSPoint(x: elbow.x - (unx + fnx) * 0.45 * armW, y: elbow.y - (uny + fny) * 0.45 * armW)
            let pA = NSPoint(x: paw.x + fnx * (armW * 0.95), y: paw.y + fny * (armW * 0.95))
            let pB = NSPoint(x: paw.x - fnx * (armW * 0.95), y: paw.y - fny * (armW * 0.95))
            let pawTip = NSPoint(x: paw.x + (fdx / flen) * (4.2 * depthScale),
                                 y: paw.y + (fdy / flen) * (4.2 * depthScale))

            let armFillPath = NSBezierPath()
            armFillPath.move(to: sA)
            armFillPath.curve(to: pA, controlPoint1: eOuter, controlPoint2: eOuter)
            armFillPath.curve(to: pB, controlPoint1: pawTip, controlPoint2: pawTip)
            armFillPath.curve(to: sB, controlPoint1: eInner, controlPoint2: eInner)
            armFillPath.close()

            if templateMode {
                ctx.compositingOperation = .clear
                armFillPath.fill()
                ctx.compositingOperation = .sourceOver
            } else {
                armFill.setFill()
                armFillPath.fill()
            }

            let armOutline = NSBezierPath()
            armOutline.move(to: sA)
            armOutline.curve(to: pA, controlPoint1: eOuter, controlPoint2: eOuter)
            armOutline.curve(to: pB, controlPoint1: pawTip, controlPoint2: pawTip)
            armOutline.curve(to: sB, controlPoint1: eInner, controlPoint2: eInner)
            strokeColor.setStroke()
            armOutline.lineWidth = strokeW * (isNear ? 0.95 : 0.88)
            armOutline.lineCapStyle = .round
            armOutline.lineJoinStyle = .round
            armOutline.stroke()

            // Paw finger creases on near hand
            if !templateMode && isNear {
                let fx = fdx / flen, fy = fdy / flen
                let tick = NSBezierPath()
                tick.move(to: NSPoint(x: paw.x + fx * 1.4 + fnx * 1.4, y: paw.y + fy * 1.4 + fny * 1.4))
                tick.line(to: NSPoint(x: paw.x - fx * 1.2 + fnx * 1.2, y: paw.y - fy * 1.2 + fny * 1.2))
                tick.move(to: NSPoint(x: paw.x + fx * 1.6 - fnx * 1.1, y: paw.y + fy * 1.6 - fny * 1.1))
                tick.line(to: NSPoint(x: paw.x - fx * 1.0 - fnx * 1.0, y: paw.y - fy * 1.0 - fny * 1.0))
                strokeColor.setStroke()
                tick.lineWidth = detailW * 0.85
                tick.lineCapStyle = .round
                tick.stroke()
            }
        }

        // Apply authentic forward sprint lean around pelvis pivot
        ctx.saveGraphicsState()
        let leanDeg = CGFloat(3.5 + speed * 5.5) + comWave * 1.4
        let pivot = NSPoint(x: 56, y: 26)
        let leanXf = NSAffineTransform()
        leanXf.translateX(by: pivot.x, yBy: pivot.y)
        leanXf.rotate(byDegrees: leanDeg)
        leanXf.translateX(by: -pivot.x, yBy: -pivot.y)
        leanXf.concat()

        // --- LAYER ORDER (strict 3/4 painter's depth) ---

        // 1. Far leg (background depth, phaseOffset = π, foreshortened + warm shadow tint)
        drawLeg(phaseOffset: Double.pi, isNear: false)

        // 2. Far arm (contralateral to far leg -> phaseOffset = 0, pumping opposite to near arm!)
        drawArm(phaseOffset: 0.0, isNear: false)

        // 3. Pointed tail behind hip (lags behind stride)
        let tail = NSBezierPath()
        tail.move(to: NSPoint(x: 68.5, y: 31.0 + bob * 0.55))
        tail.curve(to: NSPoint(x: 78.5 + tailWave * 0.75, y: 44.5 + bob * 0.55 + tailWave * 0.35),
                   controlPoint1: NSPoint(x: 72.5, y: 35.5 + bob * 0.55),
                   controlPoint2: NSPoint(x: 76.0 + tailWave * 0.5, y: 40.5 + bob * 0.55))
        tail.line(to: NSPoint(x: 72.5, y: 27.5 + bob * 0.55))
        tail.close()
        fillAndStroke(tail, lineWidth: templateMode ? 4.4 : 2.5)

        // 4. Pear-shaped Snoopy Torso (with subtle volume-preserving squash & stretch)
        ctx.saveGraphicsState()
        let torsoCenter = NSPoint(x: 56.5, y: 32.0 + bob * 0.65)
        let torsoXf = NSAffineTransform()
        torsoXf.translateX(by: torsoCenter.x, yBy: torsoCenter.y)
        torsoXf.scaleX(by: torsoScaleX, yBy: torsoScaleY)
        torsoXf.translateX(by: -torsoCenter.x, yBy: -torsoCenter.y)
        torsoXf.concat()

        let body = NSBezierPath()
        body.move(to: NSPoint(x: 47.0, y: 44.0 + bob * 0.7))
        body.curve(to: NSPoint(x: 46.2, y: 24.5 + bob * 0.55),
                   controlPoint1: NSPoint(x: 43.2, y: 37.5 + bob * 0.65),
                   controlPoint2: NSPoint(x: 43.2, y: 29.5 + bob * 0.55))
        body.curve(to: NSPoint(x: 70.5, y: 25.0 + bob * 0.55),
                   controlPoint1: NSPoint(x: 51.0, y: 17.5 + bob * 0.5),
                   controlPoint2: NSPoint(x: 66.5, y: 18.2 + bob * 0.5))
        body.curve(to: NSPoint(x: 58.2, y: 45.5 + bob * 0.7),
                   controlPoint1: NSPoint(x: 73.5, y: 32.8 + bob * 0.62),
                   controlPoint2: NSPoint(x: 64.5, y: 41.5 + bob * 0.7))
        body.close()
        fillAndStroke(body)

        if !templateMode {
            let bellyShade = NSBezierPath()
            bellyShade.move(to: NSPoint(x: 51.5, y: 22.8 + bob * 0.55))
            bellyShade.curve(to: NSPoint(x: 66.5, y: 24.5 + bob * 0.55),
                             controlPoint1: NSPoint(x: 56.5, y: 20.4 + bob * 0.5),
                             controlPoint2: NSPoint(x: 62.5, y: 21.2 + bob * 0.5))
            subtleShade.setStroke()
            bellyShade.lineWidth = 2.2
            bellyShade.lineCapStyle = .round
            bellyShade.stroke()
        }
        ctx.restoreGraphicsState()

        // 5. Near leg (foreground camera-side, phaseOffset = 0, full scale + iconic striped sole)
        drawLeg(phaseOffset: 0.0, isNear: true)

        // 6. Near pumping arm (contralateral to near leg -> phaseOffset = π!)
        drawArm(phaseOffset: Double.pi, isNear: true)

        // 7. Black collar
        let collar = NSBezierPath()
        collar.move(to: NSPoint(x: 45.0, y: 43.5 + bob * 0.78))
        collar.line(to: NSPoint(x: 58.5, y: 46.2 + bob * 0.78))
        strokeColor.setStroke()
        collar.lineWidth = templateMode ? 5.2 : 3.4
        collar.lineCapStyle = .round
        collar.stroke()

        // 8. Head assembly with anatomical gaze stabilization (counter-rotates ~40% of torso lean so eyes look forward!)
        ctx.saveGraphicsState()
        let neckPivot = NSPoint(x: 52.0, y: 46.0 + bob * 0.85)
        let headCounterDeg = -leanDeg * 0.42 + CGFloat(sin(phase * 2.0 - 0.5)) * 0.8
        let headXf = NSAffineTransform()
        headXf.translateX(by: neckPivot.x, yBy: neckPivot.y)
        headXf.rotate(byDegrees: headCounterDeg)
        headXf.translateX(by: -neckPivot.x, yBy: -neckPivot.y)
        headXf.concat()

        // 8a. Far flying ear (above headband, delayed follow-through)
        let backEar = NSBezierPath()
        backEar.move(to: NSPoint(x: 31, y: 81 + bob))
        backEar.curve(to: NSPoint(x: 60.5, y: 95.5 + bob + earWhip1 * 0.55 + earWhip2 * 0.45),
                      controlPoint1: NSPoint(x: 33.5, y: 92 + bob),
                      controlPoint2: NSPoint(x: 49, y: 97.5 + bob + earWhip1 * 0.35))
        backEar.curve(to: NSPoint(x: 43, y: 81 + bob),
                      controlPoint1: NSPoint(x: 55.5, y: 89 + bob + earWhip1 * 0.35),
                      controlPoint2: NSPoint(x: 47, y: 84.5 + bob))
        backEar.close()
        strokeColor.setFill()
        backEar.fill()
        if !templateMode {
            let streak = NSBezierPath()
            streak.move(to: NSPoint(x: 36, y: 85 + bob))
            streak.curve(to: NSPoint(x: 54.5, y: 93.2 + bob + earWhip1 * 0.45),
                         controlPoint1: NSPoint(x: 41, y: 90.5 + bob),
                         controlPoint2: NSPoint(x: 48.5, y: 93.8 + bob))
            paperWhite.setStroke()
            streak.lineWidth = 1.85
            streak.lineCapStyle = .round
            streak.stroke()
        }

        // 8b. Near long flying ear (streaming back-right with expressive inertial whip)
        let frontEar = NSBezierPath()
        frontEar.move(to: NSPoint(x: 60, y: 80.5 + bob))
        frontEar.curve(to: NSPoint(x: 93.5, y: 96.5 + bob + earWhip1 + earWhip2),
                       controlPoint1: NSPoint(x: 73, y: 86 + bob + earWhip1 * 0.3),
                       controlPoint2: NSPoint(x: 86.5, y: 98.5 + bob + earWhip1 * 0.85))
        frontEar.curve(to: NSPoint(x: 67.5, y: 76.5 + bob),
                       controlPoint1: NSPoint(x: 90.5, y: 88 + bob + earWhip1 * 0.65),
                       controlPoint2: NSPoint(x: 78, y: 80.5 + bob + earWhip1 * 0.2))
        frontEar.close()
        strokeColor.setFill()
        frontEar.fill()
        if !templateMode {
            let streak2 = NSBezierPath()
            streak2.move(to: NSPoint(x: 70, y: 81.5 + bob))
            streak2.curve(to: NSPoint(x: 88, y: 93.2 + bob + earWhip1 * 0.78 + earWhip2 * 0.55),
                          controlPoint1: NSPoint(x: 77.5, y: 86 + bob + earWhip1 * 0.3),
                          controlPoint2: NSPoint(x: 83.8, y: 91.2 + bob + earWhip1 * 0.55))
            paperWhite.setStroke()
            streak2.lineWidth = 1.7
            streak2.lineCapStyle = .round
            streak2.stroke()
        }

        // 8c. Iconic Snoopy Head (classic Peanuts dome + expressive rounded snout)
        let head = NSBezierPath()
        head.move(to: NSPoint(x: 55, y: 47.0 + bob))
        head.curve(to: NSPoint(x: 70.5, y: 75.2 + bob),
                   controlPoint1: NSPoint(x: 71, y: 52.2 + bob),
                   controlPoint2: NSPoint(x: 76.5, y: 64.5 + bob))
        head.curve(to: NSPoint(x: 28, y: 78.2 + bob),
                   controlPoint1: NSPoint(x: 61.5, y: 85 + bob),
                   controlPoint2: NSPoint(x: 39, y: 85 + bob))
        head.curve(to: NSPoint(x: 6.5, y: 58.5 + bob),
                   controlPoint1: NSPoint(x: 16.5, y: 75.4 + bob),
                   controlPoint2: NSPoint(x: 6.0, y: 68.5 + bob))
        head.curve(to: NSPoint(x: 37, y: 47.8 + bob),
                   controlPoint1: NSPoint(x: 6.8, y: 47.5 + bob),
                   controlPoint2: NSPoint(x: 20.5, y: 43.8 + bob))
        head.curve(to: NSPoint(x: 55, y: 47.0 + bob),
                   controlPoint1: NSPoint(x: 45, y: 47.8 + bob),
                   controlPoint2: NSPoint(x: 50, y: 45.0 + bob))
        head.close()
        fillAndStroke(head)

        // 8d. Happy Peanuts smile + cheek dimple tick
        let smile = NSBezierPath()
        smile.move(to: NSPoint(x: 36.5, y: 49.0 + bob))
        smile.curve(to: NSPoint(x: 56.8, y: 59.8 + bob),
                    controlPoint1: NSPoint(x: 46.8, y: 50.0 + bob),
                    controlPoint2: NSPoint(x: 53.8, y: 54.2 + bob))
        strokeColor.setStroke()
        smile.lineWidth = templateMode ? 4.1 : 2.45
        smile.lineCapStyle = .round
        smile.stroke()
        if !templateMode {
            let dimple = NSBezierPath()
            dimple.move(to: NSPoint(x: 55.4, y: 61.1 + bob))
            dimple.line(to: NSPoint(x: 58.2, y: 58.8 + bob))
            dimple.lineWidth = 1.95
            dimple.lineCapStyle = .round
            dimple.stroke()
        }

        // 8e. Glossy tilted Snoopy nose + specular highlight
        ctx.saveGraphicsState()
        let noseXf = NSAffineTransform()
        noseXf.translateX(by: 20.8, yBy: 60.2 + bob)
        noseXf.rotate(byDegrees: 8.0)
        noseXf.concat()
        let nose = NSBezierPath(ovalIn: NSRect(x: -6.7, y: -3.75, width: 13.4, height: 7.5))
        strokeColor.setFill()
        nose.fill()
        if !templateMode {
            paperWhite.withAlphaComponent(0.72).setFill()
            NSBezierPath(ovalIn: NSRect(x: -3.5, y: 0.6, width: 3.3, height: 1.45)).fill()
        }
        ctx.restoreGraphicsState()

        // 8f. Twin vertical eyes (with occasional joyful blink)
        if !templateMode && blinkProgress > 0.15 {
            let blinkL = NSBezierPath()
            blinkL.move(to: NSPoint(x: 31.0, y: 68.2 + bob))
            blinkL.curve(to: NSPoint(x: 36.2, y: 68.6 + bob),
                         controlPoint1: NSPoint(x: 32.5, y: 70.8 + bob),
                         controlPoint2: NSPoint(x: 34.8, y: 71.0 + bob))
            let blinkR = NSBezierPath()
            blinkR.move(to: NSPoint(x: 39.0, y: 69.2 + bob))
            blinkR.curve(to: NSPoint(x: 44.2, y: 69.4 + bob),
                         controlPoint1: NSPoint(x: 40.5, y: 71.8 + bob),
                         controlPoint2: NSPoint(x: 42.8, y: 71.9 + bob))
            strokeColor.setStroke()
            blinkL.lineWidth = 2.25; blinkL.lineCapStyle = .round; blinkL.stroke()
            blinkR.lineWidth = 2.25; blinkR.lineCapStyle = .round; blinkR.stroke()
        } else {
            let eyeL = NSBezierPath(ovalIn: NSRect(x: 31.5, y: 65.6 + bob, width: 4.0, height: 6.6))
            let eyeR = NSBezierPath(ovalIn: NSRect(x: 39.5, y: 66.6 + bob, width: 4.0, height: 6.6))
            strokeColor.setFill()
            eyeL.fill()
            eyeR.fill()
        }

        // 8g. Signature Orange Sweatband (top highlight + bottom crease shadow)
        let band = NSBezierPath()
        band.move(to: NSPoint(x: 25.8, y: 77.2 + bob))
        band.curve(to: NSPoint(x: 70.8, y: 74.0 + bob),
                   controlPoint1: NSPoint(x: 42, y: 80.4 + bob),
                   controlPoint2: NSPoint(x: 57.5, y: 78.4 + bob))
        band.line(to: NSPoint(x: 69.8, y: 81.4 + bob))
        band.curve(to: NSPoint(x: 27.0, y: 84.4 + bob),
                   controlPoint1: NSPoint(x: 56.5, y: 85.5 + bob),
                   controlPoint2: NSPoint(x: 41, y: 87.3 + bob))
        band.close()

        if templateMode {
            strokeColor.setFill()
            band.fill()
        } else {
            headbandOrange.setFill()
            band.fill()

            ctx.saveGraphicsState()
            band.addClip()
            let hi = NSBezierPath()
            hi.move(to: NSPoint(x: 26, y: 82.7 + bob))
            hi.curve(to: NSPoint(x: 70.5, y: 79.4 + bob),
                     controlPoint1: NSPoint(x: 42, y: 85.4 + bob),
                     controlPoint2: NSPoint(x: 57.5, y: 83.6 + bob))
            headbandHighlight.setStroke()
            hi.lineWidth = 2.1
            hi.stroke()

            let lo = NSBezierPath()
            lo.move(to: NSPoint(x: 26, y: 78.2 + bob))
            lo.curve(to: NSPoint(x: 70.5, y: 75.0 + bob),
                     controlPoint1: NSPoint(x: 42, y: 81.0 + bob),
                     controlPoint2: NSPoint(x: 57.5, y: 79.2 + bob))
            headbandShadow.setStroke()
            lo.lineWidth = 1.75
            lo.stroke()
            ctx.restoreGraphicsState()

            strokeColor.setStroke()
            band.lineWidth = 2.6
            band.lineJoinStyle = .round
            band.stroke()
        }

        ctx.restoreGraphicsState() // end head gaze stabilization
        ctx.restoreGraphicsState() // end forward sprint lean
    }

    // MARK: - Anatomically Natural Sleeping Snoopy (Asymmetric Breath + Soft Body Motion + Drifting Zzz)

    /// Natural resting respiratory curve (0 = calm rest, 1 = full gentle inhale):
    /// 40% smooth inhale -> 10% soft peak hold -> 38% relaxed exhale -> 12% calm rest.
    private static func naturalBreath(_ phase: Double) -> CGFloat {
        var u = (phase / (2.0 * Double.pi)).truncatingRemainder(dividingBy: 1.0)
        if u < 0 { u += 1.0 }
        let value: Double
        if u < 0.40 {
            let t = u / 0.40
            value = 0.5 - 0.5 * cos(t * Double.pi)
        } else if u < 0.50 {
            let t = (u - 0.40) / 0.10
            value = 1.0 - 0.03 * t
        } else if u < 0.88 {
            let t = (u - 0.50) / 0.38
            value = 0.97 * (0.5 + 0.5 * cos(t * Double.pi))
        } else {
            value = 0.0
        }
        return CGFloat(value)
    }

    private static func drawSleepingSnoopy(
        in ctx: NSGraphicsContext,
        breathPhase: Double,
        zCycle: Double?,
        templateMode: Bool
    ) {
        let b = naturalBreath(breathPhase)                       // 0 ... 1 organic chest rise
        let delayedB = naturalBreath(breathPhase - 0.35)         // subtle secondary follow-through for paw & ear
        let strokeW: CGFloat = templateMode ? 5.2 : 2.85
        let strokeColor: NSColor = templateMode ? .black : inkColor

        func fillAndStroke(_ path: NSBezierPath, fill: NSColor = paperWhite, lineWidth: CGFloat = strokeW) {
            if templateMode {
                ctx.compositingOperation = .clear
                path.fill()
                ctx.compositingOperation = .sourceOver
            } else {
                fill.setFill()
                path.fill()
            }
            strokeColor.setStroke()
            path.lineWidth = lineWidth
            path.lineCapStyle = .round
            path.lineJoinStyle = .round
            path.stroke()
        }

        // Ground shadow (expands imperceptibly as weight settles on exhale)
        if !templateMode {
            let sw = 78.0 + (1.0 - b) * 1.4
            NSColor(calibratedRed: 0.20, green: 0.16, blue: 0.12, alpha: 0.105).setFill()
            NSBezierPath(ovalIn: NSRect(x: 51.0 - sw * 0.5, y: 11.5, width: sw, height: 8.0)).fill()
        }

        // 1. Far resting foot tucked subtly behind near foot (3/4 perspective depth!)
        if !templateMode {
            ctx.saveGraphicsState()
            let f2Xf = NSAffineTransform()
            f2Xf.translateX(by: 82.0, yBy: 23.0)
            f2Xf.rotate(byDegrees: -5.0 - b * 0.8)
            f2Xf.concat()
            let farFoot = NSBezierPath(ovalIn: NSRect(x: -6.5, y: -3.0, width: 13.5, height: 24.5))
            fillAndStroke(farFoot, fill: farLimbTint, lineWidth: 2.5)
            ctx.restoreGraphicsState()
        }

        // 2. Near upright resting foot on the right (gently settles with breath)
        ctx.saveGraphicsState()
        let footXf = NSAffineTransform()
        footXf.translateX(by: 85.0, yBy: 22.0)
        footXf.rotate(byDegrees: 1.5 - b * 1.4)
        footXf.concat()
        let foot = NSBezierPath(ovalIn: NSRect(x: -7.5, y: -2.0, width: 15.0, height: 28.0))
        fillAndStroke(foot)
        if !templateMode {
            let toe = NSBezierPath()
            toe.move(to: NSPoint(x: -2.2, y: 22.0))
            toe.line(to: NSPoint(x: -2.2, y: 25.0))
            toe.move(to: NSPoint(x: 2.0, y: 22.2))
            toe.line(to: NSPoint(x: 2.0, y: 25.2))
            strokeColor.setStroke()
            toe.lineWidth = 1.75
            toe.lineCapStyle = .round
            toe.stroke()
        }
        ctx.restoreGraphicsState()

        // 3. Organic ribcage / belly (back stays grounded smoothly; upper chest & diaphragm expand on inhale!)
        let chestRise = b * (templateMode ? 4.2 : 3.4)
        let bellyExpandX = b * 1.1
        let belly = NSBezierPath()
        belly.move(to: NSPoint(x: 38.0, y: 19.2))
        // Smooth rounded grounded back resting along the floor
        belly.curve(to: NSPoint(x: 81.5, y: 23.0),
                    controlPoint1: NSPoint(x: 49.0, y: 14.2),
                    controlPoint2: NSPoint(x: 71.0, y: 14.8))
        // Rounded hip curving up
        belly.curve(to: NSPoint(x: 75.5 + bellyExpandX * 0.4, y: 38.5 + chestRise * 0.55),
                    controlPoint1: NSPoint(x: 85.0, y: 29.0),
                    controlPoint2: NSPoint(x: 82.0, y: 36.0 + chestRise * 0.35))
        // Softly rising diaphragm & chest arch (maximum lift mid-ribcage!)
        belly.curve(to: NSPoint(x: 38.0, y: 37.5 + chestRise * 0.65),
                    controlPoint1: NSPoint(x: 64.0, y: 44.5 + chestRise * 1.15),
                    controlPoint2: NSPoint(x: 47.0, y: 44.0 + chestRise * 1.05))
        belly.close()
        fillAndStroke(belly)

        // Subtle warm shading crescent along grounded back edge
        if !templateMode {
            let backShade = NSBezierPath()
            backShade.move(to: NSPoint(x: 44, y: 18.8))
            backShade.curve(to: NSPoint(x: 75, y: 21.0),
                            controlPoint1: NSPoint(x: 55, y: 17.2),
                            controlPoint2: NSPoint(x: 66, y: 17.8))
            subtleShade.setStroke()
            backShade.lineWidth = 2.3
            backShade.lineCapStyle = .round
            backShade.stroke()
        }

        // 4. Calm arm & paw resting on rising belly (rides the breath with slight inertial lag & tilt)
        ctx.saveGraphicsState()
        let pawXf = NSAffineTransform()
        pawXf.translateX(by: 56.0, yBy: 35.0 + delayedB * (templateMode ? 3.8 : 3.2))
        pawXf.rotate(byDegrees: 5.5 - delayedB * 4.5)
        pawXf.concat()
        let paw = NSBezierPath(ovalIn: NSRect(x: -7.5, y: -4.6, width: 15.0, height: 9.2))
        fillAndStroke(paw, lineWidth: templateMode ? 4.4 : 2.45)
        if !templateMode {
            let pt = NSBezierPath()
            pt.move(to: NSPoint(x: 3.5, y: -1.6))
            pt.line(to: NSPoint(x: 6.4, y: -1.6))
            pt.move(to: NSPoint(x: 3.8, y: 1.2))
            pt.line(to: NSPoint(x: 6.6, y: 1.2))
            strokeColor.setStroke()
            pt.lineWidth = 1.55
            pt.lineCapStyle = .round
            pt.stroke()
        }
        ctx.restoreGraphicsState()

        // 5. Collar (stretches softly with chest lift)
        let collar = NSBezierPath()
        collar.move(to: NSPoint(x: 38.0, y: 19.6))
        collar.line(to: NSPoint(x: 38.0 + b * 0.4, y: 37.8 + chestRise * 0.55))
        strokeColor.setStroke()
        collar.lineWidth = templateMode ? 5.0 : 3.2
        collar.lineCapStyle = .round
        collar.stroke()

        // 6. Classic Snoopy Head lying back (grounded skull with tiny peaceful breath nod)
        ctx.saveGraphicsState()
        let skullPivot = NSPoint(x: 24.0, y: 18.0)
        let headNodXf = NSAffineTransform()
        headNodXf.translateX(by: skullPivot.x, yBy: skullPivot.y)
        headNodXf.rotate(byDegrees: -b * 1.45)
        headNodXf.translateX(by: -skullPivot.x, yBy: -skullPivot.y)
        headNodXf.concat()

        let head = NSBezierPath()
        head.move(to: NSPoint(x: 38, y: 20.5))
        head.curve(to: NSPoint(x: 10, y: 30.5),
                   controlPoint1: NSPoint(x: 24, y: 14.5),
                   controlPoint2: NSPoint(x: 10, y: 20.5))
        head.curve(to: NSPoint(x: 18, y: 65.5),
                   controlPoint1: NSPoint(x: 9, y: 44.5),
                   controlPoint2: NSPoint(x: 9, y: 60.5))
        head.curve(to: NSPoint(x: 35, y: 54.5),
                   controlPoint1: NSPoint(x: 27, y: 70.5),
                   controlPoint2: NSPoint(x: 37, y: 64.5))
        head.curve(to: NSPoint(x: 38, y: 36.5 + chestRise * 0.25),
                   controlPoint1: NSPoint(x: 34, y: 45.5),
                   controlPoint2: NSPoint(x: 38, y: 40.5))
        head.close()
        fillAndStroke(head)

        // Big round black nose on top of upright snout + specular dot
        let nose = NSBezierPath(ovalIn: NSRect(x: 14.5, y: 59.5, width: 11.5, height: 8.0))
        strokeColor.setFill()
        nose.fill()
        if !templateMode {
            paperWhite.withAlphaComponent(0.68).setFill()
            NSBezierPath(ovalIn: NSRect(x: 16.5, y: 63.7, width: 3.0, height: 1.5)).fill()
        }

        // Peaceful closed eye + tiny serene content smile
        let closedEye = NSBezierPath()
        closedEye.move(to: NSPoint(x: 21, y: 44.5))
        closedEye.curve(to: NSPoint(x: 28, y: 46.5),
                        controlPoint1: NSPoint(x: 24, y: 42.3),
                        controlPoint2: NSPoint(x: 27, y: 43.4))
        strokeColor.setStroke()
        closedEye.lineWidth = templateMode ? 4.4 : 2.45
        closedEye.lineCapStyle = .round
        closedEye.stroke()

        if !templateMode {
            let sleepSmile = NSBezierPath()
            sleepSmile.move(to: NSPoint(x: 31.2, y: 51.0))
            sleepSmile.curve(to: NSPoint(x: 34.4, y: 45.5),
                             controlPoint1: NSPoint(x: 33.2, y: 49.5),
                             controlPoint2: NSPoint(x: 34.2, y: 47.6))
            sleepSmile.lineWidth = 1.9
            sleepSmile.lineCapStyle = .round
            sleepSmile.stroke()
        }

        // Forehead orange headband (layered highlight)
        let band = NSBezierPath()
        band.move(to: NSPoint(x: 14.5, y: 40.5))
        band.curve(to: NSPoint(x: 18.0, y: 17.5),
                   controlPoint1: NSPoint(x: 15.5, y: 32.5),
                   controlPoint2: NSPoint(x: 16.5, y: 23.5))
        band.line(to: NSPoint(x: 11.0, y: 20.5))
        band.curve(to: NSPoint(x: 10.0, y: 41.5),
                   controlPoint1: NSPoint(x: 9.5, y: 26.5),
                   controlPoint2: NSPoint(x: 9.5, y: 34.5))
        band.close()
        if templateMode {
            strokeColor.setFill()
            band.fill()
        } else {
            headbandOrange.setFill()
            band.fill()
            strokeColor.setStroke()
            band.lineWidth = 2.3
            band.lineJoinStyle = .round
            band.stroke()
        }

        // Long dark ear draped off left side (imperceptible soft settle)
        let ear = NSBezierPath()
        ear.move(to: NSPoint(x: 12, y: 29.5))
        ear.curve(to: NSPoint(x: 4.0 + delayedB * 0.5, y: 9.8 + delayedB * 0.6),
                  controlPoint1: NSPoint(x: 5, y: 25.5),
                  controlPoint2: NSPoint(x: 2, y: 16.5))
        ear.curve(to: NSPoint(x: 18, y: 17.5),
                  controlPoint1: NSPoint(x: 8, y: 5.8),
                  controlPoint2: NSPoint(x: 15, y: 10.5))
        ear.close()
        strokeColor.setFill()
        ear.fill()
        if !templateMode {
            let earHi = NSBezierPath()
            earHi.move(to: NSPoint(x: 10, y: 23.5))
            earHi.curve(to: NSPoint(x: 6.5 + delayedB * 0.3, y: 12.8 + delayedB * 0.4),
                        controlPoint1: NSPoint(x: 7, y: 20.5),
                        controlPoint2: NSPoint(x: 6, y: 15.5))
            paperWhite.withAlphaComponent(0.85).setStroke()
            earHi.lineWidth = 1.5
            earHi.lineCapStyle = .round
            earHi.stroke()
        }
        ctx.restoreGraphicsState() // end head nod

        // 7. Floating Zzz (smooth drift & fade in 60 FPS panel; softly bobbing with breath in menu bar!)
        if let zt = zCycle, !templateMode {
            let t1 = zt.truncatingRemainder(dividingBy: 1.0)
            let t2 = (zt + 0.5).truncatingRemainder(dividingBy: 1.0)
            for (t, baseX, baseY, scale) in [(t1, 52.0, 52.0, 1.0), (t2, 62.0, 58.0, 1.25)] {
                let alpha = sin(t * Double.pi)
                let dx = CGFloat(t * 14.0 + sin(t * 2.0 * Double.pi) * 2.5)
                let dy = CGFloat(t * 24.0)
                let sz = CGFloat(8.0 + t * 6.0) * CGFloat(scale)
                drawZ(
                    origin: NSPoint(x: CGFloat(baseX) + dx, y: CGFloat(baseY) + dy),
                    w: sz, h: sz * 1.08,
                    width: 2.6 + CGFloat(t) * 1.0,
                    color: strokeColor.withAlphaComponent(alpha * 0.9)
                )
            }
        } else {
            let zBob = b * (templateMode ? 3.5 : 2.5)
            drawZ(origin: NSPoint(x: 53, y: 56 + zBob * 0.8), w: 10, h: 11,
                  width: templateMode ? 4.8 : 3.2, color: strokeColor)
            drawZ(origin: NSPoint(x: 68, y: 71 + zBob * 1.2), w: 15, h: 16,
                  width: templateMode ? 5.4 : 3.8, color: strokeColor)
        }
    }

    // MARK: - App Icon & Preview Cards

    private static func renderAppIcon(pixelSize: Int) -> Data? {
        renderBitmap(width: pixelSize, height: pixelSize, background: nil) { ctx in
            let s = CGFloat(pixelSize)
            let pad = s * 0.08
            let box = NSRect(x: pad, y: pad, width: s - pad * 2, height: s - pad * 2)
            let radius = box.width * 0.225
            let bgPath = NSBezierPath(roundedRect: box, xRadius: radius, yRadius: radius)

            let gradient = NSGradient(
                starting: NSColor(calibratedRed: 1.0, green: 0.99, blue: 0.96, alpha: 1.0),
                ending: NSColor(calibratedRed: 0.98, green: 0.93, blue: 0.84, alpha: 1.0)
            )
            gradient?.draw(in: bgPath, angle: -75)

            NSColor(calibratedRed: 0.94, green: 0.56, blue: 0.16, alpha: 0.35).setStroke()
            bgPath.lineWidth = max(1.0, s * 0.012)
            bgPath.stroke()

            let scale = (box.width * 0.82) / 100.0
            let xf = NSAffineTransform()
            xf.translateX(by: s * 0.5 - 50.0 * scale - 1.0 * scale, yBy: s * 0.5 - 50.0 * scale - 1.5 * scale)
            xf.scale(by: scale)
            xf.concat()
            drawRunningSnoopy(in: ctx, phase: 0.15, speedRatio: 0.55, blinkProgress: 0, templateMode: false)
        }
    }

    private static func renderPreviewCard(active: Bool, phase: Double) -> Data? {
        renderBitmap(width: 360, height: 360, background: NSColor(calibratedRed: 0.992, green: 0.986, blue: 0.968, alpha: 1)) { ctx in
            let scale: CGFloat = 2.95
            let xf = NSAffineTransform()
            xf.translateX(by: (360.0 - 100.0 * scale) / 2.0, yBy: (360.0 - 100.0 * scale) / 2.0)
            xf.scale(by: scale)
            xf.concat()
            if active {
                drawRunningSnoopy(in: ctx, phase: phase, speedRatio: 0.65, blinkProgress: 0, templateMode: false)
            } else {
                drawSleepingSnoopy(in: ctx, breathPhase: phase, zCycle: nil, templateMode: false)
            }
        }
    }

    private static func renderRunStripPreview() -> Data? {
        let w = 740, h = 230
        return renderBitmap(width: w, height: h, background: NSColor(calibratedRed: 0.985, green: 0.98, blue: 0.965, alpha: 1)) { ctx in
            // Top row: 6 anatomical stride phases across a full 2-step cycle (Contact -> Down -> Push-off -> Far Contact -> Far Down -> Far Push-off)
            for i in 0..<6 {
                let phase = Double(i) / 6.0 * 2.0 * Double.pi
                ctx.saveGraphicsState()
                let xf = NSAffineTransform()
                xf.translateX(by: 14 + CGFloat(i) * 120, yBy: 98)
                xf.scale(by: 1.12)
                xf.concat()
                drawRunningSnoopy(in: ctx, phase: phase, speedRatio: 0.6, blinkProgress: 0, templateMode: false)
                ctx.restoreGraphicsState()
            }
            // Bottom-left: Light menu bar strip (exact template images rendered cleanly over light bar!)
            let lightBar = NSBezierPath(roundedRect: NSRect(x: 20, y: 18, width: 336, height: 50), xRadius: 10, yRadius: 10)
            NSColor(calibratedRed: 0.93, green: 0.94, blue: 0.955, alpha: 1).setFill()
            lightBar.fill()
            for i in 0..<5 {
                let phase = Double(i) / 5.0 * 2.0 * Double.pi
                let img = runningFrame(phase: phase)
                let tinted = tintTemplate(img, color: inkColor)
                tinted.draw(in: NSRect(x: 30 + CGFloat(i) * 52, y: 23, width: 48, height: 40))
            }
            let sleepLight = tintTemplate(sleepingFrame(breathPhase: 1.4), color: inkColor)
            sleepLight.draw(in: NSRect(x: 298, y: 23, width: 48, height: 40))

            // Bottom-right: Dark menu bar strip
            let darkBar = NSBezierPath(roundedRect: NSRect(x: 384, y: 18, width: 336, height: 50), xRadius: 10, yRadius: 10)
            NSColor(calibratedRed: 0.14, green: 0.15, blue: 0.17, alpha: 1).setFill()
            darkBar.fill()
            for i in 0..<5 {
                let phase = Double(i) / 5.0 * 2.0 * Double.pi
                let img = runningFrame(phase: phase)
                let tinted = tintTemplate(img, color: .white)
                tinted.draw(in: NSRect(x: 394 + CGFloat(i) * 52, y: 23, width: 48, height: 40))
            }
            let sleepTinted = tintTemplate(sleepingFrame(breathPhase: 1.4), color: .white)
            sleepTinted.draw(in: NSRect(x: 662, y: 23, width: 48, height: 40))
        }
    }

    private static func tintTemplate(_ image: NSImage, color: NSColor) -> NSImage {
        let out = NSImage(size: image.size)
        out.lockFocus()
        let rect = NSRect(origin: .zero, size: image.size)
        image.draw(in: rect)
        color.set()
        rect.fill(using: .sourceAtop)
        out.unlockFocus()
        return out
    }

    private static func drawZ(origin: NSPoint, w: CGFloat, h: CGFloat, width: CGFloat, color: NSColor) {
        let p = NSBezierPath()
        p.move(to: NSPoint(x: origin.x, y: origin.y + h))
        p.line(to: NSPoint(x: origin.x + w, y: origin.y + h))
        p.line(to: NSPoint(x: origin.x, y: origin.y))
        p.line(to: NSPoint(x: origin.x + w, y: origin.y))
        color.setStroke()
        p.lineWidth = width
        p.lineCapStyle = .round
        p.lineJoinStyle = .round
        p.stroke()
    }

    // MARK: - Helpers

    private static func makeTemplateImage(_ draw: (NSGraphicsContext) -> Void) -> NSImage {
        let img = NSImage(size: size)
        for scale in [1, 2] {
            let pw = Int(size.width) * scale
            let ph = Int(size.height) * scale
            guard let rep = NSBitmapImageRep(
                bitmapDataPlanes: nil, pixelsWide: pw, pixelsHigh: ph,
                bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                colorSpaceName: .calibratedRGB, bytesPerRow: 0, bitsPerPixel: 0
            ) else { continue }
            rep.size = size
            guard let ctx = NSGraphicsContext(bitmapImageRep: rep) else { continue }
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = ctx
            ctx.shouldAntialias = true
            draw(ctx)
            ctx.flushGraphics()
            NSGraphicsContext.restoreGraphicsState()
            img.addRepresentation(rep)
        }
        img.isTemplate = true
        return img
    }

    private static func renderBitmap(
        width: Int, height: Int, background: NSColor?,
        _ draw: (NSGraphicsContext) -> Void
    ) -> Data? {
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .calibratedRGB, bytesPerRow: 0, bitsPerPixel: 0
        ) else { return nil }
        rep.size = NSSize(width: width, height: height)
        guard let ctx = NSGraphicsContext(bitmapImageRep: rep) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = ctx
        ctx.shouldAntialias = true
        if let bg = background {
            bg.setFill()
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
}
