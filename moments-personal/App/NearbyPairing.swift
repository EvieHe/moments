import Foundation
import CryptoKit

/// Candidate bootstrap for an ephemeral nearby session. The public bootstrap
/// carries only commitments and key material, never work names or assets.
/// A fresh instance is required for every attempt. Security review and native
/// network integration are prerequisites to production use.
struct NearbyPairing {
    enum Role: UInt8 { case sender=1, receiver=2
        var other: Role { self == .sender ? .receiver : .sender }
    }
    enum Failure: Error { case wrongState, invalidPeer, mismatch }
    struct Reveal: Codable, Equatable {
        let publicKey: Data
        let nonce: Data
    }
    struct VerifiedKey {
        fileprivate let key: Data
        let identity: Data
        // TLS PSK identity is a printable, NUL-free wire representation of
        // the complete transcript hash. Some TLS implementations pass
        // identity through a C-string interface; binary SHA256 may truncate.
        var tlsIdentity:Data { Self.encodeIdentity(identity) }
        static func encodeIdentity(_ digest:Data)->Data {
            Data(digest.map { String(format:"%02x",$0) }.joined().utf8)
        }
        // Not exposed to UI, logs or Bonjour.
        func withKey<T>(_ use:(Data) throws -> T) rethrows -> T { try use(key) }
    }
    enum State: Equatable { case exchangingCommitments, exchangingReveals, compare, verified, failed }
    let role: Role
    let sessionID: UUID
    private let privateKey=Curve25519.KeyAgreement.PrivateKey()
    private let nonce: Data
    private(set) var state: State = .exchangingCommitments
    private var peerCommitment:Data?
    private var material:VerifiedKey?
    private(set) var comparisonCode:String?

    init(role:Role,sessionID:UUID) {
        self.role=role; self.sessionID=sessionID
        let key=SymmetricKey(size:.bits256)
        nonce=key.withUnsafeBytes { Data($0) }
    }

    private var localReveal: Reveal { Reveal(publicKey:privateKey.publicKey.rawRepresentation,nonce:nonce) }

    private var context:Data { Data(("Moments-nearby-pair-v1:"+sessionID.uuidString.lowercased()).utf8) }

    private func committed(_ reveal:Reveal, role:Role) -> Data {
        var input=context
        input.append(role.rawValue)
        input.append(reveal.publicKey); input.append(reveal.nonce)
        return Data(SHA256.hash(data:input))
    }
    var commitment:Data { committed(localReveal,role:role) }

    /// Both parties must receive a commitment before either opens its own.
    /// Callers send local commitment before processing peer reveal.
    mutating func acceptCommitment(_ peer:Data) throws {
        guard state == .exchangingCommitments else { fail(); throw Failure.wrongState }
        guard peer.count==32,peer != commitment else { fail(); throw Failure.invalidPeer }
        peerCommitment=peer; state = .exchangingReveals
    }

    func reveal() throws -> Reveal {
        guard state == .exchangingReveals else { throw Failure.wrongState }
        return localReveal
    }

    mutating func acceptReveal(_ peer:Reveal) throws {
        guard state == .exchangingReveals,let commitment=peerCommitment else { fail(); throw Failure.wrongState }
        guard peer.publicKey.count==32,peer.nonce.count==32,
              peer.publicKey != localReveal.publicKey,committed(peer,role:role.other)==commitment
        else { fail(); throw Failure.invalidPeer }
        do {
            let sender=role == .sender ? localReveal : peer
            let receiver=role == .receiver ? localReveal : peer
            var transcript=context
            transcript.append(Role.sender.rawValue); transcript.append(sender.publicKey); transcript.append(sender.nonce)
            transcript.append(Role.receiver.rawValue); transcript.append(receiver.publicKey); transcript.append(receiver.nonce)
            let digest=Data(SHA256.hash(data:transcript))
            let remote=try Curve25519.KeyAgreement.PublicKey(rawRepresentation:peer.publicKey)
            let shared=try privateKey.sharedSecretFromKeyAgreement(with:remote)
            let psk=shared.hkdfDerivedSymmetricKey(using:SHA256.self,salt:digest,
                sharedInfo:Data("Moments TLS PSK v1".utf8),outputByteCount:32)
            let sas=shared.hkdfDerivedSymmetricKey(using:SHA256.self,salt:digest,
                sharedInfo:Data("Moments compare v1".utf8),outputByteCount:8)
            let digits=sas.withUnsafeBytes { raw in raw.reduce(UInt64(0)) { ($0 << 8) | UInt64($1) } }
            let code=String(digits % 1_000_000)
            comparisonCode=String(repeating:"0",count:6-code.count)+code
            material=VerifiedKey(key:psk.withUnsafeBytes{Data($0)},identity:digest)
            state = .compare
        } catch { fail(); throw error }
    }

    /// Explicit local user comparison only; does not imply remote consent.
    /// The subsequent authenticated channel must exchange confirmations and a
    /// separate offer/accept before transmitting any package bytes.
    mutating func confirmMatchingCode() throws -> VerifiedKey {
        guard state == .compare,let key=material else { fail(); throw Failure.wrongState }
        state = .verified; material=nil; comparisonCode=nil
        return key
    }

    mutating func reject() { fail() }
    private mutating func fail() {
        state = .failed; material=nil; comparisonCode=nil; peerCommitment=nil
    }
}
