import Foundation
import SwiftUI
import CryptoKit
import MultipeerConnectivity
import Security

struct IncomingGiftItem: Identifiable {
    let id: UUID
    let label: String
    let isRedemption: Bool
}

struct OutgoingGiftItem: Identifiable {
    let id: UUID
    let label: String
}

@MainActor
final class SecureNearbyCoordinator: NSObject, ObservableObject {
    private static let service = "moments-note"

    @Published private(set) var nearbyPeers: [MCPeerID] = []
    @Published private(set) var pendingInvitationName: String?
    @Published private(set) var status: String = "打开连接页面，寻找附近的 TA"
    @Published private(set) var connectedName: String?
    @Published private(set) var comparisonCode: String?
    @Published private(set) var pendingIncoming: [IncomingGiftItem] = []
    @Published private(set) var pendingOutgoing: [OutgoingGiftItem] = []
    @Published private(set) var verifiedSession = false

    var verifiedPeerDeviceID: String? { store?.verifiedPair?.peerDeviceID }
    var trustedPeerFingerprint: String? { store?.verifiedPair?.fingerprint }
    var isPaired: Bool { store?.verifiedPair != nil }

    private weak var store: NotebookStore?
    private var identity: MomentsSigningIdentity?
    private var localHello: PairHello?
    private var remoteHello: PairHello?
    private var transcript: Data?
    private var localConfirmed = false
    private var remoteConfirmed = false

    private var session: MCSession?
    private var advertiser: MCNearbyServiceAdvertiser?
    private var browser: MCNearbyServiceBrowser?
    private var incomingHandler: ((Bool, MCSession?) -> Void)?

    func attach(store: NotebookStore) {
        self.store = store
        // Defer Keychain access until the user deliberately connects or sends.
        // Merely opening local memories must not require credentials or pairing.
        refreshJournals()
    }

    private func ensureIdentity() throws -> MomentsSigningIdentity {
        if let identity { return identity }
        let loaded = try MomentsSigningIdentity()
        identity = loaded
        return loaded
    }

    func start() {
        if session != nil {
            browser?.startBrowsingForPeers()
            advertiser?.startAdvertisingPeer()
            return
        }
        guard session == nil, let store else { return }
        do { _ = try ensureIdentity() }
        catch { status = error.localizedDescription; return }
        let peer = MCPeerID(displayName: "Moments " + String(store.deviceID.prefix(4)))
        let session = MCSession(peer: peer, securityIdentity: nil, encryptionPreference: .required)
        session.delegate = self
        self.session = session

        let adv = MCNearbyServiceAdvertiser(peer: peer, discoveryInfo: nil, serviceType: Self.service)
        adv.delegate = self
        self.advertiser = adv
        adv.startAdvertisingPeer()

        let browser = MCNearbyServiceBrowser(peer: peer, serviceType: Self.service)
        browser.delegate = self
        self.browser = browser
        browser.startBrowsingForPeers()
        status = store.verifiedPair == nil ? "寻找 TA · 需要双方确认身份" : "寻找已绑定的 TA"
        refreshJournals()
    }

    /// Keep an explicitly established foreground session while user opens the Inbox.
    /// Only stop discovery and broadcasting when the pairing sheet closes.
    func pauseDiscovery() {
        browser?.stopBrowsingForPeers()
        advertiser?.stopAdvertisingPeer()
        nearbyPeers = []
    }

    func stop() {
        incomingHandler?(false, nil)
        incomingHandler = nil
        browser?.stopBrowsingForPeers()
        advertiser?.stopAdvertisingPeer()
        session?.disconnect()
        session?.delegate = nil
        advertiser?.delegate = nil
        browser?.delegate = nil
        browser = nil
        advertiser = nil
        session = nil
        localHello = nil
        remoteHello = nil
        transcript = nil
        comparisonCode = nil
        localConfirmed = false
        remoteConfirmed = false
        verifiedSession = false
        pendingInvitationName = nil
        connectedName = nil
        nearbyPeers = []
        refreshJournals()
    }

    func invite(_ peer: MCPeerID) {
        guard let session, session.connectedPeers.isEmpty else { return }
        status = "等待对方接受附近连接"
        browser?.invitePeer(peer, to: session, withContext: nil, timeout: 30)
    }

    func answerInvitation(accept: Bool) {
        let handler = incomingHandler
        incomingHandler = nil
        pendingInvitationName = nil
        status = accept ? "正在连接并核验身份" : "已拒绝连接"
        handler?(accept, accept ? session : nil)
    }

    private func makeHello() throws -> PairHello {
        guard let store else { throw MomentsDomainError.identityRequired }
        let identity = try ensureIdentity()
        var random = Data(count: 32)
        let status = random.withUnsafeMutableBytes { buffer in
            SecRandomCopyBytes(kSecRandomDefault, buffer.count, buffer.baseAddress!)
        }
        guard status == errSecSuccess else { throw MomentsDomainError.identityRequired }
        let challenge = PairHello.Challenge(deviceID: store.deviceID,
                                             nonce: random, publicKey: identity.publicKey)
        let proof = try identity.sign(MomentsWireCodec.encoder.encode(challenge))
        return PairHello(deviceID: store.deviceID, nonce: random,
                         publicKey: identity.publicKey, proof: proof)
    }

    private func connected(to peer: MCPeerID) {
        guard let session, session.connectedPeers.contains(peer) else { return }
        connectedName = peer.displayName
        nearbyPeers = []
        verifiedSession = false
        localConfirmed = false
        remoteConfirmed = false
        transcript = nil
        remoteHello = nil
        comparisonCode = nil
        do {
            let hello = try makeHello()
            localHello = hello
            try send(MomentsWireFrame(kind: "hello", hello: hello), to: peer)
            status = "交换设备公钥，等待身份校验"
        } catch {
            status = error.localizedDescription
            session.disconnect()
        }
    }

    private func acceptHello(_ hello: PairHello, from peer: MCPeerID) throws {
        if localHello == nil {
            let generated = try makeHello()
            localHello = generated
            try send(MomentsWireFrame(kind: "hello", hello: generated), to: peer)
        }
        guard let localHello, let store else { throw MomentsDomainError.identityRequired }
        guard UUID(uuidString: hello.deviceID) != nil,
              hello.deviceID != store.deviceID,
              hello.nonce.count == 32, hello.publicKey != localHello.publicKey,
              MomentsSigningIdentity.verify(hello.proof,
                  for: try MomentsWireCodec.encoder.encode(hello.challenge),
                  using: hello.publicKey) else {
            throw MomentsDomainError.identityRequired
        }
        if let known = store.verifiedPair {
            guard hello.deviceID == known.peerDeviceID,
                  hello.publicKey == known.publicKey,
                  MomentsSigningIdentity.fingerprint(hello.publicKey) == known.fingerprint else {
                status = "连接的设备不是已绑定的 TA；已阻止交换"
                session?.disconnect()
                throw MomentsDomainError.identityRequired
            }
        }
        remoteHello = hello
        let transcript = try MomentsPairSAS.transcript(local: localHello, remote: hello)
        self.transcript = transcript
        comparisonCode = MomentsPairSAS.code(transcript)

        if store.verifiedPair != nil {
            // Proof-of-possession of the already pinned public key allows reconnect.
            confirmPair()
        } else {
            status = "双方核对屏幕上的 6 位号码；一致后分别确认"
        }
    }

    func confirmPair() {
        guard let transcript, let identity, let peer = session?.connectedPeers.first,
              !localConfirmed else { return }
        do {
            localConfirmed = true
            let signature = try identity.sign(transcript)
            try send(MomentsWireFrame(kind: "confirm",
                                      confirmation: PairConfirmation(signature: signature)), to: peer)
            status = "已确认本机身份，等待 TA 同样确认"
            finishPairIfReady()
        } catch {
            localConfirmed = false
            status = error.localizedDescription
        }
    }

    private func acceptPairConfirmation(_ confirmation: PairConfirmation) throws {
        guard let transcript, let remoteHello,
              MomentsSigningIdentity.verify(confirmation.signature, for: transcript,
                                            using: remoteHello.publicKey) else {
            throw MomentsDomainError.identityRequired
        }
        remoteConfirmed = true
        finishPairIfReady()
    }

    private func finishPairIfReady() {
        guard localConfirmed && remoteConfirmed, let remoteHello, let store else { return }
        do {
            if store.verifiedPair == nil {
                let trust = MomentsPairTrust(
                    peerDeviceID: remoteHello.deviceID,
                    fingerprint: MomentsSigningIdentity.fingerprint(remoteHello.publicKey),
                    publicKey: remoteHello.publicKey, epoch: 1, verifiedAt: .now)
                try store.pinVerifiedPeer(trust)
            }
            verifiedSession = true
            comparisonCode = nil
            status = "身份确认成功 · 可以按需交换"
            refreshJournals()
            flushOutgoing()
        } catch {
            status = error.localizedDescription
            session?.disconnect()
        }
    }

    private func send(_ frame: MomentsWireFrame, to peer: MCPeerID) throws {
        guard let session, session.connectedPeers.contains(peer) else {
            throw MomentsDomainError.identityRequired
        }
        let bytes = try MomentsWireCodec.encoder.encode(frame)
        guard bytes.count <= 3_200_000 else { throw MomentsDomainError.outOfRange }
        try session.send(bytes, toPeers: [peer], with: .reliable)
    }

    private func makeEnvelope(_ payload: GiftPayload, opID: UUID = UUID()) throws -> SignedGiftEnvelope {
        guard payload.isWellFormed else { throw MomentsDomainError.invalidState }
        guard let store, let trust = store.verifiedPair else {
            throw MomentsDomainError.identityRequired
        }
        let identity = try ensureIdentity()
        let unsigned = UnsignedGiftEnvelope(
            operationID: opID,
            senderID: store.deviceID,
            recipientID: trust.peerDeviceID,
            senderFingerprint: identity.fingerprint,
            recipientFingerprint: trust.fingerprint,
            pairEpoch: trust.epoch, payload: payload)
        return try SignedGiftEnvelope.make(unsigned, identity: identity)
    }

    private func signedGrant(_ count: Int, opID: UUID) throws -> GiftGrant {
        guard let store, let trust = store.verifiedPair,
              (1...99).contains(count) else { throw MomentsDomainError.outOfRange }
        let identity = try ensureIdentity()
        let grantID = UUID()
        let string = "moments-grant-v1:\(grantID.uuidString):\(store.deviceID):\(trust.peerDeviceID):\(count):\(opID.uuidString)"
        return try GiftGrant(id: grantID, senderID: store.deviceID,
                             receiverID: trust.peerDeviceID, quantity: count,
                             operationID: opID, signature: identity.sign(Data(string.utf8)))
    }

    private func verifyGrant(_ grant: GiftGrant, unsigned: UnsignedGiftEnvelope,
                             publicKey: Data) -> Bool {
        let string = "moments-grant-v1:\(grant.id.uuidString):\(grant.senderID):\(grant.receiverID):\(grant.quantity):\(grant.operationID.uuidString)"
        return grant.operationID == unsigned.operationID &&
            (1...99).contains(grant.quantity) &&
            MomentsSigningIdentity.verify(grant.signature, for: Data(string.utf8), using: publicKey)
    }

    func deliverVoucher(voucherID: UUID, route: VoucherRoute,
                        bundledChanceCount: Int = 0) throws {
        guard let store, let trust = store.verifiedPair,
              let original = store.vouchers.first(where: { $0.id == voucherID }),
              original.issuerID == store.deviceID && original.state == .draft else {
            throw MomentsDomainError.invalidState
        }
        guard (0...99).contains(bundledChanceCount),
              (bundledChanceCount == 0 || route == .pool) else { throw MomentsDomainError.outOfRange }
        let opID = UUID()
        var sent = original
        sent.receiverID = trust.peerDeviceID
        sent.route = route
        sent.state = route == .pool ? .pool : .usable
        sent.deliveryOperationID = opID
        let grant = bundledChanceCount > 0 ? try signedGrant(bundledChanceCount, opID: opID) : nil
        let payload = GiftPayload(kind: grant == nil ? .voucher : .bundle,
                                  voucher: sent, grant: grant)
        let envelope = try makeEnvelope(payload, opID: opID)
        var pending = sent
        pending.state = .sending
        try store.queueOutgoing(envelope, preparing: pending)
        refreshJournals()
        flushOutgoing()
    }

    func grantChances(quantity: Int) throws {
        guard let store, (1...99).contains(quantity) else { throw MomentsDomainError.outOfRange }
        let opID = UUID()
        let grant = try signedGrant(quantity, opID: opID)
        let envelope = try makeEnvelope(GiftPayload(kind: .chances, grant: grant), opID: opID)
        try store.queueOutgoing(envelope)
        refreshJournals()
        flushOutgoing()
    }

    /// A local draw is already committed. This queues the later reconciliation report.
    /// On reconnect, all draws are rescanned to recover crashes between commit and queue.
    func scheduleDrawReceipt(outcome: DrawOutcome) {
        queueDrawReceipt(outcome)
        flushOutgoing()
    }

    private func queueDrawReceipt(_ outcome: DrawOutcome) {
        guard let store else { return }
        do {
            // Accepted outbox records are retained, but excluded from pendingOutbox.
            // Check *all* operation IDs so a reconnect cannot endlessly recreate
            // an already ACKed draw and abort the subsequent flush.
            if try store.hasOutgoingOperation(outcome.drawID) { return }
            let envelope = try makeEnvelope(GiftPayload(kind: .drawResult, draw: outcome),
                                            opID: outcome.drawID)
            try store.queueOutgoing(envelope)
            refreshJournals()
        } catch {
            status = "抽奖结果待下次连接对账：" + error.localizedDescription
        }
    }

    func requestRedemption(voucherID: UUID) throws {
        guard let store, let voucher = store.vouchers.first(where: { $0.id == voucherID }),
              voucher.receiverID == store.deviceID, voucher.state == .usable,
              voucher.issuerID == verifiedPeerDeviceID else {
            throw MomentsDomainError.invalidState
        }
        let id = UUID()
        let payload = GiftPayload(kind: .redeemRequest, voucher: voucher, voucherID: voucherID)
        let envelope = try makeEnvelope(payload, opID: id)
        var pending = voucher
        pending.state = .pendingRedemption
        pending.redemptionOperationID = id
        pending.updatedAt = .now
        try store.queueOutgoing(envelope, preparing: pending)
        refreshJournals()
        flushOutgoing()
    }

    func shareWish(_ wishID: UUID) throws {
        guard let store, let wish = store.wishes.first(where: { $0.id == wishID }),
              wish.ownerID == store.deviceID else { throw MomentsDomainError.notOwner }
        let envelope = try makeEnvelope(GiftPayload(kind: .shareWish, wish: wish))
        try store.queueOutgoing(envelope)
        refreshJournals()
        flushOutgoing()
    }

    func shareMemory(_ memoryID: UUID) throws {
        guard let store, let entry = store.entries.first(where: { $0.id == memoryID }),
              store.canEdit(entry) else { throw MomentsDomainError.notOwner }
        let photos = try store.exportPhotosForExplicitShare(entry)
        let envelope = try makeEnvelope(GiftPayload(kind: .shareMemory, memory: entry, photos: photos))
        try store.queueOutgoing(envelope)
        refreshJournals()
        flushOutgoing()
    }

    func refreshJournals() {
        guard let store else { return }
        do {
            pendingOutgoing = try store.pendingOutbox().map {
                OutgoingGiftItem(id: $0.unsigned.operationID,
                                 label: label(for: $0.unsigned.payload))
            }
            pendingIncoming = try store.pendingInbox().map {
                IncomingGiftItem(id: $0.unsigned.operationID,
                                 label: label(for: $0.unsigned.payload),
                                 isRedemption: $0.unsigned.payload.kind == .redeemRequest)
            }
        } catch {
            status = "交换记录暂时不可读取：" + error.localizedDescription
        }
    }

    private func label(for payload: GiftPayload) -> String {
        switch payload.kind {
        case .voucher: return payload.voucher?.route == .pool ? "一张奖池封套" : "一张礼物券"
        case .chances: return "\(payload.grant?.quantity ?? 0) 次抽奖机会"
        case .bundle: return "奖池封套＋\(payload.grant?.quantity ?? 0) 次机会"
        case .drawResult: return "抽奖结果对账"
        case .redeemRequest: return "TA 请求兑现一张券"
        case .redeemApproval: return "券已确认兑现，等待回执"
        case .redeemAck: return "兑奖最终回执"
        case .shareWish: return "TA 分享的约会心愿"
        case .shareMemory: return "TA 分享的一段回忆"
        }
    }

    private func flushOutgoing() {
        guard verifiedSession, let peer = session?.connectedPeers.first, let store else { return }
        do {
            // Rebuild missing DrawResult outbox operations after a prior crash.
            for draw in try store.localDrawReceipts() { queueDrawReceipt(draw) }
            for envelope in try store.pendingOutbox() {
                try send(MomentsWireFrame(kind: "envelope", envelope: envelope), to: peer)
            }
            if let partner = store.verifiedPair {
                for accepted in try store.acceptedInbox(for: partner.peerDeviceID) {
                    try sendAcknowledgement(accepted, to: peer)
                }
            }
        } catch { status = "交付暂时中断，原操作已保留：" + error.localizedDescription }
    }

    private func handleData(_ bytes: Data, from peer: MCPeerID) {
        guard session?.connectedPeers.contains(peer) == true,
              bytes.count <= 3_200_000 else { return }
        do {
            let frame = try MomentsWireCodec.decoder.decode(MomentsWireFrame.self, from: bytes)
            switch frame.kind {
            case "hello":
                if let hello = frame.hello { try acceptHello(hello, from: peer) }
            case "confirm":
                if let approval = frame.confirmation {
                    try acceptPairConfirmation(approval)
                }
            case "envelope":
                if let envelope = frame.envelope {
                    try handleEnvelope(envelope, peer: peer)
                }
            case "receipt":
                if let receipt = frame.receipt {
                    try handleReceipt(receipt)
                }
            default:
                status = "交换协议版本不兼容，已拒绝未知消息"
            }
        } catch {
            status = "已拒绝未核验或冲突的交换：" + error.localizedDescription
        }
    }

    private func verified(_ envelope: SignedGiftEnvelope, requireSession: Bool = true) -> Bool {
        guard (!requireSession || verifiedSession), let store, let identity,
              let trust = store.verifiedPair else { return false }
        let unsigned = envelope.unsigned
        guard unsigned.protocolVersion == 1,
              unsigned.payload.isWellFormed,
              unsigned.senderID == trust.peerDeviceID,
              unsigned.recipientID == store.deviceID,
              unsigned.senderFingerprint == trust.fingerprint,
              unsigned.recipientFingerprint == identity.fingerprint,
              unsigned.pairEpoch == trust.epoch,
              envelope.verify(using: trust.publicKey) else { return false }
        if let grant = unsigned.payload.grant {
            guard verifyGrant(grant, unsigned: unsigned, publicKey: trust.publicKey) else { return false }
        }
        return true
    }

    private func handleEnvelope(_ envelope: SignedGiftEnvelope, peer: MCPeerID) throws {
        guard let store, verified(envelope) else { throw MomentsDomainError.identityRequired }
        let op = envelope.unsigned
        if let acknowledged = try store.acceptedIncomingHash(op.operationID) {
            guard acknowledged == envelope.payloadHash else { throw MomentsDomainError.duplicateExchange }
            try sendAcknowledgement(envelope, to: peer)
            return
        }
        switch op.payload.kind {
        case .drawResult:
            guard let outcome = op.payload.draw, outcome.drawID == op.operationID else {
                throw MomentsDomainError.invalidState
            }
            try store.recordAuthenticatedDrawReport(outcome, from: op.senderID)
            _ = try store.stageVerifiedIncoming(envelope)
            try store.markIncomingAccepted(op.operationID, hash: envelope.payloadHash)
            try sendAcknowledgement(envelope, to: peer)
        case .redeemApproval:
            _ = try store.applyVerifiedRedemptionApproval(envelope)
            try sendAcknowledgement(envelope, to: peer)
        default:
            _ = try store.stageVerifiedIncoming(envelope)
            refreshJournals()
            status = "有新的交换等待你主动确认"
        }
    }

    private func sendAcknowledgement(_ envelope: SignedGiftEnvelope, to peer: MCPeerID) throws {
        guard let store, let identity else { throw MomentsDomainError.identityRequired }
        let receipt = GiftReceiptProof(
            operationID: envelope.unsigned.operationID,
            payloadHash: envelope.payloadHash,
            senderID: store.deviceID,
            recipientID: envelope.unsigned.senderID,
            status: "accepted")
        let signed = try SignedGiftReceipt.make(receipt, identity: identity)
        try send(MomentsWireFrame(kind: "receipt", receipt: signed), to: peer)
    }

    private func sendAcknowledgementIfConnected(_ envelope: SignedGiftEnvelope) {
        guard verifiedSession, let peer = session?.connectedPeers.first else { return }
        do { try sendAcknowledgement(envelope, to: peer) }
        catch { status = "TA 的回执待下次连接重试：" + error.localizedDescription }
    }

    private func handleReceipt(_ receipt: SignedGiftReceipt) throws {
        guard verifiedSession, let store, let trusted = store.verifiedPair,
              receipt.body.senderID == trusted.peerDeviceID,
              receipt.body.recipientID == store.deviceID,
              receipt.verify(using: trusted.publicKey) else {
            throw MomentsDomainError.identityRequired
        }
        try store.acceptAuthenticatedReceipt(receipt)
        refreshJournals()
        status = "交换已被 TA 确认"
    }

    func acceptIncoming(_ id: UUID) throws {
        _ = try ensureIdentity()
        guard let store,
              let envelope = try store.pendingInbox().first(where: { $0.unsigned.operationID == id }),
              verified(envelope, requireSession: false) else { throw MomentsDomainError.identityRequired }
        let op = envelope.unsigned
        switch op.payload.kind {
        case .voucher, .chances, .bundle:
            _ = try store.applyVerifiedDelivery(opID: id, sender: op.senderID,
                                                payloadHash: envelope.payloadHash,
                                                voucher: op.payload.voucher,
                                                grant: op.payload.grant)
            sendAcknowledgementIfConnected(envelope)
        case .redeemRequest:
            guard let voucherID = op.payload.voucherID,
                  let voucher = store.vouchers.first(where: {
                    $0.id == voucherID && $0.issuerID == store.deviceID &&
                    $0.receiverID == op.senderID && $0.state == .usable &&
                    ($0.route == .direct ||
                     ($0.route == .pool && $0.claimOperationID != nil &&
                      $0.claimOperationID == op.payload.voucher?.claimOperationID))
                  }) else { throw MomentsDomainError.invalidState }
            // Issuer explicitly confirms. The recipient becomes redeemed only
            // after receiving the signed Approval envelope.
            let approvalID = UUID()
            let approval = try makeEnvelope(
                GiftPayload(kind: .redeemApproval, voucherID: voucherID, redemptionRequestID: id), opID: approvalID)
            var updated = voucher
            updated.state = .awaitingReceipt
            updated.redemptionOperationID = approvalID
            updated.updatedAt = .now
            try store.queueOutgoing(approval, preparing: updated,
                                    completingIncoming: (id, envelope.payloadHash))
            sendAcknowledgementIfConnected(envelope)
            flushOutgoing()
        case .shareWish:
            guard let wish = op.payload.wish else { throw MomentsDomainError.invalidWish }
            try store.receiveExplicitSharedWish(wish, from: op.senderID)
            try store.markIncomingAccepted(id, hash: envelope.payloadHash)
            sendAcknowledgementIfConnected(envelope)
        case .shareMemory:
            guard let memory = op.payload.memory else { throw MomentsDomainError.invalidState }
            try store.receiveExplicitSharedMemory(memory, photos: op.payload.photos ?? [:],
                                                  from: op.senderID)
            try store.markIncomingAccepted(id, hash: envelope.payloadHash)
            sendAcknowledgementIfConnected(envelope)
        case .drawResult, .redeemApproval, .redeemAck:
            throw MomentsDomainError.invalidState
        }
        refreshJournals()
    }
}

// MARK: - System nearby callbacks (nonisolated source => main actor)

extension SecureNearbyCoordinator: MCNearbyServiceBrowserDelegate {
    nonisolated func browser(_ browser: MCNearbyServiceBrowser, foundPeer peerID: MCPeerID,
                             withDiscoveryInfo info: [String:String]?) {
        Task { @MainActor in
            guard self.browser === browser else { return }
            if !self.nearbyPeers.contains(peerID) { self.nearbyPeers.append(peerID) }
        }
    }
    nonisolated func browser(_ browser: MCNearbyServiceBrowser, lostPeer peerID: MCPeerID) {
        Task { @MainActor in
            guard self.browser === browser else { return }
            self.nearbyPeers.removeAll { $0 == peerID }
        }
    }
    nonisolated func browser(_ browser: MCNearbyServiceBrowser,
                             didNotStartBrowsingForPeers error: Error) {
        Task { @MainActor in
            guard self.browser === browser else { return }
            self.status = "附近设备搜索失败：" + error.localizedDescription
        }
    }
}

extension SecureNearbyCoordinator: MCNearbyServiceAdvertiserDelegate {
    nonisolated func advertiser(_ advertiser: MCNearbyServiceAdvertiser,
                                didReceiveInvitationFromPeer peerID: MCPeerID,
                                withContext context: Data?,
                                invitationHandler: @escaping (Bool, MCSession?) -> Void) {
        Task { @MainActor in
            guard self.advertiser === advertiser, self.session != nil,
                  self.incomingHandler == nil,
                  self.session?.connectedPeers.isEmpty == true else {
                invitationHandler(false,nil)
                return
            }
            self.incomingHandler = invitationHandler
            self.pendingInvitationName = peerID.displayName
        }
    }
    nonisolated func advertiser(_ advertiser: MCNearbyServiceAdvertiser,
                                didNotStartAdvertisingPeer error: Error) {
        Task { @MainActor in
            guard self.advertiser === advertiser else { return }
            self.status = "设备广播失败：" + error.localizedDescription
        }
    }
}

extension SecureNearbyCoordinator: MCSessionDelegate {
    nonisolated func session(_ session: MCSession, peer peerID: MCPeerID,
                             didChange state: MCSessionState) {
        Task { @MainActor in
            guard self.session === session else { return }
            switch state {
            case .connected: self.connected(to: peerID)
            case .connecting: self.status = "正在连接"
            case .notConnected:
                self.verifiedSession = false
                self.localHello = nil
                self.remoteHello = nil
                self.transcript = nil
                self.localConfirmed = false
                self.remoteConfirmed = false
                self.comparisonCode = nil
                self.connectedName = nil
                self.status = "连接已断开；待交付操作保留在本机"
            @unknown default: break
            }
        }
    }

    nonisolated func session(_ session: MCSession, didReceive data: Data, fromPeer peerID: MCPeerID) {
        Task { @MainActor in
            // A callback from an obsolete MCSession cannot be applied to
            // a newly created session after leaving and reopening the sheet.
            guard self.session === session else { return }
            self.handleData(data, from: peerID)
        }
    }

    nonisolated func session(_ session: MCSession, didReceive stream: InputStream,
                             withName streamName: String, fromPeer peerID: MCPeerID) {
        stream.close()
    }

    nonisolated func session(_ session: MCSession, didStartReceivingResourceWithName resourceName: String,
                             fromPeer peerID: MCPeerID, with progress: Progress) {}

    nonisolated func session(_ session: MCSession,
                             didFinishReceivingResourceWithName resourceName: String,
                             fromPeer peerID: MCPeerID, at localURL: URL?,
                             withError error: Error?) {}
}

struct NearbyPairingView: View {
    @EnvironmentObject private var exchange: SecureNearbyCoordinator
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 25) {
                    Image(systemName: exchange.verifiedSession ? "checkmark.shield" : "iphone.gen3.radiowaves.left.and.right")
                        .font(.system(size: 53, weight: .ultraLight))
                        .foregroundStyle(Paper.accent)
                        .padding(.top, 38)
                        .accessibilityHidden(true)
                    Text(exchange.verifiedSession ? "已经确认是 TA" : "靠近一点")
                        .font(Paper.display(34))
                        .foregroundStyle(Paper.ink)
                    Text(exchange.status)
                        .font(Paper.display(15))
                        .foregroundStyle(Paper.quiet)
                        .multilineTextAlignment(.center)
                    if let code = exchange.comparisonCode {
                        VStack(spacing: 11) {
                            Text(code)
                                .font(Paper.latin(40))
                                .tracking(5)
                                .foregroundStyle(Paper.ink)
                            Text("两台屏幕号码一致时，双方分别点确认")
                                .font(Paper.display(14))
                                .foregroundStyle(Paper.quiet)
                            Button("号码一致 · 确认是 TA") { exchange.confirmPair() }
                                .foregroundStyle(Paper.canvas)
                                .frame(maxWidth: .infinity, minHeight: 49)
                                .background(Paper.accent, in: Capsule())
                        }
                        .padding(20)
                        .background(Paper.canvas, in: RoundedRectangle(cornerRadius: 13))
                    }
                    if !exchange.verifiedSession {
                        VStack(spacing: 9) {
                            ForEach(exchange.nearbyPeers, id: \.self) { peer in
                                Button {
                                    exchange.invite(peer)
                                } label: {
                                    HStack {
                                        Image(systemName: "iphone")
                                        Text(peer.displayName)
                                        Spacer()
                                        Image(systemName: "arrow.up.right")
                                    }
                                    .foregroundStyle(Paper.ink)
                                    .padding(15)
                                    .background(Paper.canvas, in: RoundedRectangle(cornerRadius: 10))
                                }
                            }
                        }
                        .padding(.top, 10)
                    } else {
                        Text("没有自动同步你的整本笔记。只有你主动送出的礼物或明确分享的记录才会传给 TA。")
                            .font(Paper.display(14))
                            .foregroundStyle(Paper.quiet)
                            .multilineTextAlignment(.center)
                    }
                }
                .padding(25)
            }
            .scrollIndicators(.hidden)
            .background(Paper.background)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("完成") { dismiss() }
                        .foregroundStyle(Paper.ink)
                }
            }
            .alert("附近连接请求", isPresented: Binding(
                get: { exchange.pendingInvitationName != nil },
                set: { if !$0 { exchange.answerInvitation(accept: false) } }
            )) {
                Button("连接") { exchange.answerInvitation(accept: true) }
                Button("拒绝", role: .cancel) { exchange.answerInvitation(accept: false) }
            } message: {
                Text(exchange.pendingInvitationName ?? "附近设备")
            }
        }
        .onAppear { exchange.start() }
        .onDisappear { exchange.pauseDiscovery() }
    }
}
