import Foundation

struct WorkSelection {
    let manifest: WorkPackageManifest
    let mediaDirectory: URL
}

struct WorkDestination {
    var collectionID: UUID?
    var bookID: UUID?
    var newBookName = "Received moments"
}

struct WorkReceipt: Equatable {
    var stickers = 0
    var skippedStickers = 0
    var pages = 0
    var alreadyReceived = false
}

extension WorkStickerAppearance {
    func apply(to layer: inout PersonalLayer) {
        layer.outlinePattern=pattern
        layer.edge = pattern == .none ? .original : .white
        layer.whiteEdge = pattern != .none
        layer.customEdge=color
        layer.edgeWidth=thickness
        layer.outlineGap=gap
    }
}

enum WorkPackageBuilder {
    /// A disposable output directory owns the package; the system share sheet
    /// cleans it. Source media is read-only; remapping removes sender-only keys.
    static func build(_ selection: WorkSelection, in root: URL) throws -> URL {
        let directory=root.appendingPathComponent("MomentsExport-"+UUID().uuidString,isDirectory:true)
        try FileManager.default.createDirectory(at:directory,withIntermediateDirectories:false)
        var complete=false
        defer { if !complete { try? FileManager.default.removeItem(at:directory) } }
        let assets=directory.appendingPathComponent("Assets",isDirectory:true)
        try FileManager.default.createDirectory(at:assets,withIntermediateDirectories:false)
        var manifest=selection.manifest
        var mapping:[String:String]=[:], descriptors:[String:WorkAssetDescriptor]=[:]
        var total=0
        guard manifest.requiredAssets.count <= WorkPackageCodec.maxAssets else { throw PersonalStorageError.invalid }
        for key in manifest.requiredAssets.sorted() {
            try Task.checkCancellation()
            try autoreleasepool {
                guard WorkPackageCodec.validDigest(key) else { throw PersonalStorageError.invalid }
                let path=selection.mediaDirectory.appendingPathComponent(key)
                let attrs=try path.resourceValues(forKeys:[.fileSizeKey,.isRegularFileKey,.isSymbolicLinkKey])
                guard let size=attrs.fileSize,(1...WorkPackageCodec.maxAsset).contains(size),
                      attrs.isRegularFile==true,attrs.isSymbolicLink != true else { throw PersonalStorageError.invalid }
                let source=try Data(contentsOf:path,options:.mappedIfSafe)
                guard PersonalStore.digest(source)==key else { throw PersonalStorageError.invalid }
                let (data,descriptor)=try WorkPackageCodec.sanitize(source)
                mapping[key]=descriptor.digest
                if descriptors[descriptor.digest]==nil {
                    guard total <= WorkPackageCodec.maxPackage-data.count else { throw PersonalStorageError.invalid }
                    total += data.count
                    try data.write(to:assets.appendingPathComponent(descriptor.digest),options:.atomic)
                    descriptors[descriptor.digest]=descriptor
                }
            }
        }
        func mapped(_ key:String) throws -> String {
            guard let value=mapping[key] else { throw PersonalStorageError.invalid }
            return value
        }
        for i in manifest.stickers.indices {
            manifest.stickers[i].asset=try mapped(manifest.stickers[i].asset)
            manifest.stickers[i].sourcePhoto=try manifest.stickers[i].sourcePhoto.map(mapped)
        }
        for i in manifest.pages.indices {
            if let background=manifest.pages[i].page.paperBackground {
                guard background.movie==nil else {throw PersonalStorageError.invalid}
                manifest.pages[i].page.paperBackground=PaperBackgroundAsset(still:try mapped(background.still),movie:nil)
            }
            for j in manifest.pages[i].page.items.indices {
                var item=manifest.pages[i].page.items[j]
                if item.hasMedia { item.sticker=try mapped(item.sticker) }
                item.sourcePhoto=try item.sourcePhoto.map(mapped)
                manifest.pages[i].page.items[j]=item
            }
        }
        manifest.assets=descriptors.values.sorted { $0.digest < $1.digest }
        let file=directory.appendingPathComponent(manifest.pages.isEmpty ? "Stickers.momentsstickers" : "Journal.momentspage")
        try WorkPackageCodec.write(manifest,mediaDirectory:assets,to:file)
        try FileManager.default.removeItem(at:assets)
        complete=true
        return file
    }
}
