import Foundation
import ImageIO
import CoreGraphics
import CryptoKit
import UniformTypeIdentifiers

/// Content-addressed files, separate from V7 Photos. Stage on a background
/// worker before a drop. No GC until reference and backup integration passes.
struct JournalMediaStore {
    let root: URL

    func stage(_ data: Data, kind: JournalMedia.Kind) throws -> JournalMedia {
        let asset = try describe(data, kind: kind)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let destination = try url(for: asset)
        if !FileManager.default.fileExists(atPath: destination.path) {
            try data.write(to: destination, options: .atomic)
        }
        try verify(asset)
        return asset
    }

    func url(for asset: JournalMedia) throws -> URL {
        guard asset.valid else { throw JournalDataError.invalid }
        return root.appendingPathComponent(asset.filename, isDirectory: false)
    }

    func url(forKey key: String) -> URL? {
        let parts = key.split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count == 2, let kind = JournalMedia.Kind(rawValue: String(parts[0])),
              parts[1].utf8.count == 64,
              parts[1].utf8.allSatisfy({ (48...57).contains($0) || (97...102).contains($0) }) else { return nil }
        return root.appendingPathComponent(String(parts[1]) + (kind == .sticker ? ".png" : ".jpg"))
    }

    func verify(_ asset: JournalMedia) throws {
        let file = try url(for: asset)
        let values = try file.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
        guard values.isRegularFile == true, values.isSymbolicLink != true,
              values.fileSize == asset.bytes else { throw JournalDataError.missingAsset }
        let bytes = try Data(contentsOf: file, options: .mappedIfSafe)
        guard try describe(bytes, kind: asset.kind) == asset else { throw JournalDataError.missingAsset }
    }

    private func describe(_ data: Data, kind: JournalMedia.Kind) throws -> JournalMedia {
        guard !data.isEmpty, data.count <= 15_000_000,
              let source = CGImageSourceCreateWithData(data as CFData, nil),
              CGImageSourceGetCount(source) == 1,
              let type = CGImageSourceGetType(source),
              (type as String) == (kind == .sticker ? UTType.png.identifier : UTType.jpeg.identifier),
              let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let w = (props[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue,
              let h = (props[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue,
              w > 0, h > 0, w <= 4096, h <= 4096,
              CGImageSourceGetStatus(source) == .statusComplete,
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil),
              image.width == w, image.height == h else { throw JournalDataError.invalid }
        if kind == .sticker {
            switch image.alphaInfo {
            case .premultipliedFirst, .premultipliedLast, .first, .last: break
            default: throw JournalDataError.invalid
            }
        }
        let hash = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        let asset = JournalMedia(sha: hash, kind: kind, bytes: data.count, width: w, height: h)
        guard asset.valid else { throw JournalDataError.invalid }
        return asset
    }
}
