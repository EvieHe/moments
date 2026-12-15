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
private struct NotebookArrivalTimeKey:EnvironmentKey {
    static let defaultValue:Double?=nil
}
extension EnvironmentValues {
    var notebookArrivalTime:Double? {
        get {self[NotebookArrivalTimeKey.self]}
        set {self[NotebookArrivalTimeKey.self]=newValue}
    }
}

/// A saved or default page entrance runs once per notebook browsing session. The
/// existing export sampler supplies its actual order, duration and effect.
/// Do not restart on projection ticks, cover remounts or reader handoff.
enum NotebookArrivalPolicy {
    /// Fast, subtle and display-only. A saved .none is an explicit opt-out.
    static let defaultRecipe=JournalPageRevealRecipe(effect:.together,speed:.fast)
    // A short, bounded role sequence: large imagery before lightweight accents.
    static let defaultDuration:Double=0.34
    static func delay(_ layer:PersonalLayer,order:Int)->Double {
        let base:Double=layer.isPhoto ? 0:layer.isText ? 0.035:layer.isSticker ? 0.055:0.085
        return base+Double(max(0,order)%4)*0.012
    }
    static func resolved(_ authored:JournalPageRevealRecipe?)->JournalPageRevealRecipe {authored ?? defaultRecipe}
    static func eligible(_ layer:PersonalLayer,authored:JournalPageRevealRecipe?)->Bool {
        if authored != nil {return !layer.isDecoration}
        return layer.locked != true && layer.compositionGenerated != true && !layer.isEmptyPhotoFrame && layer.calendarSlotDate == nil && layer.calendarLabelDate == nil && layer.studioSlotIndex == nil && layer.studioInstanceMember != true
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
    @State private var sampling=false

    private struct Trigger:Equatable {
        let page:String
        let recipe:JournalPageRevealRecipe
        let enabled:Bool
        let count:Int
    }

    @ViewBuilder func body(content:Content)->some View {
        let authored=recipe
        let recipe=NotebookArrivalPolicy.resolved(authored)
        if let scope,recipe.effect != .none,itemCount>0,authored != nil || defaultEnabled {
            let active=enabled && !reduced && scenePhase == .active
            let duration=authored == nil ? NotebookArrivalPolicy.defaultDuration:recipe.delay(itemCount-1)+recipe.duration
            TimelineView(.animation(minimumInterval:1.0/24,paused:!sampling || !active)) { _ in
                let elapsed=scope.continuity.arrivalElapsed(scope.page)
                // Before the first eligible render, keep the authored layer
                // concealed; after a remount sample the same existing epoch.
                let sample:Double? = reduced ? nil : elapsed.map {min(duration,$0)} ?? (active ? 0:nil)
                content.environment(\.notebookArrivalTime,sample)
            }
            .task(id:Trigger(page:scope.page,recipe:recipe,enabled:active,count:itemCount)) {
                guard active else {sampling=false;return}
                _=scope.continuity.beginArrival(scope.page)
                let remaining=max(0,duration-(scope.continuity.arrivalElapsed(scope.page) ?? 0))
                guard remaining>0 else {sampling=false;return}
                sampling=true
                do {try await Task.sleep(for:.seconds(remaining))} catch{return}
                sampling=false
            }
        } else {content}
    }
}

/// Use the saved recipe, not the physical sticker spring. This modifier is
/// attached only to read-only artwork; editor hit areas and export are intact.
struct NotebookAuthoredLayerSample:ViewModifier {
    let recipe:JournalPageRevealRecipe?
    let order:Int
    let enabled:Bool
    var sampleTime:Double?=nil
    var defaultArrival:Bool=false
    var layer:PersonalLayer?=nil
    @Environment(\.notebookArrivalTime) private var time
    func body(content:Content)->some View {
        // Export supplies its own time and authored recipe; do not add a
        // presentation default to persisted or exported animation.
        let effective = defaultArrival && sampleTime == nil ? NotebookArrivalPolicy.resolved(recipe):recipe
        if defaultArrival,recipe==nil,sampleTime==nil,enabled,let layer,let time {
            let t=min(1,max(0,(time-NotebookArrivalPolicy.delay(layer,order:order))/0.20))
            let remaining=1-t
            let q=1-remaining*remaining*remaining
            content.opacity(q).offset(y:CGFloat(1-q)*(layer.isPhoto ? 4:5))
                .scaleEffect(1-CGFloat(1-q)*(layer.isPhoto ? 0.015:0.025))
        } else {
            content.modifier(StudioSample(seconds:enabled ? (sampleTime ?? time):nil,recipe:effective,order:order))
        }
    }
}
