import SwiftUI

struct BatchStickerOutlineRequest: Identifiable {
    let id=UUID()
    let assets:Set<String>
    var dailyIDs:Set<UUID>?=nil
}

struct StickerOutlinePatch {
    var pattern:JournalStrokePattern?
    var color:JournalRGB?
    var thickness:Double?
    var gap:Double?
    var reset=false
    var empty:Bool { !reset && pattern==nil && color==nil && thickness==nil && gap==nil }
    func apply(to prior:WorkStickerAppearance?,defaultWidth:Double)->WorkStickerAppearance? {
        if reset {return nil}
        var value=prior ?? WorkStickerAppearance(pattern:.solid,thickness:min(6,max(1,defaultWidth)))
        if let pattern {value.pattern=pattern}
        if let color {value.color=color}
        if let thickness {value.thickness=thickness}
        if let gap {value.gap=gap}
        return value
    }
}

@MainActor
struct BatchStickerOutlineSheet:View {
    @ObservedObject var store:PersonalStore
    let request:BatchStickerOutlineRequest
    @Environment(\.dismiss) private var dismiss
    @AppStorage("moments.sticker.list.edge") private var defaultWidth=2.2
    @State private var patch=StickerOutlinePatch()
    @State private var failure:String?
    private var values:[WorkStickerAppearance] {
        request.assets.sorted().compactMap {key in
            guard let sticker=store.dailySticker(key) else {return nil}
            return patch.apply(to:sticker.receivedAppearance,defaultWidth:defaultWidth)
                ?? WorkStickerAppearance(pattern:.solid,thickness:min(6,max(1,defaultWidth)))
        }
    }
    private func common<T:Equatable>(_ key:KeyPath<WorkStickerAppearance,T>)->T? {
        guard let first=values.first?[keyPath:key],values.allSatisfy({$0[keyPath:key]==first}) else {return nil}
        return first
    }
    private func numeric(_ key:WritableKeyPath<StickerOutlinePatch,Double?>,source:KeyPath<WorkStickerAppearance,Double>,fallback:Double)->Binding<Double> {
        Binding(get:{patch[keyPath:key] ?? common(source) ?? fallback},set:{value in patch.reset=false;patch[keyPath:key]=value})
    }
    var body:some View {
        NavigationStack {
            Form {
                Section {
                    Text("\(request.assets.count) stickers").font(.caption).foregroundStyle(.secondary)
                    HStack(spacing:12) {
                        ForEach(Array(request.assets.sorted().prefix(4)),id:\.self) {key in
                            JournalThumbnail(store:store,key:store.dailySticker(key)?.displayAsset ?? key,tier:.small,showProgress:false) { image in
                                let value=patch.apply(to:store.dailySticker(key)?.receivedAppearance,defaultWidth:defaultWidth)
                                PersonalCutout(image:image,edge:value==nil ? .white:.original,width:value?.thickness ?? defaultWidth,hasShadow:true,
                                    customTint:value?.color.color,outlinePattern:value?.pattern,outlineGap:value?.gap ?? 0,outlineUnit:0.35)
                            }.frame(height:64).frame(maxWidth:.infinity)
                        }
                    }
                    if let pattern=common(\.pattern) {Text(MomentL10n.text(pattern.rawValue)).font(.caption)}
                    else {Text("Mixed outlines").font(.caption).foregroundStyle(.secondary)}
                }
                Section("Outline") {
                    HStack(spacing:4) {
                        ForEach(JournalStrokePattern.allCases,id:\.self) { pattern in
                            Button {
                                patch.reset=false;patch.pattern=pattern
                            } label:{
                                Text(MomentL10n.text(pattern.rawValue)).font(.caption)
                                    .frame(maxWidth:.infinity,minHeight:38)
                                    .background(common(\.pattern)==pattern ? Color.primary.opacity(0.12):Color.clear,in:Capsule())
                            }.buttonStyle(.plain).accessibilityIdentifier("batch-outline-"+pattern.rawValue)
                        }
                    }
                    ColorPicker(common(\.color)==nil ? "Edge color · Mixed":"Edge color",selection:Binding(
                        get:{common(\.color)?.color ?? .white},
                        set:{value in if let rgb=JournalRGB(color:value){patch.reset=false;patch.color=rgb}}),supportsOpacity:false)
                    VStack(alignment:.leading) {
                        Text(common(\.thickness).map{String(format:"Width · %.2f",$0)} ?? "Width · Mixed").font(.caption)
                        Slider(value:numeric(\.thickness,source:\.thickness,fallback:defaultWidth),in:1...6,step:0.25)
                            .accessibilityIdentifier("batch-outline-width")
                    }
                    VStack(alignment:.leading) {
                        Text(common(\.gap).map{String(format:"Gap · %.1f",$0)} ?? "Gap · Mixed").font(.caption)
                        Slider(value:numeric(\.gap,source:\.gap,fallback:0),in:0...6,step:0.5)
                            .accessibilityIdentifier("batch-outline-gap")
                    }
                    Button("Reset outline") {patch=StickerOutlinePatch(reset:true)}
                    Text("Only changed outline fields are applied. Existing journal placements are unchanged.").font(.caption).foregroundStyle(.secondary)
                }
                if let failure {Text(failure).font(.caption).foregroundStyle(.red)}
            }.navigationTitle("Outline").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement:.cancellationAction) {Button("Cancel"){dismiss()}}
                    ToolbarItem(placement:.confirmationAction) {
                        Button("Apply") {
                            do {try store.applyBatchOutline(request,patch:patch,defaultWidth:defaultWidth);dismiss()}
                            catch {failure=error.localizedDescription}
                        }.disabled(patch.empty || request.assets.isEmpty).accessibilityIdentifier("batch-outline-apply")
                    }
                }
        }
    }
}
