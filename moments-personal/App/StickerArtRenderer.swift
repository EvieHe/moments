import Foundation
import CryptoKit
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

struct StickerArtOrigin: Codable, Equatable, Sendable {
    let original: String
    let recipe: StickerArtRecipe
    let version: Int
    var input: String? = nil
    var renderInput: String {input ?? original}
}

extension PersonalSticker {
    func artInput(for recipe:StickerArtRecipe?)->String {
        guard recipe?.style == .colorOnly else {return originalAsset}
        if let collectionArt {
            return collectionArt.recipe?.style == .colorOnly ? (collectionArt.input ?? originalAsset):displayAsset
        }
        if let artOrigin,artOrigin.recipe.style == .colorOnly {return artOrigin.renderInput}
        return displayAsset
    }
}

extension PersonalLayer {
    func artInput(for recipe:StickerArtRecipe?)->String {
        if recipe?.style == .colorOnly {return artColorBase ?? sticker}
        return artOriginal ?? sticker
    }
    mutating func inheritArt(_ origin:StickerArtOrigin?) {
        artOriginal=origin?.original
        if let origin,origin.recipe.style == .colorOnly,origin.renderInput != sticker {
            artColorBase=origin.renderInput
        } else {artColorBase=nil}
    }
    mutating func applyArtAppearance(_ output:String,recipe:StickerArtRecipe?) {
        let root=artOriginal ?? sticker,input=artInput(for:recipe)
        sticker=output
        artOriginal=output==root ? nil:root
        artColorBase=recipe?.style == .colorOnly && output != input && output != root ? input:nil
    }
}

// Disposable, versioned local render cache. It never owns notebook media.
actor StickerArtDiskCache {
    static let shared = StickerArtDiskCache()
    private let byteLimit = 64 * 1024 * 1024
    private let entryLimit = 48
    private struct Entry: Codable {
        let key: String
        let digest: String
        let png: Data
    }
    private func digest(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
    func location(directory: URL, key: String) -> URL {
        directory.appendingPathComponent(digest(Data(key.utf8)) + ".artcache")
    }
    func read(directory: URL, key: String) -> Data? {
        let url = location(directory: directory, key: key)
        let fm = FileManager.default
        guard let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize,
              size > 0, size <= byteLimit,
              let data = try? Data(contentsOf: url),
              let entry = try? PropertyListDecoder().decode(Entry.self, from: data),
              entry.key == key, digest(entry.png) == entry.digest,
              StickerArtRenderer.isCompleteArtPNG(entry.png) else {
            try? fm.removeItem(at: url)
            return nil
        }
        try? fm.setAttributes([.modificationDate: Date()], ofItemAtPath: url.path)
        return entry.png
    }
    // A memory hit may come from another notebook/root or from a render
    // requested without a durable cache. Populate the requested cache once.
    func ensurePresent(directory:URL,key:String,png:Data) {
        guard !FileManager.default.fileExists(atPath:location(directory:directory,key:key).path) else {return}
        write(directory:directory,key:key,png:png)
    }
    func write(directory: URL, key: String, png: Data) {
        guard !Task.isCancelled, png.count < byteLimit,StickerArtRenderer.isCompleteArtPNG(png) else { return }
        let fm = FileManager.default
        do {
            try fm.createDirectory(at: directory, withIntermediateDirectories: true)
            var excluded = directory
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try? excluded.setResourceValues(values)
            let encoder = PropertyListEncoder()
            encoder.outputFormat = .binary
            let data = try encoder.encode(Entry(key: key, digest: digest(png), png: png))
            guard data.count <= byteLimit else { return }
            try data.write(to: location(directory: directory, key: key), options: .atomic)
            prune(directory)
        } catch {
            // Cache failures are misses, not failed artwork saves.
        }
    }
    private func prune(_ directory: URL) {
        let fm = FileManager.default
        let keys: Set<URLResourceKey> = [.fileSizeKey, .contentModificationDateKey, .isRegularFileKey]
        guard let urls = try? fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: Array(keys)) else { return }
        let entries = urls.compactMap { url -> (URL, Int, Date)? in
            guard url.pathExtension == "artcache",
                  let v = try? url.resourceValues(forKeys: keys), v.isRegularFile == true,
                  let size = v.fileSize else { return nil }
            return (url, size, v.contentModificationDate ?? .distantPast)
        }.sorted { $0.2 > $1.2 }
        var bytes = 0, count = 0
        for (url, size, _) in entries {
            if count >= entryLimit || size > byteLimit - bytes {
                try? fm.removeItem(at: url)
            } else {
                count += 1; bytes += size
            }
        }
    }
}

/// First native implementation: region palette + layered procedural marks.
/// No model, network, bundled photographic texture or destructive edit.
enum StickerArtRenderer {
    static let version = 2
    static func version(for recipe:StickerArtRecipe)->Int {recipe.isLegacy ? version:6}
    static let previewEdge = 480
    static let saveEdge = 1600

    private static func raster(_ image:CGImage,width:Int,height:Int)throws->StickerArtKernel.Raster {
        var bytes=[UInt8](repeating:0,count:width*height*4)
        let success=bytes.withUnsafeMutableBytes { buffer -> Bool in
            guard let context=CGContext(data:buffer.baseAddress,width:width,height:height,
                bitsPerComponent:8,bytesPerRow:width*4,space:(CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()),
                bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue) else { return false }
            context.interpolationQuality = .high
            context.draw(image,in:CGRect(x:0,y:0,width:width,height:height))
            return true
        }
        guard success else { throw StickerArtError.invalid }
        return StickerArtKernel.Raster(width:width,height:height,bytes:bytes)
    }
    private static let cache:NSCache<NSString,NSData> = {
        let c=NSCache<NSString,NSData>(); c.totalCostLimit=48*1024*1024;c.countLimit=64;return c
    }()
    static func render(_ data:Data, recipe:StickerArtRecipe, maxEdge:Int, cacheDirectory:URL? = nil) async throws -> Data {
        guard (1...saveEdge).contains(maxEdge) else { throw StickerArtError.invalid }
        try Task.checkCancellation()
        let job=Task.detached(priority:.userInitiated) { () throws -> Data in
            try Task.checkCancellation()
            let digest=SHA256.hash(data:data).map{String(format:"%02x",$0)}.joined()
            let key="\(version(for:recipe))|\(maxEdge)|\(recipe.cacheKey)|\(digest)" as NSString
            if let cached=cache.object(forKey:key) {
                let data=cached as Data
                if maxEdge==saveEdge,let directory=cacheDirectory {
                    await StickerArtDiskCache.shared.ensurePresent(directory:directory,key:key as String,png:data)
                }
                try Task.checkCancellation()
                return data
            }
            if maxEdge == saveEdge, let directory = cacheDirectory,
               let disk = await StickerArtDiskCache.shared.read(directory: directory, key: key as String) {
                try Task.checkCancellation()
                cache.setObject(disk as NSData,forKey:key,cost:disk.count)
                return disk
            }
            let result=try renderSync(data,recipe:recipe,maxEdge:maxEdge)
            try Task.checkCancellation()
            if maxEdge == saveEdge, let directory = cacheDirectory {
                await StickerArtDiskCache.shared.write(directory: directory, key: key as String, png: result)
            }
            try Task.checkCancellation()
            cache.setObject(result as NSData,forKey:key,cost:result.count)
            return result
        }
        let output=try await withTaskCancellationHandler(operation:{try await job.value},onCancel:{job.cancel()})
        try Task.checkCancellation()
        return output
    }
    /// Verify immutable inputs even when a durable collected variant exists.
    /// Disk reads and content hashes do not run on the main actor.
    static func renderVerifiedFile(_ url:URL,digest:String,variant:URL?,variantDigest:String?,
                                   recipe:StickerArtRecipe,maxEdge:Int,cacheDirectory:URL) async throws -> Data {
        guard (1...saveEdge).contains(maxEdge) else {throw StickerArtError.invalid}
        let worker=Task.detached(priority:.userInitiated) { () throws -> Data in
            func verified(_ url:URL,_ digest:String) throws -> Data {
                try Task.checkCancellation()
                guard let length=try url.resourceValues(forKeys:[.fileSizeKey]).fileSize,
                      (1...40_000_000).contains(length) else {throw StickerArtError.invalid}
                let data=try Data(contentsOf:url,options:.mappedIfSafe)
                guard data.count==length,PersonalStore.digest(data)==digest else {throw StickerArtError.invalid}
                return data
            }
            let input=try verified(url,digest)
            if recipe.isIdentityColor,maxEdge==saveEdge,isCompleteArtPNG(input) {return input}
            if maxEdge==saveEdge,let variant,let variantDigest,
               let result=try? verified(variant,variantDigest),isCompleteArtPNG(result) {
                try Task.checkCancellation()
                return result
            }
            try Task.checkCancellation()
            return try await render(input,recipe:recipe,maxEdge:maxEdge,cacheDirectory:cacheDirectory)
        }
        let output=try await withTaskCancellationHandler(operation:{try await worker.value},onCancel:{worker.cancel()})
        try Task.checkCancellation()
        return output
    }
    static func isCompleteArtPNG(_ data:Data)->Bool {
        guard !data.isEmpty,data.count<=40_000_000,
              let source=CGImageSourceCreateWithData(data as CFData,nil),
              CGImageSourceGetCount(source)==1,
              CGImageSourceGetStatus(source) == .statusComplete,
              let type=CGImageSourceGetType(source),(type as String) == UTType.png.identifier,
              let props=CGImageSourceCopyPropertiesAtIndex(source,0,nil) as? [CFString:Any],
              let w=(props[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue,
              let h=(props[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue else {return false}
        return (1...saveEdge).contains(w) && (1...saveEdge).contains(h)
    }
    static func renderSync(_ data:Data,recipe:StickerArtRecipe,maxEdge:Int)throws->Data {
        guard (1...saveEdge).contains(maxEdge),
              let source=CGImageSourceCreateWithData(data as CFData,nil),
              let image=CGImageSourceCreateThumbnailAtIndex(source,0,[
                kCGImageSourceCreateThumbnailFromImageAlways:true,
                kCGImageSourceCreateThumbnailWithTransform:true,
                kCGImageSourceThumbnailMaxPixelSize:maxEdge,
                kCGImageSourceShouldCacheImmediately:true
              ] as CFDictionary) else { throw StickerArtError.invalid }
        let w=image.width,h=image.height
        guard w>0,h>0 else { throw StickerArtError.invalid }
        let original=try raster(image,width:w,height:h)
        let (sw,sh)=StickerArtKernel.analysisSize(width:w,height:h)
        let small=try raster(image,width:sw,height:sh)
        let output=try StickerArtKernel.paint(original:original,small:small,recipe:recipe)
        try Task.checkCancellation()
        guard let provider=CGDataProvider(data:Data(output) as CFData),
              let result=CGImage(width:w,height:h,bitsPerComponent:8,bitsPerPixel:32,bytesPerRow:w*4,
                space:CGColorSpaceCreateDeviceRGB(),
                bitmapInfo:CGBitmapInfo(rawValue:CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue),
                provider:provider,decode:nil,shouldInterpolate:true,intent:.defaultIntent)
        else { throw StickerArtError.encoding }
        let png=NSMutableData()
        guard let dest=CGImageDestinationCreateWithData(png as CFMutableData,UTType.png.identifier as CFString,1,nil) else {throw StickerArtError.encoding}
        CGImageDestinationAddImage(dest,result,nil)
        guard CGImageDestinationFinalize(dest) else {throw StickerArtError.encoding}
        return png as Data
    }
}
