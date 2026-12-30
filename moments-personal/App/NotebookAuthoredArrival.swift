import SwiftUI

private struct NotebookDefaultArrivalEnabledKey:EnvironmentKey {static let defaultValue=true}
extension EnvironmentValues {
    var notebookDefaultArrivalEnabled:Bool {
        get {self[NotebookDefaultArrivalEnabledKey.self]}
        set {self[NotebookDefaultArrivalEnabledKey.self]=newValue}
    }
}
private struct NotebookArrivalEligibleKey:EnvironmentKey {static let defaultValue=true}
extension EnvironmentValues {
    var notebookArrivalEligible:Bool {
        get {self[NotebookArrivalEligibleKey.self]}
        set {self[NotebookArrivalEligibleKey.self]=newValue}
    }
}

/// Immutable session admission token. There is no frame-rate time in the
/// environment: descendants receive only pending / admitted / complete.
enum NotebookArrivalPresentation:Equatable {
    case pending, admitted(TimeInterval), complete
}
private struct NotebookArrivalPresentationKey:EnvironmentKey {
    static let defaultValue:NotebookArrivalPresentation = .complete
}
extension EnvironmentValues {
    var notebookArrivalPresentation:NotebookArrivalPresentation {
        get {self[NotebookArrivalPresentationKey.self]}
        set {self[NotebookArrivalPresentationKey.self]=newValue}
    }
}

enum NotebookArrivalPolicy {
    static let defaultRecipe=JournalPageRevealRecipe(effect:.together,speed:.fast)
    static let defaultDuration:Double=0.34
    static func delay(_ layer:PersonalLayer,order:Int)->Double {
        let base:Double=layer.isPhoto ? 0:layer.isText ? 0.035:layer.isSticker ? 0.055:0.085
        return base+Double(max(0,order)%4)*0.012
    }
    static func resolved(_ authored:JournalPageRevealRecipe?)->JournalPageRevealRecipe {authored ?? defaultRecipe}
    static func eligible(_ layer:PersonalLayer,authored:JournalPageRevealRecipe?)->Bool {
        guard !layer.isEmptyPhotoFrame else{return false}
        if authored != nil {return authored?.effect != JournalPageRevealRecipe.Effect.none}
        if NotebookStickerMotion.movableTemplateSubject(layer) {return true}
        return layer.locked != true && layer.compositionGenerated != true && layer.calendarSlotDate == nil && layer.calendarLabelDate == nil && layer.studioSlotIndex == nil && layer.studioInstanceMember != true
    }
}

/// Both the native leaf animation and the prepared compositor use the same
/// authored timing/pose. Default arrivals retain their subtle role sequence.
struct NotebookArrivalTrack:Equatable {
    let delay:Double
    let duration:Double
    let scale:CGFloat
    let lift:CGFloat
    let pop:Bool
    let wipe:Bool
    // An unvisited sheet is still a legible preview. Only explicitly authored
    // reveals may start fully concealed. Admission still happens at rest.
    let previewOpacity:Double

    init(recipe:JournalPageRevealRecipe?,layer:PersonalLayer?,order:Int) {
        previewOpacity=recipe == nil ? 0.74:0
        if let recipe {
            delay=recipe.delay(order);duration=recipe.duration;scale=recipe.scale
            lift=recipe.lift;pop=recipe.effect == .pop;wipe=recipe.coastalWipe == true
        } else {
            delay=layer.map{NotebookArrivalPolicy.delay($0,order:order)} ?? 0
            duration=0.20;scale=layer?.isPhoto == true ? 0.985:0.975
            lift=layer?.isPhoto == true ? 4:5;pop=false;wipe=false
        }
    }
    var end:Double {delay+duration}
    func progress(elapsed:Double)->Double {
        let t=min(1,max(0,(elapsed-delay)/max(0.001,duration)))
        return 1-pow(1-t,3)
    }
    func opacity(progress:Double)->Double {
        previewOpacity+(1-previewOpacity)*min(1,max(0,progress))
    }
    func animation(elapsed:Double)->Animation {
        let remaining=max(0.001,end-max(delay,elapsed))
        let curve:Animation=pop ? .spring(response:remaining,dampingFraction:0.68):.easeOut(duration:remaining)
        return curve.delay(max(0,delay-elapsed))
    }
}

@MainActor
struct NotebookAuthoredArrival:ViewModifier {
    let recipe:JournalPageRevealRecipe?
    let itemCount:Int
    let enabled:Bool
    @Environment(\.notebookPlaybackScope) private var scope
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.notebookDefaultArrivalEnabled) private var defaultEnabled
    @Environment(\.notebookPagerLayerContext) private var pagerContext
    @State private var publication:NotebookArrivalPresentation = .pending

    private struct Trigger:Equatable {
        let page:String
        let session:UUID
        let recipe:JournalPageRevealRecipe
        let enabled:Bool
        let animate:Bool
        let count:Int
    }
    private func presentation(animate:Bool,duration:Double)->NotebookArrivalPresentation {
        guard let scope,animate,scenePhase == .active,
              !scope.continuity.arrivalSkipped(scope.page) else{return .complete}
        guard let start=scope.continuity.arrivalEpoch(scope.page) else{return .pending}
        return ProcessInfo.processInfo.systemUptime-start >= duration ? .complete:.admitted(start)
    }
    func body(content:Content)->some View {
        let authored=recipe
        let recipe=NotebookArrivalPolicy.resolved(authored)
        let active=enabled && scenePhase == .active
        let animate=recipe.effect != .none && itemCount>0 && (authored != nil || defaultEnabled) && !reduced
        let duration=authored == nil ? NotebookArrivalPolicy.defaultDuration:recipe.delay(itemCount-1)+recipe.duration+(recipe.effect == .pop ? 0.25:0)
        let trigger=scope.map {Trigger(page:$0.page,session:$0.continuity.sessionID,recipe:recipe,
            enabled:active,animate:animate,count:itemCount)}
        let _=publication
        // Keep one modifier identity through reading -> editing -> reading.
        // Dropping the playback scope must not remount the entire workspace.
        return content.environment(\.notebookArrivalPresentation,presentation(animate:animate,duration:duration))
            .task(id:trigger) {
                guard !Task.isCancelled,let scope,active,!scope.continuity.arrivalSkipped(scope.page) else{return}
                guard animate else {
                    scope.continuity.skipArrival(scope.page);publication = .complete;return
                }
                let start=scope.continuity.beginArrival(scope.page)
                let remaining=max(0,duration-(scope.continuity.arrivalElapsed(scope.page) ?? 0))
                guard remaining>0 else{publication = .complete;return}
                pagerContext?.motion.deferPreparation(until:start+duration+0.12)
                publication = .admitted(start)
                do {try await Task.sleep(for:.seconds(remaining))} catch{return}
                guard !Task.isCancelled else{return}
                publication = .complete
            }
    }
}

/// A leaf-local native animation: one start and one model-layer target.
/// SwiftUI/Core Animation interpolate render properties; the paper tree is
/// not sampled at 24 Hz. Remounts catch up from the original session epoch.
private struct NotebookNativeLayerArrival:ViewModifier {
    let phase:NotebookArrivalPresentation
    let track:NotebookArrivalTrack
    @State private var appliedEpoch:TimeInterval?
    @State private var progress:Double=0

    private var pose:Double {
        switch phase {
        case .pending:return 0
        case .complete:return 1
        case .admitted(let epoch):
            if appliedEpoch==epoch {return progress}
            return track.progress(elapsed:max(0,ProcessInfo.processInfo.systemUptime-epoch))
        }
    }
    func body(content:Content)->some View {
        let q=pose
        content
            .modifier(ShoreReveal(enabled:track.wipe,progress:CGFloat(q)))
            .opacity(track.opacity(progress:q))
            .scaleEffect(track.scale+(1-track.scale)*CGFloat(q))
            .offset(y:track.lift*CGFloat(1-q))
            .task(id:phase) {
                var tx=Transaction(animation:nil);tx.disablesAnimations=true
                switch phase {
                case .pending:
                    withTransaction(tx){appliedEpoch=nil;progress=0}
                case .complete:
                    withTransaction(tx){appliedEpoch=nil;progress=1}
                case .admitted(let epoch):
                    let elapsed=max(0,ProcessInfo.processInfo.systemUptime-epoch)
                    withTransaction(tx){appliedEpoch=epoch;progress=track.progress(elapsed:elapsed)}
                    guard elapsed<track.end else{return}
                    await Task.yield()
                    guard !Task.isCancelled else{return}
                    withAnimation(track.animation(elapsed:max(0,ProcessInfo.processInfo.systemUptime-epoch))) {progress=1}
                }
            }
    }
}

/// Explicit export time continues to use the deterministic existing sampler.
/// Only read-only session playback uses the native leaf animation.
struct NotebookAuthoredLayerSample:ViewModifier {
    let recipe:JournalPageRevealRecipe?
    let order:Int
    let enabled:Bool
    var sampleTime:Double?=nil
    var defaultArrival:Bool=false
    var layer:PersonalLayer?=nil
    @Environment(\.notebookArrivalPresentation) private var phase
    @ViewBuilder func body(content:Content)->some View {
        if let sampleTime {
            content.modifier(StudioSample(seconds:enabled ? sampleTime:nil,recipe:recipe,order:order))
        } else if enabled,defaultArrival,recipe?.effect != JournalPageRevealRecipe.Effect.none {
            content.modifier(NotebookNativeLayerArrival(phase:phase,track:NotebookArrivalTrack(recipe:recipe,layer:layer,order:order)))
        } else {content}
    }
}
