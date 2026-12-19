import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

public enum ExportFormat: String, CaseIterable, Sendable {
    case jpeg
    case png
    case tiff
    case heic
    case avif

    public var fileExtension: String {
        switch self {
        case .jpeg: return "jpg"
        case .png: return "png"
        case .tiff: return "tif"
        case .heic: return "heic"
        case .avif: return "avif"
        }
    }

    public var utTypeIdentifier: String {
        switch self {
        case .jpeg: return UTType.jpeg.identifier
        case .png: return UTType.png.identifier
        case .tiff: return UTType.tiff.identifier
        case .heic: return UTType.heic.identifier
        case .avif: return "public.avif"
        }
    }

    public var displayName: String {
        switch self {
        case .jpeg: return "JPEG"
        case .png: return "PNG"
        case .tiff: return "TIFF"
        case .heic: return "HEIC"
        case .avif: return "AVIF"
        }
    }

    public var supportsQuality: Bool {
        switch self {
        case .jpeg, .heic, .avif: return true
        case .png, .tiff: return false
        }
    }

    public var supportsBitDepthSelection: Bool {
        self == .tiff
    }

    public var isSupportedBySystem: Bool {
        guard let supported = CGImageDestinationCopyTypeIdentifiers() as? [String] else {
            return self == .jpeg || self == .png || self == .tiff
        }
        return supported.contains(utTypeIdentifier)
    }

    public static var supportedFormats: [ExportFormat] {
        allCases.filter(\.isSupportedBySystem)
    }
}

public enum ExportBitDepth: Int, CaseIterable, Sendable {
    case eight = 8
    case sixteen = 16
}

public struct ExportOptions: Sendable {
    public var format: ExportFormat
    /// Lossy compression quality in 1...100 (used for JPEG, HEIC, AVIF).
    public var quality: Int
    /// Bit depth for TIFF export (8 or 16).
    public var tiffBitDepth: ExportBitDepth
    /// Optional maximum edge length in pixels. `nil` keeps original resolution.
    public var maxDimension: Int?

    public init(
        format: ExportFormat = .jpeg,
        quality: Int = 90,
        tiffBitDepth: ExportBitDepth = .eight,
        maxDimension: Int? = nil
    ) {
        self.format = format
        self.quality = min(100, max(1, quality))
        self.tiffBitDepth = tiffBitDepth
        self.maxDimension = maxDimension.map { max(16, min(16384, $0)) }
    }
}

public enum ImageExporter {
    public static func targetSize(forWidth width: Int, height: Int, maxDimension: Int?) -> (width: Int, height: Int) {
        guard width > 0, height > 0 else { return (1, 1) }
        guard let maxDim = maxDimension else { return (width, height) }
        let limit = max(16, min(16384, maxDim))
        let longest = max(width, height)
        guard longest > limit else { return (width, height) }
        let scale = Double(limit) / Double(longest)
        return (max(1, Int((Double(width) * scale).rounded())),
                max(1, Int((Double(height) * scale).rounded())))
    }

    /// Encodes a `CGImage` using `CGImageDestination` (encoding only; decoding stays in CImageDecoder).
    public static func encode(image: CGImage, options: ExportOptions) throws -> Data {
        let prepared = try prepareBitmap(from: image, options: options)
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(
            data,
            options.format.utTypeIdentifier as CFString,
            1,
            nil
        ) else {
            throw ViewerError.localized(.errorExportFailed)
        }

        var properties: [CFString: Any] = [:]
        if options.format.supportsQuality {
            let clamped = Double(min(100, max(1, options.quality))) / 100.0
            properties[kCGImageDestinationLossyCompressionQuality] = clamped
        }
        if options.format == .tiff {
            properties[kCGImagePropertyTIFFDictionary] = [
                kCGImagePropertyTIFFCompression: 5 // LZW lossless
            ]
        }

        CGImageDestinationAddImage(destination, prepared, properties as CFDictionary)
        guard CGImageDestinationFinalize(destination), data.length > 0 else {
            throw ViewerError.localized(.errorExportFailed)
        }
        return data as Data
    }

    @discardableResult
    public static func export(image: CGImage, to url: URL, options: ExportOptions) throws -> Int {
        let encoded = try encode(image: image, options: options)
        try encoded.write(to: url, options: .atomic)
        return encoded.count
    }

    /// Produces a flat SDR bitmap suitable for the target format & dimensions.
    /// Converts floating-point/HDR sources to sRGB/Display P3 so exported files always match preview.
    public static func prepareSDRImage(from source: CGImage, targetWidth: Int? = nil, targetHeight: Int? = nil) throws -> CGImage {
        let w = max(1, targetWidth ?? source.width)
        let h = max(1, targetHeight ?? source.height)
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
        let isFloatOrHDR = source.bitmapInfo.contains(.floatComponents)
            || (source.colorSpace.map { CGColorSpaceUsesITUR_2100TF($0) || CGColorSpaceUsesExtendedRange($0) } ?? false)
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
        guard let ctx = CGContext(
            data: nil,
            width: w,
            height: h,
            bitsPerComponent: 8,
            bytesPerRow: w * 4,
            space: colorSpace,
            bitmapInfo: bitmapInfo
        ) else {
            throw ViewerError.localized(.errorCannotCreateBitmap)
        }
        ctx.interpolationQuality = .high
        let rect = CGRect(x: 0, y: 0, width: w, height: h)
        if isFloatOrHDR {
            _ = ctx.setEDRTargetHeadroom(1.0)
            if !ctx.draw(source, in: rect, by: .default, options: nil) {
                ctx.draw(source, in: rect)
            }
        } else {
            ctx.draw(source, in: rect)
        }
        guard let out = ctx.makeImage() else {
            throw ViewerError.localized(.errorCannotCreateBitmap)
        }
        return out
    }

    private static func prepareBitmap(from source: CGImage, options: ExportOptions) throws -> CGImage {
        let target = targetSize(forWidth: source.width, height: source.height, maxDimension: options.maxDimension)
        let w = target.width
        let h = target.height
        let isFloatOrHDR = source.bitmapInfo.contains(.floatComponents)
            || (source.colorSpace.map { CGColorSpaceUsesITUR_2100TF($0) || CGColorSpaceUsesExtendedRange($0) } ?? false)
        let needsResize = w != source.width || h != source.height

        // Formats without alpha support (JPEG) should be flattened onto white so transparent PNGs don't turn black.
        let flattenAlpha = (options.format == .jpeg)

        let use16Bit = options.format == .tiff && options.tiffBitDepth == .sixteen
        if use16Bit {
            let space = (source.colorSpace?.isWideGamutRGB == true)
                ? (CGColorSpace(name: CGColorSpace.displayP3) ?? CGColorSpace(name: CGColorSpace.sRGB)!)
                : CGColorSpace(name: CGColorSpace.sRGB)!
            let info = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder16Little.rawValue
            guard let ctx = CGContext(
                data: nil,
                width: w,
                height: h,
                bitsPerComponent: 16,
                bytesPerRow: w * 8,
                space: space,
                bitmapInfo: info
            ) else {
                throw ViewerError.localized(.errorCannotCreateBitmap)
            }
            ctx.interpolationQuality = .high
            let rect = CGRect(x: 0, y: 0, width: w, height: h)
            if isFloatOrHDR {
                _ = ctx.setEDRTargetHeadroom(1.0)
                if !ctx.draw(source, in: rect, by: .default, options: nil) {
                    ctx.draw(source, in: rect)
                }
            } else {
                ctx.draw(source, in: rect)
            }
            guard let image = ctx.makeImage() else {
                throw ViewerError.localized(.errorCannotCreateBitmap)
            }
            return image
        }

        if !needsResize && !isFloatOrHDR && !flattenAlpha && source.bitsPerComponent == 8 {
            return source
        }

        let space = (source.colorSpace?.isWideGamutRGB == true)
            ? (CGColorSpace(name: CGColorSpace.displayP3) ?? CGColorSpace(name: CGColorSpace.sRGB)!)
            : CGColorSpace(name: CGColorSpace.sRGB)!
        let alphaInfo: CGImageAlphaInfo = flattenAlpha ? .noneSkipLast : .premultipliedLast
        let info = alphaInfo.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
        guard let ctx = CGContext(
            data: nil,
            width: w,
            height: h,
            bitsPerComponent: 8,
            bytesPerRow: w * 4,
            space: space,
            bitmapInfo: info
        ) else {
            throw ViewerError.localized(.errorCannotCreateBitmap)
        }
        ctx.interpolationQuality = .high
        let rect = CGRect(x: 0, y: 0, width: w, height: h)
        if flattenAlpha {
            ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
            ctx.fill(rect)
        }
        if isFloatOrHDR {
            _ = ctx.setEDRTargetHeadroom(1.0)
            if !ctx.draw(source, in: rect, by: .default, options: nil) {
                ctx.draw(source, in: rect)
            }
        } else {
            ctx.draw(source, in: rect)
        }
        guard let image = ctx.makeImage() else {
            throw ViewerError.localized(.errorCannotCreateBitmap)
        }
        return image
    }
}
