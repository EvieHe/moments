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
        asset.kind == "component" && KitComponentSpec.specs[asset.id]?.fields == asset.editableFields
    }
    static func isSupported(_ asset: VectorKitCatalog.Asset) -> Bool { isVectorArtwork(asset) || isNativeComponent(asset) }
    static func valid(_ value: JournalDecoration) -> Bool {
        guard value.valid else { return false }
        guard value.isKitArtwork else { return true }
        guard let id = value.kitAssetID, let asset = asset(id) else { return false }
        return value.isKitVector ? isVectorArtwork(asset) : isNativeComponent(asset)
    }
    static func decoration(_ asset: VectorKitCatalog.Asset, day: String? = nil) -> JournalDecoration {
        let ratio = asset.aspectRatio
        let w = max(12,min(148,148*ratio))
        let h = max(12,min(148,148/ratio))
        var value = JournalDecoration(kind:isNativeComponent(asset) ? .kitComponent : .kitVector,width:w,height:h)
        value.kitAssetID = asset.id
        if let spec=value.kitComponentSpec {
            value.color=spec.foreground
            if spec.colorEditable { value.kitBackground=spec.background }
            if spec.family == .palette { value.kitColors=JournalDecoration.originalKitColors }
            else if spec.textKind == "number" { value.kitText="01" }
            else if spec.textKind == "date" { value.kitText=day.flatMap { KitComponentSpec.validDate($0) ? $0 : nil } ?? PersonalDay.today }
            else if ["a-10","b-24","b-25","b-26","e-22"].contains(asset.id) { value.kitText="" }
            else if asset.id == "a-08" { value.kitText="notes" }
            else if asset.id == "a-34" { value.kitText="FOCUS" }
            else { value.kitText=asset.name }
        }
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
