import Foundation

/// Uses only the shipped original vector source catalog and JSON resources.
enum VectorKitBundle {
    static let bundledCatalog = try? catalog()
    static func asset(_ id: String) -> VectorKitCatalog.Asset? {
        bundledCatalog?.assets.first { $0.id == id }
    }
    static func isVectorArtwork(_ asset: VectorKitCatalog.Asset) -> Bool {
        asset.kind == "vector" || asset.kind == "text-style"
    }
    static func isNativeComponent(_ asset: VectorKitCatalog.Asset) -> Bool {
        asset.kind == "component" && ["e-06","e-09"].contains(asset.id)
    }
    static func isSupported(_ asset: VectorKitCatalog.Asset) -> Bool { isVectorArtwork(asset) || isNativeComponent(asset) }
    static func valid(_ value: JournalDecoration) -> Bool {
        guard value.valid else { return false }
        guard value.isKitArtwork else { return true }
        guard let id = value.kitAssetID, let asset = asset(id) else { return false }
        return value.isKitVector ? isVectorArtwork(asset) : isNativeComponent(asset)
    }
    static func decoration(_ asset: VectorKitCatalog.Asset) -> JournalDecoration {
        let ratio = asset.aspectRatio
        let w = max(12,min(148,148*ratio))
        let h = max(12,min(148,148/ratio))
        var value = JournalDecoration(kind:isNativeComponent(asset) ? .kitComponent : .kitVector,width:w,height:h)
        value.kitAssetID = asset.id
        if asset.id == "e-09" { value.kitColors=JournalDecoration.originalKitColors }
        if asset.id == "e-06" { value.kitText="My Daily"; value.color=JournalRGB(r:25.0/255,g:25.0/255,b:25.0/255) }
        return value
    }

    static func catalog(in bundle: Bundle = .main) throws -> VectorKitCatalog {
        guard let url = bundle.url(forResource: "asset-manifest", withExtension: "json") else {
            throw VectorKitError.invalidCatalog
        }
        return try VectorKitCatalog.decode(Data(contentsOf: url))
    }

    static func template(_ id: String, in bundle: Bundle = .main) throws -> VectorKitTemplate {
        guard ["compression", "objects", "food-notes"].contains(id),
              let url = bundle.url(forResource: id, withExtension: "json") else {
            throw VectorKitError.invalidTemplate
        }
        let assets = try catalog(in: bundle).assets
        return try VectorKitTemplate.decode(Data(contentsOf: url), assetIDs: Set(assets.map(\.id)))
    }
}
