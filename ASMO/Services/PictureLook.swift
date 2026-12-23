#if os(macOS)
import AppKit
import CoreImage

/// Diagrams and drawings are drawn dark on white (their files stay that way, to share and to open elsewhere). 逐日 is
/// dark: what it shows is the same picture turned round, white to the page's own colour and black to its ink, every
/// other colour keeping its hue.
@MainActor
enum PictureLook {
    static let paper = NSColor(srgbRed: 0x22 / 255, green: 0x20 / 255, blue: 0x1e / 255, alpha: 1)
    private static let ink = (r: 0xf3 / 255.0, g: 0xef / 255.0, b: 0xe9 / 255.0)
    // The sums are done on the colours as written (sRGB), not on light.
    private static let context = CIContext(options: [.workingColorSpace: NSNull(), .outputColorSpace: NSNull()])
    private static var made: [Int: NSImage] = [:]

    static func dark(_ image: CGImage) -> CGImage? {
        let turned = CIImage(cgImage: image, options: [.colorSpace: NSNull()])
            .applyingFilter("CIColorInvert").applyingFilter("CIHueAdjust", parameters: [kCIInputAngleKey: Double.pi])
            .applyingFilter("CIColorClamp")
        let low = (r: paper.redComponent, g: paper.greenComponent, b: paper.blueComponent)
        let toned = turned.applyingFilter("CIColorMatrix", parameters: [
            "inputRVector": CIVector(x: ink.r - low.r, y: 0, z: 0, w: 0),
            "inputGVector": CIVector(x: 0, y: ink.g - low.g, z: 0, w: 0),
            "inputBVector": CIVector(x: 0, y: 0, z: ink.b - low.b, w: 0),
            "inputBiasVector": CIVector(x: low.r, y: low.g, z: low.b, w: 0),
        ])
        return context.createCGImage(toned, from: toned.extent, format: .RGBA8, colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!)
    }

    static func dark(_ image: NSImage) -> NSImage {
        guard let picture = image.cgImage(forProposedRect: nil, context: nil, hints: nil), let turned = dark(picture) else { return image }
        return NSImage(cgImage: turned, size: image.size)
    }

    /// A diagram's page (PDF), dark, with pixels enough to be opened large.
    static func dark(pdf page: NSPDFImageRep) -> NSImage? {
        let size = page.bounds.size
        let scale = min(4, 8_000 / max(size.width, size.height, 1))
        guard let context = CGContext(data: nil, width: Int(size.width * scale), height: Int(size.height * scale), bitsPerComponent: 8,
                                      bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.setFillColor(.white)
        context.fill(CGRect(x: 0, y: 0, width: size.width * scale, height: size.height * scale))
        context.scaleBy(x: scale, y: scale)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        page.draw(in: CGRect(origin: .zero, size: size))
        NSGraphicsContext.restoreGraphicsState()
        return context.makeImage().flatMap(dark).map { NSImage(cgImage: $0, size: size) }
    }

    /// A page's diagrams, shown dark. Only how they are drawn on screen: the page keeps the picture it has.
    static func darkenDiagrams(in text: NSAttributedString) {
        text.enumerateAttribute(.attachment, in: NSRange(location: 0, length: text.length)) { value, _, _ in
            guard let attachment = value as? NSTextAttachment, PageMarkdown.diagramSource(attachment) != nil,
                  let data = attachment.fileWrapper?.regularFileContents else { return }
            let key = data.hashValue
            if made[key] == nil { made[key] = NSImage(data: data).map(dark) }
            if let image = made[key] { attachment.attachmentCell = NSTextAttachmentCell(imageCell: image) }
        }
    }
}
#endif
