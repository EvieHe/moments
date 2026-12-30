#if DEBUG || (targetEnvironment(simulator) && MOMENTS_RELEASE_UI_FIXTURES)
import SwiftUI
import UIKit

/// Seed only the UUID-scoped test store selected by MomentsPersonalApp.
/// No user journals, imports, account data, or persistent performance logs.
@MainActor
enum JournalPerformanceFixture {
    static func seed(_ store:PersonalStore,arrivalFixture:Bool=false)throws {
        var notebook=PersonalNotebook()
        var media:[String:Data]=[:]
        let format=UIGraphicsImageRendererFormat();format.scale=1;format.opaque=false
        func makeAsset(_ index:Int,side:Int)throws->String {
            let edge=CGFloat(side)
            let image=UIGraphicsImageRenderer(size:CGSize(width:edge,height:edge),format:format).image { context in
                UIColor(hue:CGFloat(index%47)/47,saturation:0.6,brightness:0.86,alpha:1).setFill()
                context.cgContext.fillEllipse(in:CGRect(x:edge*0.07,y:edge*0.07,width:edge*0.86,height:edge*0.86))
                UIColor.white.withAlphaComponent(0.75).setFill()
                context.cgContext.fill(CGRect(x:edge*0.17,y:edge*0.4,width:edge*0.66,height:edge*0.13))
            }
            guard let bytes=image.pngData() else{throw PersonalStorageError.invalid}
            let key=PersonalStore.digest(bytes);media[key]=bytes;return key
        }
        let assets=try (0..<10).map{try makeAsset($0,side:720)}
        let today=PersonalDay.today
        let densities=[10,30,60,60,30,10]
        let effects:[JournalPageRevealRecipe.Effect]=[.cascade,.drift,.pop,.cascade,.together,.none]
        let pageCount=arrivalFixture ? densities.count:50
        for index in 0..<pageCount {
            guard let date=PersonalDay.calendar.date(byAdding:.day,value:-index,to:Date()) else{throw PersonalStorageError.invalid}
            let day=PersonalDay.key(date)
            var page=PersonalPage();page.paperRatio = arrivalFixture ? .story:.portrait
            let count=arrivalFixture ? densities[index]:20
            let columns=arrivalFixture ? (count<=10 ? 3:count<=30 ? 5:8):4
            let rows=(count+columns-1)/columns
            let cellW=340.0/Double(columns),cellH=min(82,410.0/Double(rows))
            let sizing=min(1,min(cellW,cellH)/82)
            if arrivalFixture {page.revealRecipe=JournalPageRevealRecipe(effect:effects[index],speed:.fast)}
            for slot in 0..<count {
                let center=arrivalFixture ?
                    LayerPoint(x:(Double(slot%columns)+0.5)*cellW/340,y:(14+(Double(slot/columns)+0.5)*cellH)/340):
                    LayerPoint(x:Double(42+85*(slot%4))/340,y:Double(43+82*(slot/4))/340)
                var layer=PersonalLayer(sticker:assets[(index+slot)%assets.count],at:center)
                if slot>=count-2 {
                    let preset:JournalSystemMotionPreset=slot==count-2 ? .frostTree:.surfaceOrbit
                    layer.sticker="";layer.kind = .decoration
                    layer.decoration=preset.placement(day:day)
                    layer.decorationMotion=JournalDecorationMotion(systemPreset:preset)
                    // The 8-column workload otherwise produces 0.233, below
                    // the 0.25 minimum enforced on restore by PersonalStore.
                    layer.scale=max(0.25,0.45*(arrivalFixture ? sizing:1))
                } else if slot%3==0 {
                    layer.kind = .photo;layer.photoAspect=1
                    layer.photoFrameWidth=62*(arrivalFixture ? sizing:1);layer.photoFrameHeight=62*(arrivalFixture ? sizing:1)
                    layer.shadow=true
                } else {
                    layer.kind = .sticker;layer.stickerAspect=1
                    layer.scale=0.52*(arrivalFixture ? sizing:1);layer.shadow=true
                }
                if slot<6 {layer.locked=true}
                page.items.append(layer)
            }
            guard page.fitsPaper else{throw PersonalStorageError.paperOverflow}
            notebook.pages[day]=page
        }
        notebook.diaryLastPage=today
        for asset in assets {notebook.stickers[asset]=PersonalSticker(id:asset,sourcePhoto:nil,day:today,created:Date(timeIntervalSinceReferenceDate:1000))}
        let metadata=try JSONDecoder().decode(DailyPhotoMetadata.self,from:Data("{}".utf8))
        notebook.dailyStickers=try (0..<30).map { index in
            let source=try makeAsset(10+index,side:96)
            return DailyStickerRecord(id:UUID(),day:today,asset:assets[index%assets.count],source:source,
                recorded:Date(timeIntervalSinceReferenceDate:1000+Double(index)),metadata:metadata)
        }
        try PersonalStore.validateNotebook(notebook)
        let version=MomentsSchema.backupVersion(capture:notebook.requiresCaptureReader,composition:notebook.requiresCompositionReader,
            v31:notebook.requiresV31Reader,art:notebook.requiresArtReader,paperBackground:notebook.requiresPaperBackgroundReader,
            editor:notebook.requiresEditorReader,offPaper:notebook.requiresOffPaperReader,elementMask:notebook.requiresElementMaskReader,
            systemMotion:notebook.requiresSystemMotionReader,coffeeMotion:notebook.requiresCoffeeMotionReader)
        let referenced=PersonalStore.referencedKeys(notebook)
        media=media.filter{referenced.contains($0.key)}
        try store.restore(JSONEncoder().encode(PersonalBackup(version:version,notebook:notebook,media:media)))
        guard store.pageKeys(.diary).count==pageCount,store.page(today).items.count==(arrivalFixture ? densities[0]:20),
              store.dailyRecords(today).count==30 else{
            throw PersonalStorageError.invalid
        }
    }
}

/// Record bounded display-link callback intervals only when explicitly enabled.
/// No continuous UI updates, storage, or analytics on the normal app path.
@MainActor
private final class JournalPerformanceProbe:NSObject {
    private var link:CADisplayLink?
    private var previous:CFTimeInterval?
    private var started:CFTimeInterval?
    private var intervals:[Double]=[]
    private var excess:Double=0
    func start() {
        guard link==nil else{return}
        let display=CADisplayLink(target:self,selector:#selector(tick(_:)))
        display.add(to:.main,forMode:.common)
        link=display
    }
    func stop() {
        link?.invalidate();link=nil;previous=nil;started=nil
        intervals.removeAll(keepingCapacity:true);excess=0
    }
    @objc private func tick(_ display:CADisplayLink) {
        let now=display.timestamp
        if started==nil {started=now}
        if let previous {
            let dt=(now-previous)*1000
            let expected=max(1,(display.targetTimestamp-display.timestamp)*1000)
            if dt.isFinite,dt>0 {
                intervals.append(dt)
                excess+=max(0,dt-expected)
            }
        }
        previous=now
        if let started,now-started>=2 || intervals.count>=300 {
            if let p95=JournalTrace.percentile(intervals,0.95) {
                JournalTrace.frameWindow(count:intervals.count,p95:p95,excess:excess,seconds:now-started)
            }
            self.started=now;intervals.removeAll(keepingCapacity:true);excess=0
        }
    }
}

@MainActor
struct JournalPerformanceProbeModifier:ViewModifier {
    @Environment(\.scenePhase) private var phase
    @State private var probe=JournalPerformanceProbe()
    private var enabled:Bool {
        ProcessInfo.processInfo.environment["MOMENTS_PERF_TRACE"]=="1" &&
        ProcessInfo.processInfo.environment["MOMENTS_UI_RUN"].flatMap(UUID.init(uuidString:)) != nil
    }
    func body(content:Content)->some View {
        content.onAppear {if enabled,phase == .active {probe.start()}}
            .onChange(of:phase){_,value in
                if enabled,value == .active {probe.start()} else {probe.stop()}
            }
            .onDisappear{probe.stop()}
    }
}
#endif
