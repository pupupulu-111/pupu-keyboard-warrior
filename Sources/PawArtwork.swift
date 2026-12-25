import CoreGraphics
import Foundation

struct PawArtwork {
    private static let shoulderY: CGFloat = 844
    private static let featherLength: CGFloat = 54
    private static let wristY: CGFloat = 942
    private static let centerX: CGFloat = 603
    private static let bitmapInfo = CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue)
        .union(.byteOrder32Big)

    let bounds: CGRect
    let shoulder: CGPoint
    let restingTip: CGPoint
    let sprite: CGImage
    private let pixels: Data
    private let undercoat: CGImage

    static func restingTip(for paw: PetPaw) -> CGPoint {
        CGPoint(x: paw == .left ? 251 : 955, y: 1025)
    }

    init?(image: CGImage, paw: PetPaw) {
        let mirrored = paw == .right
        let leftBounds = CGRect(x: 164, y: 824, width: 270, height: 250)
        let rect = CGRect(x: mirrored ? 2 * Self.centerX - leftBounds.maxX : leftBounds.minX,
                          y: leftBounds.minY, width: leftBounds.width, height: leftBounds.height)
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let art = Self.bitmap(width: Int(rect.width), height: Int(rect.height), space: space),
              let body = Self.bitmap(width: image.width, height: image.height, space: space) else { return nil }

        // Keep the shoulder fade in the source pixels so it can follow the body during a reach.
        art.saveGState()
        art.translateBy(x: -rect.minX, y: rect.maxY)
        art.scaleBy(x: 1, y: -1)
        art.clip(to: CGRect(x: rect.minX, y: Self.shoulderY, width: rect.width, height: rect.maxY - Self.shoulderY))
        art.addPath(Self.outline(mirrored: mirrored))
        art.clip()
        art.translateBy(x: 0, y: CGFloat(image.height))
        art.scaleBy(x: 1, y: -1)
        let fullImage = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        art.draw(image, in: fullImage)
        art.restoreGState()
        if let feather = CGGradient(colorsSpace: space, colors: [CGColor(gray: 0, alpha: 0), CGColor(gray: 0, alpha: 1)] as CFArray,
                                    locations: [0, 1]) {
            art.setBlendMode(.destinationIn)
            let shoulder = rect.maxY - Self.shoulderY
            art.drawLinearGradient(feather, start: CGPoint(x: 0, y: shoulder),
                                   end: CGPoint(x: 0, y: shoulder - Self.featherLength), options: [.drawsAfterEndLocation])
        }

        body.draw(image, in: fullImage)
        guard let sprite = art.makeImage(), let pixels = art.data,
              let undercoat = Self.makeUndercoat(in: rect, from: body, mirrored: mirrored, space: space) else { return nil }
        self.bounds = rect
        self.shoulder = CGPoint(x: mirrored ? 2 * Self.centerX - 265 : 265, y: Self.shoulderY)
        self.restingTip = Self.restingTip(for: paw)
        self.sprite = sprite
        self.pixels = Data(bytes: pixels, count: art.bytesPerRow * art.height)
        self.undercoat = undercoat
    }

    func extended(to root: CGPoint) -> (image: CGImage, bounds: CGRect)? {
        let wrist = Self.wristY
        let length = wrist - root.y
        guard length > 0, let space = sprite.colorSpace else { return nil }

        let shift = root.x - shoulder.x
        let left = floor(bounds.minX + min(0, shift))
        let right = ceil(bounds.maxX + max(0, shift))
        let top = floor(root.y)
        let width = Int(right - left)
        let height = Int(bounds.maxY - top)
        let stride = width * 4
        let feather = min(Self.featherLength, length * 0.55)
        let extensionAmount = max(length - (wrist - shoulder.y), abs(shift) * 0.6)
        let narrowing = 0.40 * CGFloat(Self.smooth(Double(extensionAmount / 130)))
        var output = Data(count: stride * height)

        // Deform the shoulder and forearm as one piece. Copy the round paw below the
        // wrist pixel for pixel so the painted shape and grain survive a long reach.
        pixels.withUnsafeBytes { (source: UnsafeRawBufferPointer) in
            output.withUnsafeMutableBytes { (destination: UnsafeMutableRawBufferPointer) in
                let source = source.bindMemory(to: UInt8.self)
                let destination = destination.bindMemory(to: UInt8.self)
                let sourceStride = sprite.bytesPerRow
                guard let sourceBase = source.baseAddress, let destinationBase = destination.baseAddress else { return }
                let roundPawRow = Int(wrist - bounds.minY)
                let roundPawColumn = Int(bounds.minX - left) * 4
                for row in roundPawRow..<sprite.height {
                    let target = (row - roundPawRow + Int(wrist - top)) * stride + roundPawColumn
                    let start = row * sourceStride
                    memcpy(destinationBase + target, sourceBase + start, sourceStride)
                }

                for row in 0..<Int(wrist - top) {
                    let distance = top + CGFloat(row) + 0.5 - root.y
                    guard distance >= 0 else { continue }

                    // Keep the soft shoulder edge short as the opaque part of the arm lengthens.
                    let progress = max(0, (distance - feather) / (length - feather))
                    let blend = CGFloat(Self.smooth(Double(distance / length)))
                    let sourceY = shoulder.y + Self.featherLength * min(1, distance / feather)
                        + (wrist - shoulder.y - Self.featherLength) * progress
                    let rowPosition = sourceY - bounds.minY - 0.5
                    let sourceRow = Int(rowPosition)
                    let fractionY = rowPosition - CGFloat(sourceRow)
                    let rowShift = shift * (1 - blend)
                    let scale = 1 - narrowing * (1 - blend * blend)
                    let origin = shoulder.x + rowShift - (shoulder.x - bounds.minX - 0.5) * scale
                    let start = max(0, Int(ceil(origin - left - 0.5)))
                    let end = min(width, Int(ceil(origin + CGFloat(sprite.width - 1) * scale - left - 0.5)))

                    for column in start..<end {
                        let position = (left + CGFloat(column) + 0.5 - origin) / scale
                        let sourceColumn = Int(position)
                        let fractionX = position - CGFloat(sourceColumn)
                        let upper = sourceRow * sourceStride + sourceColumn * 4
                        let lower = upper + sourceStride
                        let target = row * stride + column * 4
                        for channel in 0..<4 {
                            let a = CGFloat(source[upper + channel])
                            let b = CGFloat(source[lower + channel])
                            let near = a + (CGFloat(source[upper + 4 + channel]) - a) * fractionX
                            let far = b + (CGFloat(source[lower + 4 + channel]) - b) * fractionX
                            destination[target + channel] = UInt8(clamping: Int((near + (far - near) * fractionY).rounded()))
                        }
                    }
                }
            }
        }

        guard let provider = CGDataProvider(data: output as CFData),
              let image = CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32,
                                  bytesPerRow: stride, space: space, bitmapInfo: Self.bitmapInfo,
                                  provider: provider, decode: nil, shouldInterpolate: true,
                                  intent: .defaultIntent) else { return nil }
        return (image, CGRect(x: left, y: top, width: right - left, height: bounds.maxY - top))
    }

    static func removing(_ paws: [Self], from image: CGImage) -> CGImage? {
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let torso = bitmap(width: image.width, height: image.height, space: space) else { return nil }

        // Join the shoulder paint to the body at its original pixel size, before any body
        // rotation or screen scaling can turn the edges of the patch into visible seams.
        torso.interpolationQuality = .none
        torso.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        torso.setBlendMode(.copy)
        for paw in paws {
            let rect = paw.bounds
            torso.draw(paw.undercoat, in: CGRect(x: rect.minX, y: CGFloat(image.height) - rect.maxY,
                                                width: rect.width, height: rect.height))
        }
        return torso.makeImage()
    }

    private static func outline(mirrored: Bool) -> CGPath {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: 239, y: 830))
        path.addCurve(to: CGPoint(x: 355, y: 880), control1: CGPoint(x: 271, y: 855), control2: CGPoint(x: 320, y: 875))
        path.addCurve(to: CGPoint(x: 337, y: 974), control1: CGPoint(x: 367, y: 898), control2: CGPoint(x: 366, y: 933))
        path.addCurve(to: CGPoint(x: 249, y: 1038), control1: CGPoint(x: 317, y: 1012), control2: CGPoint(x: 279, y: 1038))
        path.addCurve(to: CGPoint(x: 174, y: 976), control1: CGPoint(x: 206, y: 1038), control2: CGPoint(x: 174, y: 1011))
        path.addQuadCurve(to: CGPoint(x: 239, y: 830), control: CGPoint(x: 176, y: 910))
        path.closeSubpath()

        var mirror = CGAffineTransform(a: -1, b: 0, c: 0, d: 1, tx: 2 * centerX, ty: 0)
        return mirrored ? path.copy(using: &mirror) ?? path : path
    }

    private static func bitmap(width: Int, height: Int, space: CGColorSpace) -> CGContext? {
        CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                  space: space, bitmapInfo: bitmapInfo.rawValue)
    }

    private static func makeUndercoat(
        in rect: CGRect, from body: CGContext, mirrored: Bool, space: CGColorSpace
    ) -> CGImage? {
        // Follow the jaw's underside separately from the torso's outline. At the outer edge
        // the old paw clears just below the cheek, and farther in, the paint blends into the fur.
        let width = Int(rect.width)
        let height = Int(rect.height)
        guard let patch = bitmap(width: width, height: height, space: space),
              let original = body.data?.assumingMemoryBound(to: UInt8.self),
              let paint = patch.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        let cheekX = mirrored ? 236.0 : 240.0
        let cheekY = mirrored ? 830.0 : 829.0
        let pigment = [245.0, 231.0, 230.0, 255.0]

        func jawHeight(at x: Double) -> Double {
            cheekY + 75 * (1 - exp(-max(0, x - cheekX) / 102))
        }

        for row in 0..<height {
            let y = Int(rect.minY) + row
            let neckInset = 14 * smooth((Double(y) - cheekY) / 58)
            let bellyWidth = (cheekX + 14 - 220) * smooth((Double(y) - 878) / 192)
            let edge = cheekX + neckInset - bellyWidth
            let lowerFade = 1 - smooth((Double(y) - 1035) / 38)
            for column in 0..<width {
                let x = Int(rect.minX) + column
                let canonical = Double(mirrored ? Int(2 * centerX) - x : x)
                let jaw = jawHeight(at: canonical)
                let depth = canonical - edge
                let join = 3 + 15 * smooth(depth / 45)
                let outerFade = smooth((canonical - 165) / 9)
                let innerFade = 1 - smooth((canonical - 368) / 65)
                let weight = smooth((Double(y) - jaw) / join) * lowerFade * outerFade * innerFade
                let textureX = 385 + Int((canonical - 225) * 0.55)
                let offset = (jawHeight(at: Double(textureX)) - jaw) * (1 - smooth((Double(y) - 886) / 95))
                let textureY = y + Int(offset.rounded())
                let nearest = mirrored ? Int(2 * centerX) - textureX : textureX
                let source = original + textureY * body.bytesPerRow + nearest * 4
                let current = original + y * body.bytesPerRow + x * 4
                let target = paint + row * patch.bytesPerRow + column * 4
                let alpha = smooth((depth + 2) / 4)
                let shadow = 0.76 * (1 - smooth(depth / 85))
                for channel in 0..<4 {
                    let restored = (Double(source[channel]) * (1 - shadow) + pigment[channel] * shadow) * alpha
                    target[channel] = UInt8((Double(current[channel]) * (1 - weight) + restored * weight).rounded())
                }
            }
        }
        return patch.makeImage()
    }

    private static func smooth(_ value: Double) -> Double {
        let t = min(1, max(0, value))
        return t * t * (3 - 2 * t)
    }
}
