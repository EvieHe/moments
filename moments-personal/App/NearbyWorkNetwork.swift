import Foundation
import Network
import Security

/// Network.framework parameter and endpoint foundation only. This adapter is
/// deliberately not started by product UI until bootstrap and consent gates
/// are integrated and validated with two physical iPhones.
enum NearbyWorkNetwork {
    static let serviceType="_moments-share._tcp"

    static func discoveryParameters() -> NWParameters {
        let parameters=NWParameters.tcp
        parameters.includePeerToPeer=true
        return parameters
    }

    static func makeBrowser() -> NWBrowser {
        NWBrowser(for:.bonjour(type:serviceType,domain:nil),using:discoveryParameters())
    }

    static func makeBootstrapListener(sessionID:UUID) throws -> NWListener {
        let listener=try NWListener(using:discoveryParameters())
        listener.service=NWListener.Service(name:sessionID.uuidString.lowercased(),type:serviceType)
        return listener
    }

    /// Ephemeral high-entropy key derived from a compared ECDH transcript.
    /// TLS 1.2 PSK is the older NWConnection API's supported mode. No
    /// short PIN as PSK, no hard-coded secrets, no trust-all verify block.
    /// Cipher negotiation and wrong-key rejection require real native tests
    /// before this candidate is used to transmit personal media.
    static func encryptedParameters(_ key:NearbyPairing.VerifiedKey) -> NWParameters {
        let tls=NWProtocolTLS.Options()
        let options=tls.securityProtocolOptions
        sec_protocol_options_set_min_tls_protocol_version(options,.TLSv12)
        sec_protocol_options_set_max_tls_protocol_version(options,.TLSv12)
        sec_protocol_options_append_tls_ciphersuite(options,
            tls_ciphersuite_t(rawValue:UInt16(TLS_PSK_WITH_AES_128_GCM_SHA256))!)
        let secret=key.withKey { $0.withUnsafeBytes { DispatchData(bytes:$0) } }
        let identity=key.tlsIdentity.withUnsafeBytes { DispatchData(bytes:$0) }
        sec_protocol_options_add_pre_shared_key(options,secret as __DispatchData,identity as __DispatchData)
        let parameters=NWParameters(tls:tls,tcp:NWProtocolTCP.Options())
        parameters.includePeerToPeer=true
        return parameters
    }
}

/// Exact bounded framing for the bootstrap and future encrypted control stream.
/// Package bodies use separately bounded streaming reads, not this frame.
enum NearbyWorkFrame {
    static let maxControl=64*1024
    static func encode(_ payload:Data) throws -> Data {
        guard (1...maxControl).contains(payload.count) else { throw PersonalStorageError.invalid }
        var length=UInt32(payload.count).bigEndian
        var framed=withUnsafeBytes(of:&length){Data($0)}
        framed.append(payload)
        return framed
    }
    static func length(_ header:Data) throws -> Int {
        guard header.count==4 else { throw PersonalStorageError.invalid }
        let n=header.reduce(UInt32(0)){($0 << 8)|UInt32($1)}
        guard (1...UInt32(maxControl)).contains(n) else { throw PersonalStorageError.invalid }
        return Int(n)
    }
}
