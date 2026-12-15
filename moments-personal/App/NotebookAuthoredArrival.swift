import SwiftUI

private struct NotebookArrivalTimeKey:EnvironmentKey {
    static let defaultValue:Double?=nil
}
extension EnvironmentValues {
    var notebookArrivalTime:Double? {
        get {self[NotebookArrivalTimeKey.self]}
        set {self[NotebookArrivalTimeKey.self]=newValue}
    }
}

/// A saved page entrance runs once per notebook browsing session. The
/// existing export sampler supplies its actual order, duration and effect.
/// Do not restart on projection ticks, cover remounts or reader handoff.
@MainActor
struct NotebookAuthoredArrival:ViewModifier {
    let recipe:JournalPageRevealRecipe?
    let itemCount:Int
    let enabled:Bool
    @Environment(\.notebookPlaybackScope) private var scope
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.scenePhase) private var scenePhase
    @State private var sampling=false

    private struct Trigger:Equatable {
        let page:String
        let recipe:JournalPageRevealRecipe
        let enabled:Bool
        let count:Int
    }

    @ViewBuilder func body(content:Content)->some View {
        if let scope,let recipe,recipe.effect != .none,itemCount>0 {
            let active=enabled && !reduced && scenePhase == .active
            let duration=recipe.delay(itemCount-1)+recipe.duration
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
    @Environment(\.notebookArrivalTime) private var time
    func body(content:Content)->some View {
        content.modifier(StudioSample(seconds:enabled ? time:nil,recipe:recipe,order:order))
    }
}
