import Foundation

/// Uses only the shipped original vector source catalog and JSON resources.
enum VectorKitBundle {
    static let bundledCatalog = try? catalog()
    // The original 187-item contract stays frozen. Supplemental first-party
    // artwork uses a separate namespace and the same production renderer.
    static let originalHeadphones = VectorKitCatalog.Asset(
        id:"moments-headphones-01",name:"Headphones",category:"shared",kind:"vector",
        svg:"vectors/moments-headphones-01.svg",xcodeAssetName:"moments-decoration-moments-headphones-01",
        colorMode:"original",aspectRatio:1,viewBox:[0,0,100,100],layout:nil,editableFields:[],transparent:true)
    // Supplemental PNGs share the existing kit artwork renderer and persistence.
    // No image decoding or new storage migration occurs on app launch.
    struct SupplementalEntry: Decodable {
        let id, name, category: String
        let width, height: Int
        let sha256, source: String
    }
    struct SupplementalManifest: Decodable {
        let schemaVersion: Int
        let assets: [SupplementalEntry]
    }
    static func supplementalCatalog(_ data:Data) throws -> [VectorKitCatalog.Asset] {
        let manifest=try JSONDecoder().decode(SupplementalManifest.self,from:data)
        let allowed=Set(["ins","jelly","ink","paper","tape","watercolor","lettering","color-doodle"])
        guard manifest.schemaVersion==1,manifest.assets.count<=300,
              Set(manifest.assets.map(\.id)).count==manifest.assets.count,
              manifest.assets.allSatisfy({ row in
                  JournalDecoration.isSupplementalArtworkID(row.id) && row.id.hasPrefix("ds2-"+row.category+"-") &&
                  allowed.contains(row.category) && !row.name.isEmpty && row.name.count<=100 &&
                  (12...2048).contains(row.width) && (12...2048).contains(row.height) &&
                  row.sha256.range(of:"^[0-9a-f]{64}$",options:.regularExpression) != nil
              }) else { throw VectorKitError.invalidCatalog }
        return manifest.assets.map { row in
            VectorKitCatalog.Asset(id:row.id,name:row.name,category:row.category,kind:"bitmap",
                svg:"",xcodeAssetName:"moments-decoration-"+row.id,colorMode:"original",
                aspectRatio:Double(row.width)/Double(row.height),viewBox:nil,layout:nil,
                editableFields:[],transparent:true)
        }
    }
    static let supplementalAssets:[VectorKitCatalog.Asset] = {
        guard let url=Bundle.main.url(forResource:"decoration-supplement",withExtension:"json"),
              let data=try? Data(contentsOf:url) else {return []}
        return (try? supplementalCatalog(data)) ?? []
    }()
    static let editorAssets:[VectorKitCatalog.Asset] = (bundledCatalog?.assets ?? [])+[originalHeadphones]+supplementalAssets
    // The old catalog stays resolvable for saved pages, templates and backups.
    // Curated visual artwork only; retain editable native widgets as tools,
    // not as legacy decoration recommendations.
    static let availableAssets = supplementalAssets.filter(isSupported) + (bundledCatalog?.assets.filter(isNativeComponent) ?? [])
    private static let assetIndex = Dictionary(editorAssets.map{($0.id,$0)},uniquingKeysWith:{ first,_ in first })
    static func asset(_ id: String) -> VectorKitCatalog.Asset? {
        assetIndex[id]
    }
    static func isVectorArtwork(_ asset: VectorKitCatalog.Asset) -> Bool {
        asset.kind == "vector" || asset.kind == "text-style" || asset.kind == "bitmap"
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
            if spec.multiFields != nil { value.kitData=defaultData(id:asset.id,spec:spec,day:day) }
            else if spec.family == .palette { value.kitColors=JournalDecoration.originalKitColors }
            else if spec.textKind == "number" { value.kitText="01" }
            else if spec.textKind == "date" { value.kitText=day.flatMap { KitComponentSpec.validDate($0) ? $0 : nil } ?? PersonalDay.today }
            else { value.kitText=defaultComponentText(asset) }
        }
        return value
    }

    static func defaultComponentText(_ asset:VectorKitCatalog.Asset)->String {
        if ["a-10","b-24","b-25","b-26","e-22"].contains(asset.id) { return "" }
        if asset.id=="a-08" { return "notes" }
        if asset.id=="a-33" { return "VIBE" }
        if asset.id=="a-34" { return "FOCUS" }
        return asset.name
    }

    private static func defaultData(id:String,spec:KitComponentSpec,day:String?) -> KitComponentData {
        let key=day.flatMap { KitComponentSpec.validDate($0) ? $0 : nil } ?? PersonalDay.today
        switch spec.family {
        case .progress: return KitComponentData(scalar:7.0/12.0)
        case .weekRange:
            let start=PersonalDay.date(key) ?? .now
            let end=PersonalDay.calendar.date(byAdding:.day,value:6,to:start) ?? start
            return KitComponentData(strings:["startDate":key,"endDate":PersonalDay.key(end)])
        case .tracker: return KitComponentData(flags:Array(repeating:false,count:7))
        case .checklist: return KitComponentData(items:["Read","Move","Write"].map { KitChecklistItem(text:$0) })
        case .count: return KitComponentData(strings:["unit":id=="b-12" ? "h" : id=="b-11" ? "次" : "餐"],scalar:0)
        case .music: return KitComponentData(strings:["title":"NOW PLAYING","subtitle":""],scalar:0)
        case .dictionary: return KitComponentData(strings:["title":"Quiet","definition":"(adj.) a little space for myself."])
        case .renamePanel: return KitComponentData(strings:["title":"Rename Album","value":"My little moments"])
        case .retryPanel: return KitComponentData(strings:["title":"Something went wrong","message":"My little moments"])
        default: return KitComponentData()
        }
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
