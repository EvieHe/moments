import SwiftUI
import ImageIO
import UIKit

/// Stable, bundled original prototype artwork. These IDs are persisted in page recipes,
/// never in the user's sticker collection or date records.
enum JournalSystemMotionPreset:String,Codable,CaseIterable,Identifiable {
    case frostTree="frost-tree", lightTree="light-tree", miniFireworks="mini-fireworks"
    case goldOrbit="gold-orbit", stardust, steam, heart, snow
    case surfaceOrbit="surface-orbit-v2", typographyRing="typography-ring-v2", letterRain="letter-rain-v2"
    case refinedGoldOrbit="gold-orbit-v2", quietSteam="quiet-steam-v2", christmasTrace="christmas-trace-v2"
    case cloudSnow="cloud-snow-v2"
    case cloudDust="cloud-dust-v2"
    case colorShower="color-shower-v2"
    case goldTree="gold-tree-v2"
    case silverTree="silver-tree-v2"
    case blueDrops="blue-drops-v2"
    case rainbowGlint="rainbow-glint-v2"
    case musicNotes="music-notes-v2"
    case littleStars="little-stars-v2"
    case littleCat="little-cat-v2"
    case littleSnowman="little-snowman-v2"
    case littleSwimmer="little-swimmer-v2"
    case fullLightTree="full-light-tree-v1"
    case frostCrystalTree="frost-crystal-tree-v1"
    case winterEvergreenTree="winter-evergreen-tree-v1"
    case champagnePearlTree="champagne-pearl-tree-v1"
    static let originalCatalog:[Self]=[.surfaceOrbit,.typographyRing,.letterRain,.refinedGoldOrbit,.quietSteam,.christmasTrace,.cloudSnow,.cloudDust,.colorShower,.goldTree,.silverTree,.blueDrops,.rainbowGlint,.musicNotes,.littleStars,.littleCat,.littleSnowman,.littleSwimmer]
    static let christmasAssets:[Self]=[.fullLightTree,.frostCrystalTree,.winterEvergreenTree,.champagnePearlTree]
    static let catalog:[Self] = {
        guard christmasAssets.allSatisfy({JournalSystemMotionFrames.shared.available($0)}) else{return originalCatalog}
        return originalCatalog.filter{![Self.christmasTrace,.goldTree,.silverTree].contains($0)} + christmasAssets
    }()
    var isR11Asset:Bool {Self.christmasAssets.contains(self)}
    var isCoffeeMotion:Bool {Self.originalCatalog.contains(self) || isR11Asset}
    var usesProceduralMotion:Bool {isCoffeeMotion && !isR11Asset}
    var cycleDuration:Double {isR11Asset ? 5.2:Self.duration}
    var supportsPerspective:Bool {
        switch self {case .surfaceOrbit,.typographyRing,.refinedGoldOrbit,.christmasTrace,.goldTree,.silverTree:return true;default:return false}
    }
    var supportsText:Bool {self == .typographyRing}
    var id:String {rawValue}
    var english:String {
        switch self {
        case .frostTree:return "Frost tree"
        case .lightTree:return "Light tree"
        case .miniFireworks:return "Tiny fireworks"
        case .goldOrbit:return "Golden orbit"
        case .stardust:return "Stardust"
        case .steam:return "Steam"
        case .heart:return "Heart trail"
        case .snow:return "Soft snow"
        case .surfaceOrbit:return "Surface orbit"
        case .typographyRing:return "Typography ring"
        case .letterRain:return "Letter rain"
        case .refinedGoldOrbit:return "Golden orbit"
        case .quietSteam:return "Quiet steam"
        case .christmasTrace:return "Christmas trace"
        case .cloudSnow:return "Snow cloud"
        case .cloudDust:return "Stardust cloud"
        case .colorShower:return "Color shower"
        case .goldTree:return "Golden ribbon tree"
        case .silverTree:return "Silver glitter tree"
        case .blueDrops:return "Blue droplets"
        case .rainbowGlint:return "Prism light"
        case .musicNotes:return "Music notes"
        case .littleStars:return "Floating stars"
        case .littleCat:return "Little cat"
        case .littleSnowman:return "Little snowman"
        case .littleSwimmer:return "Little swimmer"
        case .fullLightTree:return "Full light tree"
        case .frostCrystalTree:return "Frost crystal"
        case .winterEvergreenTree:return "Winter evergreen"
        case .champagnePearlTree:return "Champagne pearl"
        }
    }
    var chinese:String {
        switch self {
        case .frostTree:return "冰晶树"
        case .lightTree:return "彩灯树"
        case .miniFireworks:return "杯口烟花"
        case .goldOrbit:return "金色星轨"
        case .stardust:return "星屑流光"
        case .steam:return "轻盈热气"
        case .heart:return "心动光轨"
        case .snow:return "微光飘雪"
        case .surfaceOrbit:return "冰蓝星尘"
        case .typographyRing:return "立体文字环"
        case .letterRain:return "字符雨"
        case .refinedGoldOrbit:return "香槟金星轨"
        case .quietSteam:return "轻盈热气"
        case .christmasTrace:return "冰晶圣诞树"
        case .cloudSnow:return "云朵飘雪"
        case .cloudDust:return "星尘云"
        case .colorShower:return "彩色光雨"
        case .goldTree:return "金色螺旋树"
        case .silverTree:return "银白星屑树"
        case .blueDrops:return "蓝色水滴"
        case .rainbowGlint:return "彩虹光晕"
        case .musicNotes:return "跳动音符"
        case .littleStars:return "浮动星星"
        case .littleCat:return "小猫"
        case .littleSnowman:return "小雪人"
        case .littleSwimmer:return "泳圈小人"
        case .fullLightTree:return "光轨圣诞树"
        case .frostCrystalTree:return "冰晶霜树"
        case .winterEvergreenTree:return "冬夜松树"
        case .champagnePearlTree:return "香槟丝绒树"
        }
    }
    var name:String {MomentL10n.locale.identifier.lowercased().hasPrefix("zh") ? chinese:english}
    var searchTerms:String {
        switch self {
        case .frostTree,.lightTree:return "Christmas festive tree winter light 圣诞 节日 冬日 光"
        case .miniFireworks:return "celebration fireworks festive 星星 庆祝 节日 烟花"
        case .goldOrbit,.stardust:return "magic sparkle light star 光影 星星 粒子"
        case .steam:return "coffee tea food everyday 咖啡 热气 日常"
        case .heart:return "love pink everyday 爱心 日常"
        case .snow:return "snow winter festive 雪 冬日 节日"
        case .surfaceOrbit,.refinedGoldOrbit:return "coffee orbit light particle 咖啡 光轨 星尘"
        case .typographyRing:return "coffee text letters ring 咖啡 环绕 文字"
        case .letterRain:return "coffee rain text 咖啡 字符 细线"
        case .quietSteam:return "coffee tea steam 咖啡 热气 日常"
        case .christmasTrace:return "Christmas tree ice light 圣诞 冰晶 光轨"
        case .cloudSnow:return "cloud snow winter 云 雪 冬天"
        case .cloudDust:return "cloud star magic 云 星星 光"
        case .colorShower:return "rain confetti colorful 彩色 光雨"
        case .goldTree:return "Christmas gold ribbon tree 圣诞 金色 树"
        case .silverTree:return "Christmas silver sparkle tree 圣诞 银白 树"
        case .blueDrops:return "water rain blue 水 滴 蓝"
        case .rainbowGlint:return "rainbow prism light 彩虹 光晕"
        case .musicNotes:return "music note 音乐 音符"
        case .littleStars:return "star sparkle 星星"
        case .littleCat:return "cat doodle 猫 简笔画"
        case .littleSnowman:return "snowman winter 雪人"
        case .littleSwimmer:return "swim float doodle 泳圈 小人"
        case .fullLightTree,.frostCrystalTree,.winterEvergreenTree,.champagnePearlTree:return "Christmas tree festive winter light 圣诞树 圣诞 节日 冬天 松树"
        }
    }
    func matches(_ term:String)->Bool {
        let words=[rawValue,english,chinese,searchTerms,"dynamic motion 动态"].joined(separator:" ")
        return term.split(whereSeparator:{$0.isWhitespace}).allSatisfy{words.localizedCaseInsensitiveContains(String($0))}
    }
    static let duration:Double=3
    var posterPhase:Double {Double(JournalSystemMotionPack.posterIndex)/Double(JournalSystemMotionPack.frameCount)}
    static func phase(seconds:Double,speed:Double=1,duration:Double=Self.duration)->Double {
        guard seconds.isFinite,speed.isFinite,speed>0,duration.isFinite,duration>0 else{return 0.60}
        let value=(seconds*speed/duration).truncatingRemainder(dividingBy:1)
        return value<0 ? value+1:value
    }
    func placement(day:String)->JournalDecoration {
        // A solid square hit area (no outline-shaped hit holes), and the
        // existing independent decoration transform. Only the recipe draws.
        var value=JournalDecoration.preset(.rectangle,date:day)
        let side:Double=[Self.littleCat,.littleSnowman,.littleSwimmer].contains(self) ? 48:112
        value.width=side;value.height=side;value.filled=true
        return value
    }
}


private final class SystemMotionPackBox:NSObject {
    let pack:JournalSystemMotionPack
    init(_ pack:JournalSystemMotionPack){self.pack=pack}
}

/// All instances share bounded image and mapped resource caches.
final class JournalSystemMotionFrames:@unchecked Sendable {
    static let shared=JournalSystemMotionFrames()
    private let packs=NSCache<NSString,SystemMotionPackBox>()
    private let images=NSCache<NSString,CGImage>()
    private let queue=DispatchQueue(label:"moments.system-motion.decode",qos:.userInitiated)
    private init(){
        packs.countLimit=8;packs.totalCostLimit=16*1024*1024
        images.countLimit=48;images.totalCostLimit=16*1024*1024
    }
    static func resourceURL(_ preset:JournalSystemMotionPreset)->URL? {
        let name="motion-v1-"+preset.rawValue
        return Bundle.main.url(forResource:name,withExtension:"msp",subdirectory:"SystemMotionAssets")
            ?? Bundle.main.url(forResource:name,withExtension:"msp")
    }
    private func pack(_ preset:JournalSystemMotionPreset)->JournalSystemMotionPack? {
        let key=preset.rawValue as NSString
        if let box=packs.object(forKey:key){return box.pack}
        guard let url=Self.resourceURL(preset),let data=try? Data(contentsOf:url,options:.mappedIfSafe),
              let value=JournalSystemMotionPack(data) else{return nil}
        packs.setObject(SystemMotionPackBox(value),forKey:key,cost:data.count)
        return value
    }
    func available(_ preset:JournalSystemMotionPreset)->Bool {preset.usesProceduralMotion || pack(preset) != nil}
    func releaseDecodedFrames(){images.removeAllObjects();packs.removeAllObjects()}
    func cachedFrame(_ preset:JournalSystemMotionPreset,index:Int,maximum:Int=320)->CGImage? {
        let size=maximum<=128 ? 128:320
        return images.object(forKey:"\(preset.rawValue)|\(index)|\(size)" as NSString)
    }
    func frame(_ preset:JournalSystemMotionPreset,index:Int,maximum:Int=320)->CGImage? {
        let size=maximum<=128 ? 128:320
        let key="\(preset.rawValue)|\(index)|\(size)" as NSString
        if let image=images.object(forKey:key){return image}
        guard let png=pack(preset)?.png(index),let source=CGImageSourceCreateWithData(png as CFData,nil) else{return nil}
        let image:CGImage?
        if size<320 {
            image=CGImageSourceCreateThumbnailAtIndex(source,0,[
                kCGImageSourceCreateThumbnailFromImageAlways:true,
                kCGImageSourceThumbnailMaxPixelSize:size,
                kCGImageSourceShouldCacheImmediately:true] as CFDictionary)
        } else {
            image=CGImageSourceCreateImageAtIndex(source,0,[kCGImageSourceShouldCacheImmediately:true] as CFDictionary)
        }
        guard let image else{return nil}
        images.setObject(image,forKey:key,cost:image.bytesPerRow*image.height)
        return image
    }
    private final class DecodeCancellation: @unchecked Sendable {
        private let lock=NSLock()
        private var cancelled=false
        func cancel(){lock.lock();cancelled=true;lock.unlock()}
        var isCancelled:Bool {lock.lock();defer{lock.unlock()};return cancelled}
    }
    func asyncFrame(_ preset:JournalSystemMotionPreset,index:Int,maximum:Int) async -> CGImage? {
        guard !Task.isCancelled else{return nil}
        if let cached=cachedFrame(preset,index:index,maximum:maximum){return cached}
        let token=DecodeCancellation()
        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                queue.async {
                    guard !token.isCancelled else{continuation.resume(returning:nil);return}
                    let image=self.frame(preset,index:index,maximum:maximum)
                    continuation.resume(returning:token.isCancelled ? nil:image)
                }
            }
        } onCancel: {token.cancel()}
    }
}
struct JournalSystemMotionMissing:View {
    var body:some View {
        Image(systemName:"sparkles").foregroundStyle(.secondary.opacity(0.5))
            .accessibilityLabel(MomentL10n.locale.identifier.lowercased().hasPrefix("zh") ? "动态素材不可用":"Motion artwork unavailable")
            .allowsHitTesting(false)
    }
}
struct JournalSystemMotionArtwork:View {
    let preset:JournalSystemMotionPreset
    let phase:Double
    var maximum=320
    var perspective:Double=0.36
    var brightness:Double=1
    var text:String="HAVE A NICE DAY"
    var letterStyle:JournalDecorationMotion.LetterStyle? = nil
    var body:some View {
        if preset.usesProceduralMotion {
            JournalCoffeeMotionArtwork(preset:preset,phase:phase,perspective:perspective,brightness:brightness,text:text,letterStyle:letterStyle)
        } else if let image=JournalSystemMotionFrames.shared.frame(preset,index:JournalSystemMotionPack.index(phase:phase),maximum:maximum) {
            Image(decorative:image,scale:1).resizable().scaledToFit()
                .brightness(preset.isR11Asset ? (brightness-1)*0.25:0).allowsHitTesting(false)
        } else {JournalSystemMotionMissing()}
    }
}
/// Playback owns only its local frame. The shared immutable decoder cache
/// and page/layer scoped last frame keep handoffs independent of view identity.
@MainActor
struct JournalSystemMotionPlayback:View {
    let preset:JournalSystemMotionPreset
    let speed:Double
    let rate:Int
    var maximum=320
    var brightness:Double=1
    var playing=true
    @Environment(\.notebookPlaybackScope) private var scope
    @State private var frame:CGImage?
    @State private var framePreset:JournalSystemMotionPreset?
    @State private var frameScope:String?
    @State private var failedScope:String?
    private struct Config:Equatable {
        let preset:JournalSystemMotionPreset
        let speed:Double
        let rate:Int
        let maximum:Int
        let playing:Bool
        let scopeKey:String?
    }
    private var key:String? {scope?.key("system|"+preset.rawValue+"|"+String(speed))}
    var body:some View {
        let config=Config(preset:preset,speed:speed,rate:max(1,min(20,rate)),maximum:maximum,playing:playing,scopeKey:key)
        let identity=key ?? preset.rawValue
        let retained=key.flatMap{scope?.continuity.lastFrame($0)?.image.cgImage}
        let poster=JournalSystemMotionFrames.shared.cachedFrame(preset,index:JournalSystemMotionPack.posterIndex,maximum:maximum)
        Group {
            if let image=(framePreset==preset && frameScope==identity ? frame:nil) ?? retained ?? poster {
                Image(decorative:image,scale:1).resizable().scaledToFit().brightness(preset.isR11Asset ? (brightness-1)*0.25:0)
            } else if failedScope==identity {JournalSystemMotionMissing()}
            else {Color.clear}
        }.allowsHitTesting(false)
        .task(id:config) {
            let clock=ContinuousClock(),tick=Duration.nanoseconds(Int64(1_000_000_000/config.rate))
            var last:Int?
            if !config.playing {
                // Do not replace a running frame with a poster during a route
                // handoff. Decode the poster only for a cold inactive preview.
                guard frameScope != identity || framePreset != config.preset else{return}
                guard retained==nil else{return}
                let next=await JournalSystemMotionFrames.shared.asyncFrame(config.preset,index:JournalSystemMotionPack.posterIndex,maximum:config.maximum)
                guard !Task.isCancelled else{return}
                if let next {frame=next;framePreset=config.preset;frameScope=identity;failedScope=nil}
                else {failedScope=identity}
                return
            }
            while !Task.isCancelled {
                let deadline=clock.now+tick
                let phase=JournalSystemMotionPreset.phase(seconds:ProcessInfo.processInfo.systemUptime,speed:config.speed,duration:config.preset.cycleDuration)
                let index=JournalSystemMotionPack.index(phase:phase)
                if index != last {
                    let next=await JournalSystemMotionFrames.shared.asyncFrame(config.preset,index:index,maximum:config.maximum)
                    guard !Task.isCancelled else{return}
                    if let next {
                        frame=next;framePreset=config.preset;frameScope=identity;failedScope=nil;last=index
                        if let key=config.scopeKey {scope?.continuity.remember(UIImage(cgImage:next),frame:String(index),for:key)}
                    } else if frameScope != identity && retained==nil && poster==nil {failedScope=identity;return}
                }
                do {try await clock.sleep(until:max(deadline,clock.now+tick/2))}
                catch {return}
            }
        }
    }
}
private struct JournalSystemMotionIDsKey:EnvironmentKey {
    static let defaultValue:Set<UUID>?=nil
}
extension EnvironmentValues {
    var journalSystemMotionIDs:Set<UUID>? {
        get{self[JournalSystemMotionIDsKey.self]}
        set{self[JournalSystemMotionIDsKey.self]=newValue}
    }
}
struct JournalSystemMotionPreview:View {
    let preset:JournalSystemMotionPreset
    var animate:Bool=true
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduced
    var body:some View {
        if animate && scenePhase == .active && !reduced {
            if preset.usesProceduralMotion {
                JournalCoffeeMotionPlayback(preset:preset,speed:1,rate:4)
            } else {
                JournalSystemMotionPlayback(preset:preset,speed:1,rate:4,maximum:128)
            }
        } else {JournalSystemMotionArtwork(preset:preset,phase:preset.posterPhase,maximum:128)}
    }
}

/// The same layer-local eraser mask, opacity and authored parameters used
/// on the paper. Fit the logical frame before applying the mask.
struct JournalSystemMotionLayerThumbnail:View {
    let layer:PersonalLayer
    var body:some View {
        GeometryReader { proxy in
            let logical=layer.logicalSize()
            let unit=min(proxy.size.width/max(1,logical.width),proxy.size.height/max(1,logical.height))
            if let preset=layer.decorationMotion?.systemPreset {
                JournalSystemMotionArtwork(preset:preset,phase:preset.posterPhase,maximum:128,
                    perspective:layer.decorationMotion?.resolvedPerspective ?? 0.36,
                    brightness:layer.decorationMotion?.resolvedBrightness ?? 1,
                    text:layer.decorationMotion?.resolvedRingText ?? "HAVE A NICE DAY",letterStyle:layer.decorationMotion?.letterStyle)
                    .opacity(layer.displayOpacity)
                    .frame(width:logical.width*unit,height:logical.height*unit)
                    .modifier(JournalTextMaskModifier(layer:layer,unit:unit))
                    .frame(maxWidth:.infinity,maxHeight:.infinity)
            } else {JournalSystemMotionMissing().frame(maxWidth:.infinity,maxHeight:.infinity)}
        }.allowsHitTesting(false)
    }
}
