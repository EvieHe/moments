import SwiftUI

struct JournalDecorationMotion:Codable,Equatable {
    enum Effect:String,Codable,CaseIterable {case sparkle="Sparkle",pulse="Pulse",float="Float"}
    var effect:Effect = .sparkle
    var speed:Double=1
    var paused=false
    var systemPreset:JournalSystemMotionPreset?=nil
    var cycleDuration:Double {systemPreset == nil ? 2.5:JournalSystemMotionPreset.duration}
    var valid:Bool{speed.isFinite && (0.5...2).contains(speed)}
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
    private var presetInterval:Double {1.0/Double(max(8,min(20,32/max(1,motionLoad))))}

    @ViewBuilder private func masked<V:View>(_ value:V)->some View {
        if let layer {value.modifier(JournalTextMaskModifier(layer:layer,unit:unit,cacheHistory:cacheMask))}
        else {value}
    }
    private func animated(_ recipe:JournalDecorationMotion,time:Double)->some View {
        let phase=time*recipe.speed*2*Double.pi/2.5
        let wave=(sin(phase)+1)/2
        // Mask the composed artwork and sparkle before motion, so the holes
        // travel with it rather than staying at fixed paper coordinates.
        return masked(artwork()
            .opacity(recipe.effect == .sparkle ? 0.68+0.32*wave:1)
            .overlay {
                if recipe.effect == .sparkle {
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
        masked(JournalSystemMotionArtwork(preset:preset,phase:phase)
            .opacity(layer?.displayOpacity ?? 1))
    }
    var body:some View {
        if let recipe,recipe.valid,let preset=recipe.systemPreset {
            if !recipe.paused,let sampleTime,sampleTime.isFinite {
                presetArtwork(preset,phase:JournalSystemMotionPreset.phase(seconds:sampleTime,speed:recipe.speed))
            } else if playing,!recipe.paused,scenePhase == .active,!reducedMotion {
                TimelineView(.animation(minimumInterval:presetInterval)) { context in
                    presetArtwork(preset,phase:JournalSystemMotionPreset.phase(seconds:context.date.timeIntervalSinceReferenceDate,speed:recipe.speed))
                }
            } else {presetArtwork(preset,phase:preset.posterPhase)}
        } else if let recipe,recipe.valid,!recipe.paused,let sampleTime,sampleTime.isFinite {
            animated(recipe,time:sampleTime)
        } else if let recipe,recipe.valid,playing,!recipe.paused,scenePhase == .active,!reducedMotion {
            TimelineView(.animation(minimumInterval:1.0/24,paused:false)) {context in
                animated(recipe,time:context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy:60))
            }
        } else {masked(artwork())}
    }
}
