import Foundation
var count=0
func check(_ condition: @autoclosure () -> Bool) { count += 1; precondition(condition()) }
var state=NotebookPlaybackPhaseState()
for i in 0..<1000 {
    let key="page-\(i/20)|layer-\(i%20)"
    check(state.elapsed(key,now:10)==0)
    state.rememberSample(Double(i)/1000,key:key)
}
for i in 0..<1000 {
    let key="page-\(i/20)|layer-\(i%20)"
    check(state.elapsed(key,now:20)==10)
    check(state.lastSample(key)==Double(i)/1000)
    state.rememberSample(.nan,key:key)
    check(state.lastSample(key)==Double(i)/1000)
}
state.reset()
state.rememberSample(0.4,key:"warm")
for i in 0..<NotebookPlaybackPhaseState.capacity*3 {
    check(state.elapsed("cold-\(i)",now:1)==0)
    check(state.lastSample("warm")==0.4)
    check(state.count<=NotebookPlaybackPhaseState.capacity)
}
check(state.count==NotebookPlaybackPhaseState.capacity)
check(state.elapsed("cold-0",now:10)==0)
check(state.elapsed("warm",now:.nan)==0)
check(state.lastSample("warm")==0.4)
state.reset();check(state.count==0);check(state.lastSample("warm")==nil)
print("PASS \(count) phase continuity and bounded metadata assertions")
