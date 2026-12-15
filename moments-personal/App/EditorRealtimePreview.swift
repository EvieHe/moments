import SwiftUI

/// Transient presentation only. Never published by PersonalStore and never
/// written to disk. Legacy free paper still uses its layout-affecting proposal.
@MainActor
final class EditorRealtimePreview:ObservableObject {
    struct Crop:Equatable {
        let day:String
        let layer:PersonalLayer
        let window:PhotoCrop?
    }
    struct PageSample:Equatable {
        var day:String?
        var pair:PersonalPage?
        var group:PersonalPage?
        var width:PersonalLayer?
        var pairLayers:[UUID:PersonalLayer]=[:]
        var groupLayers:[UUID:PersonalLayer]=[:]
        func layer(for base:PersonalLayer,day:String,allowGroup:Bool)->PersonalLayer {
            guard self.day==day else{return base}
            if let width,width.id==base.id {return width}
            if pair != nil {return pairLayers[base.id] ?? base}
            if allowGroup,group != nil {return groupLayers[base.id] ?? base}
            return base
        }
        func applying(to base:PersonalPage,day:String,allowGroup:Bool)->PersonalPage {
            guard self.day==day else{return base}
            var page=pair ?? (allowGroup ? group:nil) ?? base
            if let width,let i=page.items.firstIndex(where:{$0.id==width.id}) {page.items[i]=width}
            return page
        }
    }
    @Published private(set) var page=PageSample()
    @Published private(set) var crop:Crop?
    var pair:PersonalPage? {page.pair}
    var group:PersonalPage? {page.group}
    var width:PersonalLayer? {page.width}
    private func change(day:String?,_ update:(inout PageSample)->Void) {
        var next=page
        if let day,next.day != day {next=PageSample(day:day)}
        update(&next)
        if next.pair==nil && next.group==nil && next.width==nil {next.day=nil}
        if next != page {page=next}
    }
    func setPair(_ value:PersonalPage,day:String){
        guard page.day != day || page.pair != value else{return}
        change(day:day){$0.pair=value;$0.pairLayers=Dictionary(value.items.map{($0.id,$0)},uniquingKeysWith:{first,_ in first})}
    }
    func setGroup(_ value:PersonalPage,day:String){
        guard page.day != day || page.group != value else{return}
        change(day:day){$0.group=value;$0.groupLayers=Dictionary(value.items.map{($0.id,$0)},uniquingKeysWith:{first,_ in first})}
    }
    func setWidth(_ value:PersonalLayer,day:String){change(day:day){$0.width=value}}
    func clearPair(){change(day:nil){$0.pair=nil;$0.pairLayers=[:]}}
    func clearGroup(){change(day:nil){$0.group=nil;$0.groupLayers=[:]}}
    func clearWidth(){change(day:nil){$0.width=nil}}
    func setCrop(_ value:Crop){if crop != value {crop=value}}
    func clearCrop(){if crop != nil {crop=nil}}
    func clearAll(){if page != PageSample(){page=PageSample()};clearCrop()}
}

/// Keep gesture/scroll owner and entire root stable during the preview.
/// This first local consumer still renders exact legal geometry, rather
/// than approximating crop or text transforms with a bitmap.
@MainActor
struct EditorRealtimePageSurface<Content:View>:View {
    let presentation:EditorRealtimePreview
    let day:String
    let base:PersonalPage
    let allowGroup:Bool
    let enabled:Bool
    @ViewBuilder let content:(PersonalPage)->Content
    @State private var sample=EditorRealtimePreview.PageSample()
    var body:some View {
        content(enabled ? sample.applying(to:base,day:day,allowGroup:allowGroup):base)
            .onReceive(presentation.$page){next in
                if next != sample {sample=next}
            }
            .onAppear{sample=presentation.page}
    }
}

@MainActor
struct EditorRealtimeCropSurface<Content:View>:View {
    let presentation:EditorRealtimePreview
    let day:String?
    let layer:PersonalLayer
    @ViewBuilder let content:(PersonalLayer,PhotoCrop?)->Content
    @State private var sample:EditorRealtimePreview.Crop?
    var body:some View {
        let current=sample.flatMap{$0.day==day && $0.layer.id==layer.id ? $0:nil}
        content(current?.layer ?? layer,current?.window)
            .onReceive(presentation.$crop){next in
                if next != sample {sample=next}
            }
            .onAppear{sample=presentation.crop}
    }
}

/// Each subscriber does one dictionary lookup. Unchanged objects retain their
/// view identity, media task and render graph; only a changed proposal causes
/// a local state write. Keep the durable document outside this clock.
@MainActor
struct EditorRealtimeLayerSurface<Content:View>:View {
    let presentation:EditorRealtimePreview
    let day:String
    let base:PersonalLayer
    let allowGroup:Bool
    let enabled:Bool
    @ViewBuilder let content:(PersonalLayer)->Content
    @State private var proposal:PersonalLayer?
    private func refresh(_ sample:EditorRealtimePreview.PageSample) {
        let candidate=enabled ? sample.layer(for:base,day:day,allowGroup:allowGroup):base
        let next=candidate==base ? nil:candidate
        if proposal != next {proposal=next}
    }
    var body:some View {
        content(enabled ? (proposal ?? base):base)
            .onReceive(presentation.$page){refresh($0)}
            .onChange(of:base,initial:true){_,_ in refresh(presentation.page)}
            .onChange(of:allowGroup){_,_ in refresh(presentation.page)}
            .onChange(of:enabled){_,_ in refresh(presentation.page)}
            .onChange(of:day){_,_ in refresh(presentation.page)}
    }
}
