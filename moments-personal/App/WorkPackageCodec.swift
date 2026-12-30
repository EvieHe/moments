import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

/// Transfer-only records. Never encode PersonalNotebook, drafts, history or
/// collection identifiers into an exchange file. Import is a separate step.
struct WorkStickerAppearance: Codable, Equatable {
    var pattern: JournalStrokePattern = .none
    var color = JournalRGB(r:1,g:1,b:1)
    var thickness: Double = 3
    var gap: Double = 0
    var valid: Bool {
        color.valid && thickness.isFinite && (1...6).contains(thickness) &&
        gap.isFinite && (0...12).contains(gap)
    }
}

struct WorkStickerRecord: Codable, Equatable, Identifiable {
    var id = UUID()
    var asset: String
    var name: String?
    var sourcePhoto: String?
    var appearance = WorkStickerAppearance()
}

struct WorkPageRecord: Codable, Equatable, Identifiable {
    var id = UUID()
    var title: String?
    var page: PersonalPage
}

struct WorkAssetDescriptor: Codable, Equatable {
    var digest: String
    var bytes: Int
    var type: String
    var width: Int
    var height: Int
}

struct WorkPackageManifest: Codable, Equatable {
    var version = 1
    var minimumReader = 1
    var id = UUID()
    var stickers: [WorkStickerRecord] = []
    var pages: [WorkPageRecord] = []
    var assets: [WorkAssetDescriptor] = []

    var requiredAssets: Set<String> {
        var keys = Set(stickers.map(\.asset))
        keys.formUnion(stickers.compactMap(\.sourcePhoto))
        for entry in pages {
            if let background=entry.page.paperBackground {keys.insert(background.still)}
            keys.formUnion(entry.page.items.filter(\.hasMedia).map(\.sticker))
            keys.formUnion(entry.page.items.compactMap(\.sourcePhoto))
        }
        return keys
    }
}

/// A bounded streaming envelope, shared by future file and nearby transport.
/// It is deliberately NOT the full-backup format and has no store write API.
/// Reader stages in a fresh directory; no untrusted path is accepted.
enum WorkPackageCodec {
    static let magic = Data("MOMENTSWORK1\n".utf8)
    static let maxPackage = 200 * 1024 * 1024
    static let maxManifest = 2 * 1024 * 1024
    static let maxAsset = 40_000_000
    static let maxAssets = 300
    static let maxRecords = 100
    static let maxLayers = 1000
    static let maxPixels = 32_000_000
    static let maxDimension = 8192

    struct Staged {
        let manifest: WorkPackageManifest
        let directory: URL
        func discard() { try? FileManager.default.removeItem(at:directory) }
    }

    static func validDigest(_ s: String) -> Bool {
        s.utf8.count == 64 && s.utf8.allSatisfy { (48...57).contains($0) || (97...102).contains($0) }
    }

    static func validate(_ manifest: WorkPackageManifest) throws {
        let records = manifest.pages.count + manifest.stickers.count
        guard MomentsSchema.acceptsWork(manifest.version,minimumReader:manifest.minimumReader,
                  extendedPage:manifest.pages.contains{$0.page.requiresExtendedWorkReader},paperBackground:manifest.pages.contains{$0.page.paperBackground != nil},editor:manifest.pages.contains{$0.page.requiresEditorReader},elementMask:manifest.pages.contains{$0.page.requiresElementMaskReader},systemMotion:manifest.pages.contains{$0.page.requiresSystemMotionReader},coffeeMotion:manifest.pages.contains{$0.page.requiresCoffeeMotionReader}),
              (1...maxRecords).contains(records),
              manifest.assets.count <= maxAssets,
              Set(manifest.assets.map(\.digest)).count == manifest.assets.count,
              Set(manifest.stickers.map(\.id)).count == manifest.stickers.count,
              Set(manifest.pages.map(\.id)).count == manifest.pages.count,
              manifest.requiredAssets == Set(manifest.assets.map(\.digest)),
              manifest.pages.reduce(0,{ $0 + $1.page.items.count }) <= maxLayers,
              manifest.stickers.allSatisfy({ $0.appearance.valid && ($0.name?.count ?? 0) <= 100 }),
              manifest.pages.allSatisfy({ ($0.title?.count ?? 0) <= 100 })
        else { throw PersonalStorageError.invalid }
        var total = 0
        for asset in manifest.assets {
            guard validDigest(asset.digest), asset.type == UTType.png.identifier,
                  (1...maxAsset).contains(asset.bytes),
                  (1...maxDimension).contains(asset.width), (1...maxDimension).contains(asset.height),
                  asset.width * asset.height <= maxPixels,
                  total <= maxPackage - asset.bytes else { throw PersonalStorageError.invalid }
            total += asset.bytes
        }
        // Reuse existing geometry/enum/reference validation against an isolated
        // synthetic notebook. This is never persisted or restored.
        if !manifest.pages.isEmpty {
            let book = JournalBook(name:"Exchange",finish:.fine,pageOrder:manifest.pages.map(\.id),lastPage:nil)
            var scratch = PersonalNotebook()
            scratch.books = [book]
            for record in manifest.pages {
                let page = record.page
                guard page.paperBackground?.movie==nil,page.representative.map({ id in page.items.contains { $0.id == id && $0.isSticker } }) ?? true,
                      page.items.allSatisfy({ item in
                          (item.content?.utf8.count ?? 0) <= 100_000 &&
                          item.photoMovie == nil && item.dynamicSticker == nil && item.deferredMotion == nil && item.artOriginal == nil && item.artColorBase == nil && item.dailyPlacementEvent==nil && item.collectionStickerID==nil && (item.hasMedia || (item.sticker.isEmpty && item.sourcePhoto == nil)) &&
                          (item.photoAspect.map { $0 <= 100 } ?? true)
                      }) else { throw PersonalStorageError.invalid }
                scratch.pages[PageRef.notebook(bookID:book.id,pageID:record.id).key] = page
            }
            try PersonalStore.validateNotebook(scratch)
        }
    }

    /// Normalize orientation and encode only pixels into a lossless PNG.
    /// No GPS, EXIF, filenames or original metadata are copied. Very large
    /// sources are rejected rather than silently reducing quality.
    static func sanitize(_ data: Data) throws -> (Data,WorkAssetDescriptor) {
        guard data.count <= maxAsset, let source = CGImageSourceCreateWithData(data as CFData,nil),
              CGImageSourceGetCount(source) == 1,
              CGImageSourceGetStatus(source) == .statusComplete,
              let properties = CGImageSourceCopyPropertiesAtIndex(source,0,nil) as? [CFString:Any],
              let w = (properties[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue,
              let h = (properties[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue,
              (1...maxDimension).contains(w), (1...maxDimension).contains(h), w*h <= maxPixels,
              let cg = CGImageSourceCreateThumbnailAtIndex(source,0,[
                  kCGImageSourceCreateThumbnailFromImageAlways:true,
                  kCGImageSourceCreateThumbnailWithTransform:true,
                  kCGImageSourceThumbnailMaxPixelSize:max(w,h),
                  kCGImageSourceShouldCacheImmediately:true
              ] as CFDictionary) else { throw PersonalStorageError.invalid }
        guard cg.width*cg.height == w*h else { throw PersonalStorageError.invalid }
        let output = NSMutableData()
        guard let encoder = CGImageDestinationCreateWithData(output,UTType.png.identifier as CFString,1,nil)
        else { throw PersonalStorageError.invalid }
        CGImageDestinationAddImage(encoder,cg,nil)
        guard CGImageDestinationFinalize(encoder), output.length <= maxAsset else { throw PersonalStorageError.invalid }
        // ImageIO can emit ancillary encoder metadata even when passed nil
        // properties. Strip it from our freshly encoded stream before the
        // receiver's strict allowlist. Never repair untrusted incoming files.
        let bytes = try canonicalEncodedPNG(output as Data)
        return (bytes,try descriptor(bytes))
    }

    private static let pixelChunkTypes:Set<String> = [
        "IHDR","PLTE","IDAT","IEND","tRNS","iCCP","sRGB","gAMA","cHRM","pHYs","sBIT","bKGD"
    ]
    private struct PNGChunk {
        let type:String
        let range:Range<Int>
        let ancillary:Bool
    }

    /// Validate the framing of a single PNG. Keep exact chunk bytes including
    /// their CRC. No unbounded expansion or trust in an attacker-supplied length.
    private static func pngChunks(_ data:Data)throws->[PNGChunk] {
        guard (33...maxAsset).contains(data.count) else { throw PersonalStorageError.invalid }
        return try data.withUnsafeBytes { raw in
            guard Array(raw.prefix(8))==[137,80,78,71,13,10,26,10] else { throw PersonalStorageError.invalid }
            var offset=8,hasPixels=false
            var chunks:[PNGChunk]=[]
            while offset<=raw.count-12 {
                let length=Int(raw[offset..<offset+4].reduce(UInt32(0)){($0<<8)|UInt32($1)})
                guard length<=raw.count-offset-12,chunks.count<4096 else { throw PersonalStorageError.invalid }
                let name=raw[offset+4..<offset+8]
                guard name.allSatisfy({ (65...90).contains($0) || (97...122).contains($0) }),
                      let type=String(bytes:name,encoding:.ascii),
                      chunks.isEmpty ? (type=="IHDR" && length==13) : type != "IHDR"
                else { throw PersonalStorageError.invalid }
                let end=offset+12+length
                chunks.append(PNGChunk(type:type,range:offset..<end,ancillary:(raw[offset+4]&0x20) != 0))
                if type=="IDAT" { hasPixels=true }
                offset=end
                if type=="IEND" {
                    guard length==0,hasPixels,offset==raw.count else { throw PersonalStorageError.invalid }
                    return chunks
                }
            }
            throw PersonalStorageError.invalid
        }
    }

    /// Only called with fresh ImageIO encoder output, never received bytes.
    /// Drop ancillary chunks not essential to the pixel/color representation,
    /// e.g. encoder-specific offsets or generated textual/EXIF metadata.
    static func canonicalEncodedPNG(_ encoded:Data)throws->Data {
        let chunks=try pngChunks(encoded)
        var clean=Data(encoded.prefix(8))
        for chunk in chunks {
            if pixelChunkTypes.contains(chunk.type) {
                // Copy complete chunks, with unchanged length/data/CRC.
                clean.append(encoded[chunk.range])
            } else if !chunk.ancillary {
                throw PersonalStorageError.invalid
            }
        }
        return clean
    }

    /// Received bytes must already be canonical; never silently strip metadata
    /// on import, which would invalidate the manifest's digest/byte count.
    static func pixelOnlyPNG(_ data:Data)->Bool {
        guard let chunks=try? pngChunks(data) else { return false }
        return chunks.allSatisfy{pixelChunkTypes.contains($0.type)}
    }

    static func previewPNG(at url:URL,maximumPixelSize:Int=160)throws->Data {
        let attrs=try url.resourceValues(forKeys:[.fileSizeKey,.isRegularFileKey,.isSymbolicLinkKey])
        guard attrs.isRegularFile==true,attrs.isSymbolicLink != true,
              let size=attrs.fileSize,(1...maxAsset).contains(size),
              (32...512).contains(maximumPixelSize) else {throw PersonalStorageError.invalid}
        let data=try Data(contentsOf:url,options:.mappedIfSafe)
        guard let source=CGImageSourceCreateWithData(data as CFData,nil),
              CGImageSourceGetCount(source) == 1,CGImageSourceGetStatus(source) == .statusComplete,
              let properties=CGImageSourceCopyPropertiesAtIndex(source,0,nil) as? [CFString:Any],
              let width=(properties[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue,
              let height=(properties[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue,
              (1...maxDimension).contains(width),(1...maxDimension).contains(height),width*height<=maxPixels,
              let image=CGImageSourceCreateThumbnailAtIndex(source,0,[
                kCGImageSourceCreateThumbnailFromImageAlways:true,
                kCGImageSourceCreateThumbnailWithTransform:true,
                kCGImageSourceThumbnailMaxPixelSize:maximumPixelSize,
                kCGImageSourceShouldCacheImmediately:true
              ] as CFDictionary) else {throw PersonalStorageError.invalid}
        let output=NSMutableData()
        guard let encoder=CGImageDestinationCreateWithData(output,UTType.png.identifier as CFString,1,nil) else {
            throw PersonalStorageError.invalid
        }
        CGImageDestinationAddImage(encoder,image,nil)
        guard CGImageDestinationFinalize(encoder) else {throw PersonalStorageError.invalid}
        return output as Data
    }

    /// Validate staged and pre-existing destination bytes away from the UI actor.
    /// The commit phase can then hard-link already verified assets instead of
    /// decoding and copying up to the full 200 MB package on the main thread.
    static func validateStagedAssets(_ assets:[WorkAssetDescriptor],stagingDirectory:URL,mediaDirectory:URL)throws {
        for asset in assets {
            try Task.checkCancellation()
            let source=stagingDirectory.appendingPathComponent(asset.digest)
            let attrs=try source.resourceValues(forKeys:[.fileSizeKey,.isRegularFileKey,.isSymbolicLinkKey])
            guard attrs.fileSize==asset.bytes,attrs.isRegularFile==true,attrs.isSymbolicLink != true else {
                throw PersonalStorageError.invalid
            }
            let data=try Data(contentsOf:source,options:.mappedIfSafe)
            guard try descriptor(data)==asset else {throw PersonalStorageError.invalid}
            let target=mediaDirectory.appendingPathComponent(asset.digest)
            if FileManager.default.fileExists(atPath:target.path) {
                let existingAttributes=try target.resourceValues(forKeys:[.fileSizeKey,.isRegularFileKey,.isSymbolicLinkKey])
                guard existingAttributes.fileSize==asset.bytes,existingAttributes.isRegularFile==true,
                      existingAttributes.isSymbolicLink != true else {throw PersonalStorageError.invalid}
                let existing=try Data(contentsOf:target,options:.mappedIfSafe)
                guard PersonalStore.digest(existing)==asset.digest else {throw PersonalStorageError.invalid}
            }
        }
    }

    static func descriptor(_ data: Data) throws -> WorkAssetDescriptor {
        guard (1...maxAsset).contains(data.count),pixelOnlyPNG(data),
              let source = CGImageSourceCreateWithData(data as CFData,nil),
              CGImageSourceGetCount(source) == 1,
              CGImageSourceGetStatus(source) == .statusComplete,
              CGImageSourceGetType(source) as String? == UTType.png.identifier,
              let properties = CGImageSourceCopyPropertiesAtIndex(source,0,nil) as? [CFString:Any],
              let w = (properties[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue,
              let h = (properties[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue,
              (1...maxDimension).contains(w), (1...maxDimension).contains(h), w*h <= maxPixels,
              ((properties[kCGImagePropertyOrientation] as? NSNumber)?.intValue ?? 1) == 1,
              CGImageSourceCreateThumbnailAtIndex(source,0,[
                kCGImageSourceCreateThumbnailFromImageAlways:true,
                kCGImageSourceThumbnailMaxPixelSize:32
              ] as CFDictionary) != nil else { throw PersonalStorageError.invalid }
        return WorkAssetDescriptor(digest:PersonalStore.digest(data),bytes:data.count,
                                   type:UTType.png.identifier,width:w,height:h)
    }

    private static func number(_ value: Int) -> Data {
        var v = UInt64(value).bigEndian
        return withUnsafeBytes(of:&v) { Data($0) }
    }

    private static func exact(_ file: FileHandle, _ count: Int) throws -> Data {
        guard count >= 0 else { throw PersonalStorageError.invalid }
        var data = Data(); data.reserveCapacity(count)
        while data.count < count {
            try Task.checkCancellation()
            guard let part = try file.read(upToCount:min(1_048_576,count-data.count)), !part.isEmpty
            else { throw PersonalStorageError.invalid }
            data.append(part)
        }
        return data
    }

    private static func readNumber(_ file: FileHandle, maximum: Int) throws -> Int {
        let n = try exact(file,8).reduce(UInt64(0)) { ($0 << 8) | UInt64($1) }
        guard n <= UInt64(maximum) else { throw PersonalStorageError.invalid }
        return Int(n)
    }

    static func write(_ manifest: WorkPackageManifest, mediaDirectory: URL, to url: URL) throws {
        try validate(manifest)
        let header = try JSONEncoder().encode(manifest)
        guard header.count <= maxManifest,
              magic.count+8+header.count+8+manifest.assets.reduce(0,{$0+72+$1.bytes}) <= maxPackage,
              !FileManager.default.fileExists(atPath:url.path) else { throw PersonalStorageError.invalid }
        let temp = url.deletingLastPathComponent().appendingPathComponent(UUID().uuidString+".partial")
        guard FileManager.default.createFile(atPath:temp.path,contents:nil) else { throw PersonalStorageError.unavailable }
        defer { try? FileManager.default.removeItem(at:temp) }
        let file = try FileHandle(forWritingTo:temp)
        defer { try? file.close() }
        try file.write(contentsOf:magic)
        try file.write(contentsOf:number(header.count))
        try file.write(contentsOf:header)
        try file.write(contentsOf:number(manifest.assets.count))
        for asset in manifest.assets {
            try Task.checkCancellation()
            try autoreleasepool {
                let source = mediaDirectory.appendingPathComponent(asset.digest)
                let attrs = try source.resourceValues(forKeys:[.fileSizeKey,.isRegularFileKey,.isSymbolicLinkKey])
                guard attrs.isRegularFile == true, attrs.isSymbolicLink != true, attrs.fileSize == asset.bytes
                else { throw PersonalStorageError.invalid }
                let bytes = try Data(contentsOf:source,options:.mappedIfSafe)
                guard try descriptor(bytes) == asset else { throw PersonalStorageError.invalid }
                try file.write(contentsOf:Data(asset.digest.utf8))
                try file.write(contentsOf:number(bytes.count))
                try file.write(contentsOf:bytes)
            }
        }
        try file.synchronize()
        try file.close()
        try FileManager.default.moveItem(at:temp,to:url)
    }

    static func read(_ url: URL, stagingRoot: URL) throws -> Staged {
        let attrs = try url.resourceValues(forKeys:[.fileSizeKey,.isRegularFileKey,.isSymbolicLinkKey])
        guard attrs.isRegularFile == true, attrs.isSymbolicLink != true,
              let size = attrs.fileSize, size > magic.count, size <= maxPackage
        else { throw PersonalStorageError.invalid }
        let file = try FileHandle(forReadingFrom:url)
        defer { try? file.close() }
        guard try exact(file,magic.count) == magic else { throw PersonalStorageError.invalid }
        let length = try readNumber(file,maximum:maxManifest)
        let manifest = try JSONDecoder().decode(WorkPackageManifest.self,from:exact(file,length))
        try validate(manifest)
        let count = try readNumber(file,maximum:maxAssets)
        guard count == manifest.assets.count,
              size == magic.count+8+length+8+manifest.assets.reduce(0,{$0+72+$1.bytes})
        else { throw PersonalStorageError.invalid }
        let expected = Dictionary(uniqueKeysWithValues:manifest.assets.map { ($0.digest,$0) })
        let requiredBytes=manifest.assets.reduce(Int64(0)){$0+Int64($1.bytes)}
        if let available=try? stagingRoot.resourceValues(forKeys:[.volumeAvailableCapacityForImportantUsageKey]).volumeAvailableCapacityForImportantUsage,
           available < requiredBytes+16*1024*1024 { throw PersonalStorageError.unavailable }
        let directory = stagingRoot.appendingPathComponent("MomentsWork-"+UUID().uuidString,isDirectory:true)
        try FileManager.default.createDirectory(at:directory,withIntermediateDirectories:false)
        var accepted = false
        defer { if !accepted { try? FileManager.default.removeItem(at:directory) } }
        var seen = Set<String>()
        for _ in 0..<count {
            try Task.checkCancellation()
            try autoreleasepool {
                guard let key = String(data:try exact(file,64),encoding:.ascii),
                      let asset = expected[key], seen.insert(key).inserted,
                      try readNumber(file,maximum:maxAsset) == asset.bytes else { throw PersonalStorageError.invalid }
                let bytes = try exact(file,asset.bytes)
                guard try descriptor(bytes) == asset else { throw PersonalStorageError.invalid }
                try bytes.write(to:directory.appendingPathComponent(key),options:.atomic)
            }
        }
        guard seen == manifest.requiredAssets, (try file.read(upToCount:1) ?? Data()).isEmpty
        else { throw PersonalStorageError.invalid }
        accepted = true
        return Staged(manifest:manifest,directory:directory)
    }
}
