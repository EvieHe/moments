import SwiftUI

struct JournalDecorationMotion:Codable,Equatable {
    enum Effect:String,Codable,CaseIterable {case sparkle="Sparkle",pulse="Pulse",float="Float"}
    var effect:Effect = .sparkle
    var speed:Double=1
    var paused=false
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
    var body:some View {
        if let recipe,recipe.valid,!recipe.paused,let sampleTime,sampleTime.isFinite {
            animated(recipe,time:sampleTime)
        } else if let recipe,recipe.valid,playing,!recipe.paused,scenePhase == .active,!reducedMotion {
            let period=2.5/recipe.speed
            let fps=JournalPlaybackBudget.sampleRate(activeCount:motionLoad,preferred:24)
            TimelineView(.animation(minimumInterval:1.0/Double(fps),paused:false)) { _ in
                // Monotonic, period-aligned phase: no restart on remount and
                // no discontinuity every 60 seconds at fractional speeds.
                animated(recipe,time:ProcessInfo.processInfo.systemUptime.truncatingRemainder(dividingBy:period))
            }
        } else {masked(artwork())}
    }
}
