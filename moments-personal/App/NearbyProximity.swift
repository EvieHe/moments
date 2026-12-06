import Foundation
import NearbyInteraction

/// Hysteresis + consecutive real observations; never synthesize a distance.
/// Nil (lost tracking, denied permission, unsupported) falls back immediately.
struct NearbyApproachFilter {
    private(set) var close=false
    private var samples=0
    mutating func observe(_ distance:Float?)->Bool {
        guard let distance,distance.isFinite,distance>=0 else {
            close=false;samples=0;return close
        }
        if close {
            if distance>=0.45 { close=false;samples=0 }
        } else {
            if distance<=0.30 {
                samples += 1
                if samples>=3 { close=true }
            } else { samples=0 }
        }
        return close
    }
}

/// Optional foreground-only UWB feedback. Tokens are exchanged exclusively
/// inside the paired TLS session. Ranging is never an authorization signal.
@MainActor
final class NearbyProximity:NSObject,NISessionDelegate {
    static var supported:Bool { NISession.deviceCapabilities.supportsPreciseDistanceMeasurement }
    private var session:NISession?
    private var filter=NearbyApproachFilter()
    private var onChange:((Bool)->Void)?
    private var peerToken:NIDiscoveryToken?
    private var expiry:Task<Void,Never>?

    func prepare(onChange:@escaping (Bool)->Void)->Data? {
        stop()
        guard Self.supported else { return nil }
        let session=NISession()
        session.delegate=self;session.delegateQueue = .main
        self.session=session;self.onChange=onChange
        guard let token=session.discoveryToken,
              let bytes=try? NSKeyedArchiver.archivedData(withRootObject:token,requiringSecureCoding:true),
              bytes.count<=NearbyWorkFrame.maxControl/2 else { stop();return nil }
        return bytes
    }

    func run(peer bytes:Data?) {
        guard let session,let bytes,!bytes.isEmpty,bytes.count<=NearbyWorkFrame.maxControl/2,
              let token=try? NSKeyedUnarchiver.unarchivedObject(ofClass:NIDiscoveryToken.self,from:bytes)
        else { stop();return }
        peerToken=token
        session.run(NINearbyPeerConfiguration(peerToken:token))
    }

    func stop() {
        expiry?.cancel();expiry=nil
        let old=session;session=nil;old?.invalidate()
        peerToken=nil;filter=NearbyApproachFilter()
        onChange?(false);onChange=nil
    }
    private func sample(_ distance:Float?) {
        let previous=filter.close
        let current=filter.observe(distance)
        if current != previous { onChange?(current) }
        expiry?.cancel()
        if distance != nil {
            expiry=Task { @MainActor [weak self] in
                do { try await Task.sleep(for:.seconds(2)) } catch { return }
                self?.sample(nil)
            }
        }
    }
    nonisolated func session(_ session:NISession,didUpdate nearbyObjects:[NINearbyObject]) {
        // One configured peer. Check its token rather than using any object.
        Task { @MainActor [weak self] in
            guard let self,self.session === session,let token=self.peerToken else { return }
            self.sample(nearbyObjects.first(where:{$0.discoveryToken==token})?.distance)
        }
    }
    nonisolated func session(_ session:NISession,didRemove nearbyObjects:[NINearbyObject],reason:NINearbyObject.RemovalReason) {
        Task { @MainActor [weak self] in
            guard let self,self.session === session else { return }
            self.sample(nil)
        }
    }
    nonisolated func sessionWasSuspended(_ session:NISession) {
        Task { @MainActor [weak self] in
            guard let self,self.session === session else { return }
            self.sample(nil)
        }
    }
    nonisolated func sessionSuspensionEnded(_ session:NISession) {
        Task { @MainActor [weak self] in
            guard let self,self.session === session,let token=self.peerToken else { return }
            session.run(NINearbyPeerConfiguration(peerToken:token))
        }
    }
    nonisolated func session(_ session:NISession,didInvalidateWith error:Error) {
        Task { @MainActor [weak self] in
            guard let self,self.session === session else { return }
            self.stop()
        }
    }
}
