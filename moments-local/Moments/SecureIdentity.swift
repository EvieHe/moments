import Foundation
import CryptoKit
import Security

/// Own P-256 signing key; private bytes never leave ThisDeviceOnly Keychain storage.
final class MomentsSigningIdentity {
    enum KeyError: LocalizedError {
        case keychain(OSStatus), invalidSavedKey
        var errorDescription: String? {
            switch self {
            case .keychain(let status): return "无法访问设备安全身份：\(status)"
            case .invalidSavedKey: return "本机已保存的身份密钥损坏；不能自动创建替代身份冒充旧设备。"
            }
        }
    }

    private static let service = "com.eviehe.moments.signing.v1"
    private let secret: P256.Signing.PrivateKey

    let publicKey: Data
    let fingerprint: String

    init() throws {
        let criteria: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: Self.service,
            kSecAttrAccount as String: "device",
        ]
        var lookup = criteria
        lookup[kSecReturnData as String] = true
        lookup[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(lookup as CFDictionary, &result)
        if status == errSecSuccess {
            guard let bytes = result as? Data,
                  let persisted = try? P256.Signing.PrivateKey(rawRepresentation: bytes) else {
                throw KeyError.invalidSavedKey
            }
            secret = persisted
        } else if status == errSecItemNotFound {
            let created = P256.Signing.PrivateKey()
            var attributes = criteria
            attributes[kSecValueData as String] = created.rawRepresentation
            attributes[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
            let saved = SecItemAdd(attributes as CFDictionary, nil)
            guard saved == errSecSuccess else { throw KeyError.keychain(saved) }
            secret = created
        } else {
            throw KeyError.keychain(status)
        }
        publicKey = secret.publicKey.rawRepresentation
        fingerprint = Self.fingerprint(publicKey)
    }

    #if DEBUG
    /// Test-only identity: exercises signatures without accessing persistent Keychain.
    init(testingKey: P256.Signing.PrivateKey) {
        secret = testingKey
        publicKey = testingKey.publicKey.rawRepresentation
        fingerprint = Self.fingerprint(publicKey)
    }
    #endif

    func sign(_ bytes: Data) throws -> Data {
        try secret.signature(for: bytes).derRepresentation
    }

    static func verify(_ signature: Data, for data: Data, using publicKey: Data) -> Bool {
        guard let publicKey = try? P256.Signing.PublicKey(rawRepresentation: publicKey),
              let signature = try? P256.Signing.ECDSASignature(derRepresentation: signature) else {
            return false
        }
        return publicKey.isValidSignature(signature, for: data)
    }

    static func fingerprint(_ key: Data) -> String {
        SHA256.hash(data: key).map { String(format: "%02x", $0) }.joined()
    }
}

struct MomentsPairTrust: Codable, Equatable {
    var peerDeviceID: String
    var fingerprint: String
    var publicKey: Data
    var epoch: Int
    var verifiedAt: Date
}

struct PairHello: Codable {
    let deviceID: String
    let nonce: Data
    let publicKey: Data
    let proof: Data

    struct Challenge: Codable {
        var version: Int = 1
        var deviceID: String
        var nonce: Data
        var publicKey: Data
    }

    var challenge: Challenge {
        Challenge(deviceID: deviceID, nonce: nonce, publicKey: publicKey)
    }
}

struct PairConfirmation: Codable {
    var signature: Data
}

enum MomentsWireCodec {
    static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }()
    static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()
}

enum MomentsPairSAS {
    /// Both devices obtain the same six-digit code only if they agree on both
    /// signing public keys and fresh nonces. Users must compare the code aloud.
    static func transcript(local: PairHello, remote: PairHello) throws -> Data {
        let arranged = [local,remote].sorted {
            MomentsSigningIdentity.fingerprint($0.publicKey)
                < MomentsSigningIdentity.fingerprint($1.publicKey)
        }
        guard arranged[0].publicKey != arranged[1].publicKey,
              arranged.allSatisfy({ $0.nonce.count == 32 && UUID(uuidString: $0.deviceID) != nil }) else {
            throw MomentsDomainError.identityRequired
        }
        let wire = arranged.map { $0.challenge }
        return Data("moments-pair-verified-v1:".utf8) + (try MomentsWireCodec.encoder.encode(wire))
    }

    static func code(_ transcript: Data) -> String {
        let digest = SHA256.hash(data: transcript)
        let raw = digest.prefix(4).reduce(UInt32(0)) { ($0 << 8) | UInt32($1) }
        return String(format: "%06d", raw % 1_000_000)
    }
}

// MARK: - Signed operation contracts

enum GiftWireKind: String, Codable {
    case voucher, chances, bundle, drawResult, redeemRequest, redeemApproval, redeemAck
    case shareWish, shareMemory
}

struct GiftPayload: Codable {
    var kind: GiftWireKind
    var voucher: MomentVoucher?
    var grant: GiftGrant?
    var draw: DrawOutcome?
    var voucherID: UUID?
    var redemptionRequestID: UUID? // Binds issuer approval to receiver's exact original request.
    var wish: MomentWish?
    var memory: MemoryEntry?
    var photos: [String: Data]?

    /// Exactly one business intent per signed envelope. A malicious or buggy sender
    /// must not smuggle extra vouchers or chance grants under another wire kind.
    var isWellFormed: Bool {
        switch kind {
        case .voucher:
            return voucher != nil && grant == nil && draw == nil && voucherID == nil
                && redemptionRequestID == nil && wish == nil && memory == nil && photos == nil
        case .chances:
            return grant != nil && voucher == nil && draw == nil && voucherID == nil && redemptionRequestID == nil
                && wish == nil && memory == nil && photos == nil
        case .bundle:
            return voucher?.route == .pool && grant != nil && draw == nil
                && voucherID == nil && redemptionRequestID == nil && wish == nil && memory == nil && photos == nil
        case .drawResult:
            return draw != nil && voucher == nil && grant == nil && voucherID == nil && redemptionRequestID == nil
                && wish == nil && memory == nil && photos == nil
        case .redeemRequest:
            return voucher != nil && voucherID == voucher?.id && redemptionRequestID == nil && grant == nil
                && draw == nil && wish == nil && memory == nil && photos == nil
        case .redeemApproval, .redeemAck:
            return voucherID != nil && redemptionRequestID != nil && voucher == nil && grant == nil && draw == nil
                && wish == nil && memory == nil && photos == nil
        case .shareWish:
            return wish != nil && voucher == nil && grant == nil && draw == nil
                && voucherID == nil && redemptionRequestID == nil && memory == nil && photos == nil
        case .shareMemory:
            return memory != nil && voucher == nil && grant == nil && draw == nil
                && voucherID == nil && redemptionRequestID == nil && wish == nil
        }
    }

    init(kind: GiftWireKind, voucher: MomentVoucher? = nil, grant: GiftGrant? = nil,
         draw: DrawOutcome? = nil, voucherID: UUID? = nil,
         redemptionRequestID: UUID? = nil, wish: MomentWish? = nil, memory: MemoryEntry? = nil, photos: [String:Data]? = nil) {
        self.kind = kind
        self.voucher = voucher
        self.grant = grant
        self.draw = draw
        self.voucherID = voucherID
        self.redemptionRequestID = redemptionRequestID
        self.wish = wish
        self.memory = memory
        self.photos = photos
    }
}

struct UnsignedGiftEnvelope: Codable {
    var protocolVersion: Int = 1
    var operationID: UUID
    var senderID: String
    var recipientID: String
    var senderFingerprint: String
    var recipientFingerprint: String
    var pairEpoch: Int
    var payload: GiftPayload
}

struct SignedGiftEnvelope: Codable {
    var unsigned: UnsignedGiftEnvelope
    var signature: Data
    var payloadHash: String

    static func make(_ value: UnsignedGiftEnvelope, identity: MomentsSigningIdentity) throws -> Self {
        let bytes = try MomentsWireCodec.encoder.encode(value)
        return try SignedGiftEnvelope(unsigned: value, signature: identity.sign(bytes),
                                      payloadHash: MomentsSigningIdentity.fingerprint(bytes))
    }

    func verify(using publicKey: Data) -> Bool {
        guard let bytes = try? MomentsWireCodec.encoder.encode(unsigned),
              MomentsSigningIdentity.fingerprint(bytes) == payloadHash else { return false }
        return MomentsSigningIdentity.verify(signature, for: bytes, using: publicKey)
    }
}

struct GiftReceiptProof: Codable {
    var operationID: UUID
    var payloadHash: String
    var senderID: String
    var recipientID: String
    var status: String
}

struct SignedGiftReceipt: Codable {
    var body: GiftReceiptProof
    var signature: Data

    static func make(_ body: GiftReceiptProof, identity: MomentsSigningIdentity) throws -> Self {
        try Self(body: body, signature: identity.sign(MomentsWireCodec.encoder.encode(body)))
    }

    func verify(using key: Data) -> Bool {
        guard let data = try? MomentsWireCodec.encoder.encode(body) else { return false }
        return MomentsSigningIdentity.verify(signature, for: data, using: key)
    }
}

struct MomentsWireFrame: Codable {
    var kind: String
    var hello: PairHello?
    var confirmation: PairConfirmation?
    var envelope: SignedGiftEnvelope?
    var receipt: SignedGiftReceipt?

    init(kind: String, hello: PairHello? = nil, confirmation: PairConfirmation? = nil,
         envelope: SignedGiftEnvelope? = nil, receipt: SignedGiftReceipt? = nil) {
        self.kind = kind; self.hello = hello; self.confirmation = confirmation
        self.envelope = envelope; self.receipt = receipt
    }
}
