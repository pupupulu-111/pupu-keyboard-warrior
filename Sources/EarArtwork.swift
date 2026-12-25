import CoreGraphics
import Foundation

struct EarArtwork {
    struct Ear {
        let image: CGImage
        let bounds: CGRect
        let root: CGPoint
        let direction: CGFloat
    }

    let body: CGImage
    let left: Ear
    let right: Ear

    private static let bitmapInfo = CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue)
        .union(.byteOrder32Big)

    init?(image: CGImage) {
        guard image.width == 1254, image.height == 1254,
              let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
              let canvas = CGContext(
                data: nil, width: image.width, height: image.height,
                bitsPerComponent: 8, bytesPerRow: image.width * 4,
                space: colorSpace, bitmapInfo: Self.bitmapInfo.rawValue
              ), let pixels = canvas.data else { return nil }

        canvas.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        let leftBounds = CGRect(x: 72, y: 260, width: 182, height: 382)
        let rightBounds = CGRect(x: 978, y: 260, width: 185, height: 382)
        guard let leftImage = Self.separateEar(in: leftBounds, from: pixels, stride: canvas.bytesPerRow, space: colorSpace),
              let rightImage = Self.separateEar(in: rightBounds, from: pixels, stride: canvas.bytesPerRow, space: colorSpace),
              let bodyImage = canvas.makeImage() else { return nil }

        body = bodyImage
        left = Ear(image: leftImage, bounds: leftBounds, root: CGPoint(x: 228, y: 272), direction: 1)
        right = Ear(image: rightImage, bounds: rightBounds, root: CGPoint(x: 995, y: 272), direction: -1)
    }

    private static func separateEar(
        in rect: CGRect, from body: UnsafeMutableRawPointer, stride: Int, space: CGColorSpace
    ) -> CGImage? {
        let width = Int(rect.width)
        let height = Int(rect.height)
        let originX = Int(rect.minX)
        let originY = Int(rect.minY)
        let earStride = width * 4
        var contents = Data(count: earStride * height)
        contents.withUnsafeMutableBytes { (target: UnsafeMutableRawBufferPointer) in
            guard let ear = target.baseAddress else { return }
            for row in 0..<height {
                let bodyRow = (originY + row) * stride + originX * 4
                let earRow = row * earStride
                for column in 0..<width {
                    let offset = bodyRow + column * 4
                    let pixel = body.advanced(by: offset)
                    let channels = pixel.assumingMemoryBound(to: UInt8.self)
                    let alpha = Int(channels[3])
                    let green = Int(channels[1])
                    let redMinusBlue = Int(channels[0]) - Int(channels[2])
                    // Preserve the original painted pixels. Ivory and pink pixels belong to the head.
                    guard alpha > 0, green * 100 < 76 * alpha, redMinusBlue * 100 > 10 * alpha else { continue }
                    ear.advanced(by: earRow + column * 4).copyMemory(from: pixel, byteCount: 4)
                    pixel.storeBytes(of: UInt32(0), as: UInt32.self)
                }
            }
        }
        guard let provider = CGDataProvider(data: contents as CFData) else { return nil }
        return CGImage(
            width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: earStride,
            space: space, bitmapInfo: bitmapInfo, provider: provider,
            decode: nil, shouldInterpolate: true, intent: .defaultIntent
        )
    }
}
