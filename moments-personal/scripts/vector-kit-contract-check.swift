import Foundation
let root=URL(fileURLWithPath:CommandLine.arguments[1])
let catalog=try VectorKitCatalog.decode(Data(contentsOf:root.appendingPathComponent("asset-manifest.json")))
let components=catalog.assets.filter { $0.kind=="component" }
precondition(components.count==69)
precondition(Set(components.map(\.id))==Set(KitComponentSpec.specs.keys))
var assertions=0
func check(_ condition:Bool,_ message:String) { precondition(condition,message);assertions+=1 }
for asset in components {
    let spec=KitComponentSpec.specs[asset.id]!
    check(spec.fields==asset.editableFields,asset.id+" exact fields")
    check(asset.viewBox?.count==4,asset.id+" original geometry")
    var value=JournalDecoration(kind:.kitComponent,width:100,height:100)
    value.kitAssetID=asset.id;value.color=spec.foreground
    if spec.colorEditable { value.kitBackground=spec.background }
    switch spec.family {
    case .palette: value.kitColors=JournalDecoration.originalKitColors
    case .progress: value.kitData=KitComponentData(scalar:0.7)
    case .weekRange: value.kitData=KitComponentData(strings:["startDate":"2024-02-29","endDate":"2024-03-06"])
    case .tracker: value.kitData=KitComponentData(flags:[true,false,true,false,true,false,true])
    case .checklist: value.kitData=KitComponentData(items:[KitChecklistItem(text:"Read",checked:true),KitChecklistItem(text:"Move"),KitChecklistItem(text:"Write")])
    case .count: value.kitData=KitComponentData(strings:["unit":"h"],scalar:7.5)
    case .music: value.kitData=KitComponentData(strings:["title":"Song","subtitle":"Artist"],scalar:0.5)
    case .dictionary: value.kitData=KitComponentData(strings:["title":"Moment","definition":"A little memory"])
    case .renamePanel: value.kitData=KitComponentData(strings:["title":"Album","value":"My archive"])
    case .retryPanel: value.kitData=KitComponentData(strings:["title":"Note","message":"Try again"])
    default: value.kitText=spec.textKind=="number" ? "01" : spec.textKind=="date" ? "2024-02-29" : "今天的 Moments"
    }
    check(value.valid,asset.id+" valid native payload")
    let restored=try JSONDecoder().decode(JournalDecoration.self,from:JSONEncoder().encode(value))
    check(restored==value,asset.id+" exact payload roundtrip")
    var invalid=value
    if var data=invalid.kitData { data.strings["unexpected"]="reject";invalid.kitData=data }
    else if spec.family == .palette { invalid.kitColors=[] }
    else if spec.textKind=="date" { invalid.kitText="2026-02-29" }
    else if spec.textKind=="number" { invalid.kitText="12345" }
    else { invalid.kitText=String(repeating:"a",count:61) }
    check(!invalid.valid,asset.id+" reject malformed payload")
    var unrelated=value;unrelated.kitStretchRule=true
    check(!unrelated.valid,asset.id+" reject unrelated state")
}
check(!KitComponentSpec.validDate("2026-02-29"),"invalid leap day")
check(KitComponentSpec.validDate("2024-02-29"),"valid leap day")
var alpha=[UInt8](repeating:0,count:200*160)
for y in 40..<70 { for x in 20..<80 { alpha[y*200+x]=255 } }
alpha[69*200+80]=1
let scanned=try alpha.withUnsafeBufferPointer { try KitAlphaBounds.analyze($0,width:200,height:160) }
check(abs(scanned.aspect-61.0/30)<1e-8,"nonzero alpha aspect")
check(scanned.trim?.pixelRect(width:200,height:160)==CGRect(x:20,y:40,width:61,height:30),"asymmetric exact crop")
check(scanned.coverage>0.98 && scanned.coverage<1,"coverage")
let blank=[UInt8](repeating:0,count:12)
do { _=try blank.withUnsafeBufferPointer { try KitAlphaBounds.analyze($0,width:4,height:3) };preconditionFailure("reject blank") }
catch VectorKitError.invalidSticker { assertions+=1 }
let full=[UInt8](repeating:255,count:12)
let complete=try full.withUnsafeBufferPointer { try KitAlphaBounds.analyze($0,width:4,height:3) }
check(complete.trim==nil && complete.coverage==1,"full sticker unchanged")
let photos=catalog.assets.filter { $0.kind=="layout" }
check(photos.count==10,"all optional photo layouts")
for asset in photos {
    let layout=asset.layout!
    check(layout.valid && !layout.defaultInCutoutTemplates,"photo-only contract")
    let frames=layout.frames(width:280)
    check(frames.count==layout.slots.count,"slot count")
    for frame in frames {
        check(CGRect(x:0,y:0,width:280,height:280/layout.aspectRatio).insetBy(dx:-1e-5,dy:-1e-5).contains(frame),"photo layout containment")
    }
}
let ids=Set(catalog.assets.map(\.id))
var combinations=0,placements=0
let ratios:[Double]=[0.05,0.25,0.5,1,2,4,20]
for id in ["compression","objects","food-notes"] {
    let t=try VectorKitTemplate.decode(Data(contentsOf:root.appendingPathComponent(id+".json")),assetIDs:ids)
    for count in Set(Array(1...t.maxStickersPerPage)+[15,30]).sorted() {
        for a in ratios { for b in ratios {
            let input=(0..<count).map { i in VectorKitPlanner.Sticker(mediaID:"asset-\(i)",visibleSize:CGSize(width:i%2==0 ? a:b,height:1)) }
            let pages=try VectorKitPlanner.plan(input,template:t)
            check(pages.flatMap(\.stickers).map(\.mediaID)==input.map(\.mediaID),"stable order")
            for page in pages {
                for (i,p) in page.stickers.enumerated() {
                    let sizing=try p.editorSizing()
                    check(abs((sizing.baseEdge ?? 108.8)*sizing.scale-max(p.size.width,p.size.height))<1e-5,"exact size")
                    check((0.25...2.5).contains(sizing.scale),"existing scale bound")
                    check(CGRect(origin:.zero,size:page.canvasSize).insetBy(dx:-1e-5,dy:-1e-5).contains(p.collisionFrame),"page containment")
                    check(abs(p.size.width/p.size.height-input[p.selectionIndex].visibleSize.width)<1e-5,"aspect")
                    for previous in page.stickers.prefix(i) {
                        let hit=previous.collisionFrame.intersection(p.collisionFrame)
                        check(hit.isNull || hit.width<=0.01 || hit.height<=0.01,"no sticker overlap")
                    }
                    placements+=1
                }
            }
            combinations+=1
        } }
    }
}
print("Vector kit portable contract: \(components.count) component IDs, \(combinations) layouts, \(placements) placements, \(assertions) assertions. Native rendering not covered.")
