import SwiftUI

struct JournalDecorationMotion:Codable,Equatable {
    enum Effect:String,Codable,CaseIterable {case sparkle="Sparkle",pulse="Pulse",float="Float"}
    var effect:Effect = .sparkle
    var speed:Double=1
    var paused=false
    // A subtle authored sheen, without the generic sparkle icon. Optional for old pages.
    var studioLoop:StudioLoop?
    var studioPhase:Double?
    init(studio:StudioLoop,phase:Double) {
        self.init(effect:studio == .glow || studio == .trace ? .sparkle:.float)
        studioLoop=studio;studioPhase=phase
    }
    var subtleShimmer:Bool?=nil
    static var winterSilverHeart:Self {var value=Self(effect:.sparkle);value.subtleShimmer=true;return value}
    // Keep future catalog IDs intact through local reopen and exchange.
    var systemPresetID:String?=nil
    var perspective:Double?=nil
    var brightness:Double?=nil
    enum LetterStyle:String,Codable {case orbit,floating}
    var letterStyle:LetterStyle?
    var ringText:String?=nil
    var resolvedPerspective:Double {perspective ?? 0.36}
    var resolvedBrightness:Double {brightness ?? 1}
    var resolvedRingText:String {ringText?.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty == false ? (ringText ?? ""):"HAVE A NICE DAY"}
    var systemPreset:JournalSystemMotionPreset? {systemPresetID.flatMap(JournalSystemMotionPreset.init(rawValue:))}
    var isSystemPreset:Bool {systemPresetID != nil}
    // Only new authored content raises the exchange reader requirement.
    // Unknown IDs from older files remain preserved without reclassifying them.
    var requiresCoffeeMotionReader:Bool {
        isSystemPreset && (systemPreset?.isCoffeeMotion == true || perspective != nil || brightness != nil || ringText != nil)
    }
    static func boundedRingText(_ input:String)->String {
        var result="",bytes=0,count=0
        for character in input {
            let length=String(character).utf8.count
            guard count<64,bytes+length<=256 else{break}
            result.append(character);count+=1;bytes+=length
        }
        return result
    }
    var cycleDuration:Double {
        if let studioLoop {
            switch studioLoop {
            case .trace:return 3.55
            case .snow:return 8
            case .dance:return 2.4
            case .swing:return 3.8
            default:return 2.9
            }
        }
        return isSystemPreset ? (systemPreset?.cycleDuration ?? JournalSystemMotionPreset.duration):(effect == .sparkle && subtleShimmer == true ? 3.6:2.5)}
    var valid:Bool {
        (studioPhase.map{$0.isFinite && (0...1).contains($0)} ?? true) &&
        (studioLoop==nil || !isSystemPreset) && speed.isFinite && (0.5...2).contains(speed) &&
        (perspective.map{$0.isFinite && (0.12...0.85).contains($0)} ?? true) &&
        (brightness.map{$0.isFinite && (0.5...1.5).contains($0)} ?? true) &&
        (ringText.map{$0.count<=64 && $0.utf8.count<=256} ?? true) &&
        (systemPresetID.map{!$0.isEmpty && $0.utf8.count<=128 && $0.utf8.allSatisfy{(48...57).contains($0)||(65...90).contains($0)||(97...122).contains($0)||$0==45||$0==95}} ?? true)
    }
    init(effect:Effect = .sparkle,speed:Double=1,paused:Bool=false,systemPreset:JournalSystemMotionPreset?=nil) {
        self.effect=effect;self.speed=speed;self.paused=paused;systemPresetID=systemPreset?.rawValue
    }
    private enum CodingKeys:String,CodingKey {case effect,speed,paused,perspective,brightness,ringText,letterStyle,subtleShimmer,studioLoop,studioPhase;case systemPresetID="systemPreset"}
}
struct JournalAnimatedDecoration<Artwork:View>:View {
    let recipe:JournalDecorationMotion?
    let playing:Bool
    var layer:PersonalLayer?=nil
    var unit:CGFloat=1
    var cacheMask=false
    var sampleTime:Double?=nil
    @ViewBuilder let artwork:()->Artwork
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reducedMotion
    @Environment(\.journalMotionLoad) private var motionLoad
    @Environment(\.journalSystemMotionIDs) private var activeIDs
    @Environment(\.notebookPlaybackScope) private var scope
    private var systemAllowed:Bool {
        guard let activeIDs,let layer else{return true}
        return activeIDs.contains(layer.id)
    }

    @ViewBuilder private func masked<V:View>(_ value:V)->some View {
        if let layer {value.modifier(JournalTextMaskModifier(layer:layer,unit:unit,cacheHistory:cacheMask))}
        else {value}
    }
    @ViewBuilder private func animated(_ recipe:JournalDecorationMotion,time:Double)->some View {
        if let loop=recipe.studioLoop {
            let fraction=time*recipe.speed/recipe.cycleDuration+(recipe.studioPhase ?? 0)
            masked(artwork()).modifier(StudioLoopModifier(loop:loop,fraction:fraction-floor(fraction),unit:unit))
        } else {standard(recipe,time:time)}
    }
    private func standard(_ recipe:JournalDecorationMotion,time:Double)->some View {
        let quiet=recipe.effect == .sparkle && recipe.subtleShimmer == true
        let phase=time*recipe.speed*2*Double.pi/recipe.cycleDuration
        let wave=(sin(phase)+1)/2
        // Mask the composed artwork and sparkle before motion, so the holes
        // travel with it rather than staying at fixed paper coordinates.
        return masked(artwork()
            .opacity(recipe.effect == .sparkle ? (quiet ? 0.86+0.14*wave:0.68+0.32*wave):1)
            .overlay {
                if recipe.effect == .sparkle && !quiet {
                    Image(systemName:"sparkle").font(.system(size:12)).foregroundStyle(.white)
                        .opacity(wave*0.9).scaleEffect(0.7+0.3*wave)
                        .frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.topTrailing)
                        .allowsHitTesting(false)
                }
            })
            .scaleEffect(recipe.effect == .pulse ? 0.92+0.08*wave:1)
            .offset(y:recipe.effect == .float ? -2*wave:0)
    }
    private func presetArtwork(_ preset:JournalSystemMotionPreset,phase:Double)->some View {
        masked(JournalSystemMotionArtwork(preset:preset,phase:phase,
            perspective:recipe?.resolvedPerspective ?? 0.36,brightness:recipe?.resolvedBrightness ?? 1,text:recipe?.resolvedRingText ?? "HAVE A NICE DAY",letterStyle:recipe?.letterStyle)
            .opacity(layer?.displayOpacity ?? 1))
    }
    var body:some View {
        if let recipe,recipe.valid,recipe.isSystemPreset {
            if let preset=recipe.systemPreset {
                if !recipe.paused,let sampleTime,sampleTime.isFinite {
                    presetArtwork(preset,phase:JournalSystemMotionPreset.phase(seconds:sampleTime,speed:recipe.speed,duration:preset.cycleDuration))
                } else if !recipe.paused {
                    let active=playing && systemAllowed && scenePhase == .active && !reducedMotion
                    if preset.usesProceduralMotion {
                        masked(JournalCoffeeMotionPlayback(preset:preset,speed:recipe.speed,
                            rate:JournalSystemMotionPack.sampleRate(activeCount:motionLoad),
                            perspective:recipe.resolvedPerspective,brightness:recipe.resolvedBrightness,text:recipe.resolvedRingText,letterStyle:recipe.letterStyle,playing:active)
                            .opacity(layer?.displayOpacity ?? 1))
                    } else {
                        // Keep the same view and its last frame while eligibility
                        // changes; no main-thread PNG decode on a scroll tick.
                        masked(JournalSystemMotionPlayback(preset:preset,speed:recipe.speed,
                            rate:JournalSystemMotionPack.sampleRate(activeCount:motionLoad),brightness:recipe.resolvedBrightness,playing:active)
                            .opacity(layer?.displayOpacity ?? 1))
                    }
                } else {presetArtwork(preset,phase:preset.posterPhase)}
            } else {masked(JournalSystemMotionMissing().opacity(layer?.displayOpacity ?? 1))}
        } else if let recipe,recipe.valid,!recipe.paused,let sampleTime,sampleTime.isFinite {
            animated(recipe,time:sampleTime)
        } else if let recipe,recipe.valid,!recipe.paused {
            let period=recipe.cycleDuration/recipe.speed
            let fps=JournalPlaybackBudget.sampleRate(activeCount:motionLoad,preferred:24)
            let active=playing && scenePhase == .active && !reducedMotion
            let key=scope?.key("effect|"+recipe.effect.rawValue+"|"+String(recipe.speed)+"|"+String(recipe.cycleDuration))
            TimelineView(.animation(minimumInterval:1.0/Double(fps),paused:!active)) { _ in
                let seconds:Double?=active
                    ? ProcessInfo.processInfo.systemUptime.truncatingRemainder(dividingBy:period)
                    : key.flatMap{scope?.continuity.lastSample($0)}
                Group {
                    if let seconds {animated(recipe,time:seconds)}
                    else {masked(artwork())}
                }.onChange(of:seconds,initial:true) {_,value in
                    if active,let value,let key {scope?.continuity.rememberSample(value,for:key)}
                }
            }
        } else {masked(artwork())}
    }
}

/// Stateless phase sampling: reader, reduced-motion resting pose and movie
/// export use the same artwork. No per-frame writes to persisted layers.
private struct StudioLoopModifier:ViewModifier {
    let loop:StudioLoop
    let fraction:Double
    let unit:CGFloat
    @ViewBuilder func body(content:Content)->some View {
        let wave=sin(2*Double.pi*fraction)
        switch loop {
        case .glow:
            content.opacity(0.80+0.20*wave).scaleEffect(1+0.065*wave)
        case .tilt,.rock:
            content.rotationEffect(.degrees((loop == .tilt ? 3.6:5.2)*wave))
                .offset(y:unit*1.2*wave)
        case .swing:
            content.rotationEffect(.degrees(6.5*wave),anchor:UnitPoint(x:0.5,y:0.12))
        case .dance:
            content.rotationEffect(.degrees(6*wave),anchor:.bottom)
                .offset(y:unit*(1-4*abs(wave)))
        case .trace:
            content.overlay {
                LinearGradient(colors:[.clear,.white.opacity(0.9),.clear],
                               startPoint:UnitPoint(x:0.5,y:fraction*1.3-0.30),
                               endPoint:UnitPoint(x:0.5,y:fraction*1.3))
                    .mask(content).allowsHitTesting(false)
            }
        case .snow:
            content.visualEffect { art,proxy in
                art.offset(x:unit*1.6*wave,y:proxy.size.height*fraction)
            }.overlay {
                content.visualEffect { art,proxy in
                    art.offset(x:unit*1.6*wave,y:proxy.size.height*(fraction-1))
                }
            }.clipped()
        }
    }
}
