import AppKit
import ImageIO
import QuartzCore

final class PetView: NSView {
    private static let canvas: CGFloat = 1254
    private static let artworkBounds = CGRect(x: 0, y: 0, width: canvas, height: canvas)
    private static let blushColor = CGColor(red: 0.94, green: 0.42, blue: 0.49, alpha: 1)
    private static let blushGradient = CGGradient(
        colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
        colors: [blushColor, blushColor.copy(alpha: 0.72), blushColor.copy(alpha: 0.20), blushColor.copy(alpha: 0)].compactMap { $0 } as CFArray,
        locations: [0, 0.37, 0.74, 1]
    )
    private let dog: CGImage
    private let headphones: CGImage
    private let notes: [CGImage]
    private let earArtwork: EarArtwork?
    private let leftArtwork: PawArtwork
    private let rightArtwork: PawArtwork
    private let reachingBodies: (left: CGImage, right: CGImage, both: CGImage)
    private let keyboard = PetKeyboard()
    private var earMotion = EarMotion()
    private var cheekHeat = CheekHeat()
    private var musicMotion = MusicMotion()
    private var lastPaw = PetPaw.right
    private var leftMotion = PawMotion(rest: PawArtwork.restingTip(for: .left))
    private var rightMotion = PawMotion(rest: PawArtwork.restingTip(for: .right))
    private var animationTimer: Timer?

    init(frame: CGRect, asset: URL) throws {
        let resources = asset.deletingLastPathComponent()
        guard let image = Self.loadArtwork(at: asset),
              image.width == Int(Self.canvas), image.height == Int(Self.canvas),
              let headphones = Self.loadArtwork(at: resources.appendingPathComponent("headphones.png")),
              headphones.width == image.width, headphones.height == image.height,
              let firstNote = Self.loadArtwork(at: resources.appendingPathComponent("note-1.png")),
              let secondNote = Self.loadArtwork(at: resources.appendingPathComponent("note-2.png")),
              let left = PawArtwork(image: image, paw: .left),
              let right = PawArtwork(image: image, paw: .right) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        dog = image
        self.headphones = headphones
        notes = [firstNote, secondNote]
        let ears = EarArtwork(image: image)
        earArtwork = ears
        let base = ears?.body ?? image
        guard let leftReaching = PawArtwork.removing([left], from: base),
              let rightReaching = PawArtwork.removing([right], from: base),
              let bothReaching = PawArtwork.removing([left, right], from: base) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        reachingBodies = (leftReaching, rightReaching, bothReaching)
        leftArtwork = left
        rightArtwork = right
        super.init(frame: frame)
        setAccessibilityElement(true)
        setAccessibilityRole(.image)
        setAccessibilityLabel("敲键盘的小狗")
    }

    private static func loadArtwork(at url: URL) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }

    required init?(coder: NSCoder) { nil }
    override var isFlipped: Bool { true }

    override func mouseDown(with event: NSEvent) {
        window?.performDrag(with: event)
    }

    @discardableResult
    func press(keyCode: UInt16, isRepeat: Bool, at now: CFTimeInterval = CACurrentMediaTime()) -> PetPaw {
        let key = keyboard.key(for: keyCode, fallback: lastPaw.opposite)
        let paw = key.paw ?? lastPaw
        switch paw {
        case .left: leftMotion.press(key, with: paw, at: now)
        case .right: rightMotion.press(key, with: paw, at: now)
        }
        earMotion.strike(at: now, leftLeads: paw == .left)
        cheekHeat.strike(at: now, isRepeat: isRepeat)
        lastPaw = paw
        startAnimationIfNeeded()
        return paw
    }

    func setMusicPlaying(_ isPlaying: Bool, at now: CFTimeInterval = CACurrentMediaTime()) {
        musicMotion.setPlaying(isPlaying, at: now)
        if musicMotion.needsFrames { startAnimationIfNeeded() }
    }

    private func startAnimationIfNeeded() {
        needsDisplay = true
        guard animationTimer == nil else { return }
        let timer = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] _ in
            guard let self else { return }
            let now = CACurrentMediaTime()
            self.earMotion.advance(to: now)
            self.cheekHeat.advance(to: now)
            self.musicMotion.advance(to: now)
            if !self.leftMotion.isMoving(at: now), !self.rightMotion.isMoving(at: now),
               !self.earMotion.isMoving, !self.cheekHeat.needsFrames, !self.musicMotion.needsFrames {
                self.finishAnimation()
            } else {
                self.needsDisplay = true
            }
        }
        animationTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    func stopAnimating() {
        cheekHeat = CheekHeat()
        musicMotion = MusicMotion()
        finishAnimation()
    }

    private func finishAnimation() {
        animationTimer?.invalidate()
        animationTimer = nil
        leftMotion.reset()
        rightMotion.reset()
        earMotion = EarMotion()
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        context.clear(dirtyRect)
        let scale = min(bounds.width, bounds.height) / Self.canvas
        context.saveGState()
        context.translateBy(
            x: (bounds.width - Self.canvas * scale) / 2,
            y: (bounds.height - Self.canvas * scale) / 2
        )
        context.scaleBy(x: scale, y: scale)
        context.interpolationQuality = .high
        render(in: context, at: CACurrentMediaTime())
        context.restoreGState()
    }

    func render(in context: CGContext, at now: CFTimeInterval) {
        earMotion.advance(to: now)
        cheekHeat.advance(to: now)
        musicMotion.advance(to: now)
        let left = leftMotion.pose(at: now)
        let right = rightMotion.pose(at: now)
        let body = bodyMovement(left: left, right: right)
        let leftReaches = left.reach > 0
        let rightReaches = right.reach > 0
        let separateEars = earMotion.isMoving || leftReaches || rightReaches

        drawNotes(at: now, in: context)
        context.saveGState()
        context.concatenate(body)
        if let earArtwork, separateEars {
            drawEar(earArtwork.left, pose: earMotion.leftPose, in: context)
            drawEar(earArtwork.right, pose: earMotion.rightPose, in: context)
        }
        let torso: CGImage
        switch (leftReaches, rightReaches) {
        case (true, false): torso = reachingBodies.left
        case (false, true): torso = reachingBodies.right
        case (true, true): torso = reachingBodies.both
        case (false, false): torso = (separateEars ? earArtwork?.body : nil) ?? dog
        }
        drawArtwork(torso, in: Self.artworkBounds, context: context)
        drawBlush(in: context)
        let headphonesOpacity = musicMotion.headphonesOpacity(at: now)
        if headphonesOpacity > 0 {
            context.saveGState()
            context.setAlpha(headphonesOpacity)
            drawArtwork(headphones, in: Self.artworkBounds.offsetBy(dx: 0, dy: 14), context: context)
            context.restoreGState()
        }
        context.restoreGState()

        drawKeyboard(in: context, left: left.pressure, right: right.pressure)
        if lastPaw == .left {
            drawPaw(rightArtwork, at: right, body: body, in: context)
            drawPaw(leftArtwork, at: left, body: body, in: context)
        } else {
            drawPaw(leftArtwork, at: left, body: body, in: context)
            drawPaw(rightArtwork, at: right, body: body, in: context)
        }
    }

    private func drawNotes(at now: CFTimeInterval, in context: CGContext) {
        for note in musicMotion.notes {
            let progress = (now - note.start) / MusicMotion.noteLifetime
            let opacity = min(progress / 0.11, 1, (1 - progress) / 0.44)
            let isLeft = note.variant == 0
            let direction: CGFloat = isLeft ? -1 : 1
            let image = notes[note.variant]
            let height: CGFloat = isLeft ? 126 : 115
            let width = height * CGFloat(image.width) / CGFloat(image.height)
            let x: CGFloat = isLeft ? 114 : 1178
            let y: CGFloat = isLeft ? 228 : 224
            let drift = 56 * progress + 13 * sin(.pi * progress)
            let rise = 155 * progress

            context.saveGState()
            context.setAlpha(opacity)
            context.translateBy(x: x + direction * drift, y: y - rise)
            context.rotate(by: direction * (0.09 + 0.14 * progress))
            drawArtwork(image, in: CGRect(x: -width / 2, y: -height / 2, width: width, height: height), context: context)
            context.restoreGState()
        }
    }

    private func bodyMovement(left: PawMotion.Pose, right: PawMotion.Pose) -> CGAffineTransform {
        // The whole dog follows a long reach. When both paws reach in opposite directions,
        // their pulls balance, so the body does not snap back and forth between letters.
        let weight = max(1, left.reach + right.reach)
        let horizontal = (left.tip.x - leftMotion.rest.x + right.tip.x - rightMotion.rest.x) / weight
        let vertical = (left.tip.y - leftMotion.rest.y + right.tip.y - rightMotion.rest.y) / weight
        let shiftX = 104 * tanh(horizontal / 245)
        let shiftY = 17 * tanh(vertical / 73)
        let angle = shiftX * 0.00028
        let size = 1 - 0.036 * max(abs(shiftX) / 104, max(0, shiftY) / 17)
        let balancePoint = CGPoint(x: 603, y: 850)
        return CGAffineTransform(translationX: balancePoint.x + shiftX, y: balancePoint.y + shiftY)
            .rotated(by: angle)
            .scaledBy(x: size, y: size)
            .translatedBy(x: -balancePoint.x, y: -balancePoint.y)
    }

    private func drawBlush(in context: CGContext) {
        let heat = CGFloat(cheekHeat.level)
        guard heat > 0, let gradient = Self.blushGradient else { return }
        let intensity = heat * heat * (3 - 2 * heat)
        for x: CGFloat in [326, 890] {
            context.saveGState()
            context.setBlendMode(.sourceAtop)
            context.setAlpha(0.28 * intensity)
            context.translateBy(x: x, y: 712)
            context.scaleBy(x: 157, y: 100)
            context.drawRadialGradient(gradient, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: 1, options: [])
            context.restoreGState()
        }
    }

    private func drawEar(_ ear: EarArtwork.Ear, pose: EarMotion.Pose, in context: CGContext) {
        let swing = CGFloat(pose.swing)
        let flex = CGFloat(pose.flex)
        context.saveGState()
        context.translateBy(x: ear.root.x, y: ear.root.y)
        context.rotate(by: ear.direction * 0.18 * swing)
        // Shear and compression increase away from the root so the tip bends on the follow-through.
        context.concatenate(CGAffineTransform(
            a: 1 + 0.045 * swing, b: 0,
            c: -ear.direction * (0.055 * swing - 0.10 * flex), d: 1 - 0.075 * swing + 0.052 * flex,
            tx: 0, ty: 0
        ))
        context.translateBy(x: -ear.root.x, y: -ear.root.y)
        drawArtwork(ear.image, in: ear.bounds, context: context)
        context.restoreGState()
    }

    private func drawArtwork(_ image: CGImage, in rect: CGRect, context: CGContext) {
        context.saveGState()
        context.translateBy(x: 0, y: rect.minY + rect.maxY)
        context.scaleBy(x: 1, y: -1)
        context.draw(image, in: rect)
        context.restoreGState()
    }

    private func drawPaw(_ art: PawArtwork, at pose: PawMotion.Pose, body: CGAffineTransform, in context: CGContext) {
        context.saveGState()
        defer { context.restoreGState() }
        if pose.reach == 0 {
            context.concatenate(body)
            drawArtwork(art.sprite, in: art.bounds, context: context)
            return
        }

        let rest = art.restingTip
        let bodyRest = rest.applying(body)
        let tip = CGPoint(x: pose.tip.x + (bodyRest.x - rest.x) * (1 - pose.reach),
                          y: pose.tip.y + (bodyRest.y - rest.y) * (1 - pose.reach))
        let angle = atan2(body.b, body.a) - 0.58 * tanh((tip.x - bodyRest.x) / 153)
        let size = hypot(body.a, body.b)
        let paw = CGAffineTransform(translationX: tip.x, y: tip.y)
            .rotated(by: angle)
            .scaledBy(x: size, y: size * (1 - 0.035 * pose.pressure))
            .translatedBy(x: -rest.x, y: -rest.y)
        let root = art.shoulder.applying(body).applying(paw.inverted())
        let artwork = art.extended(to: root) ?? (art.sprite, art.bounds)
        context.concatenate(paw)
        drawArtwork(artwork.image, in: artwork.bounds, context: context)
    }

    private func drawKeyboard(in context: CGContext, left: CGFloat, right: CGFloat) {
        let chassis = PetKeyboard.chassis
        context.saveGState()
        context.setShadow(offset: CGSize(width: 0, height: -12), blur: 20, color: color(0x37251F, alpha: 0.26))
        fill(chassis.offsetBy(dx: 0, dy: 13), radius: 36, with: color(0x604339), in: context)
        context.restoreGState()
        fill(chassis, radius: 36, with: color(0xB58C74), in: context)
        fill(chassis.insetBy(dx: 12, dy: 11), radius: 29, with: color(0x7A5C50), in: context)

        let leftKey = leftMotion.key
        let rightKey = rightMotion.key
        for key in keyboard.keys {
            let pressure = max(key == leftKey ? left : 0, key == rightKey ? right : 0)
            drawKey(key.rect, pressure: pressure, in: context)
        }
    }

    private func drawKey(_ rect: CGRect, pressure: CGFloat, in context: CGContext) {
        fill(rect.offsetBy(dx: 0, dy: PetKeyboard.keyTravel), radius: 8, with: color(0x523C35), in: context)
        let face = rect.offsetBy(dx: 0, dy: PetKeyboard.keyTravel * pressure)
        fill(face, radius: 8, with: color(0xE7D0BE), in: context)
        if pressure > 0 {
            fill(face, radius: 8, with: color(0xF8A46F, alpha: pressure), in: context)
        }
        let gleam = CGRect(x: face.minX + 9, y: face.minY + 4, width: face.width - 18, height: 2)
        fill(gleam, radius: 1, with: color(0xFFF3DD, alpha: 0.54), in: context)
    }

    private func fill(_ rect: CGRect, radius: CGFloat, with color: CGColor, in context: CGContext) {
        context.setFillColor(color)
        context.addPath(CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil))
        context.fillPath()
    }

    private func color(_ value: UInt32, alpha: CGFloat = 1) -> CGColor {
        CGColor(
            red: CGFloat((value >> 16) & 255) / 255,
            green: CGFloat((value >> 8) & 255) / 255,
            blue: CGFloat(value & 255) / 255,
            alpha: alpha
        )
    }
}
