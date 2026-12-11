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
    @ViewBuilder let artwork:()->Artwork
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reducedMotion
    var body:some View {
        if let recipe,recipe.valid,playing,!recipe.paused,scenePhase == .active,!reducedMotion {
            TimelineView(.animation(minimumInterval:1.0/24,paused:false)) {context in
                let phase=context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy:60)*recipe.speed*2*Double.pi/2.5
                let wave=(sin(phase)+1)/2
                artwork()
                    .opacity(recipe.effect == .sparkle ? 0.68+0.32*wave:1)
                    .scaleEffect(recipe.effect == .pulse ? 0.92+0.08*wave:1)
                    .offset(y:recipe.effect == .float ? -2*wave:0)
                    .overlay {
                        if recipe.effect == .sparkle {
                            Image(systemName:"sparkle").font(.system(size:12)).foregroundStyle(.white)
                                .opacity(wave*0.9).scaleEffect(0.7+0.3*wave)
                                .frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.topTrailing)
                                .allowsHitTesting(false)
                        }
                    }
            }
        } else {artwork()}
    }
}
