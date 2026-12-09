import XCTest
import CryptoKit
@testable import Moments

@MainActor
final class MomentsV7DomainTests: XCTestCase {
    private func root() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent(
            UUID().uuidString, isDirectory: true)
    }

    func testMemoryCoverPreservesMoodAndTextWithoutDestroyingSavedContent() {
        let original = String(repeating: "那天我们一起散步，", count: 18)
        let photo = MemoryEntry(id: UUID(), text: original, date: .now,
                                mood: .loved, photos: ["photo.jpg"],
                                createdAt: .now, updatedAt: .now)
        XCTAssertEqual(MemoryCoverPresentation.excerpt(for: photo), original)
        XCTAssertEqual(MemoryCoverPresentation.moodLabel(for: photo), "♡ 心动")
        XCTAssertTrue(MemoryCoverPresentation.spokenSummary(for: photo).contains("心动"))
        XCTAssertTrue(MemoryCoverPresentation.spokenSummary(for: photo).contains(original))
        let withoutPhoto = MemoryEntry(id: UUID(), text: "  一段纯文字回忆  ",
                                       date: .now, mood: .calm, photos: [],
                                       createdAt: .now, updatedAt: .now)
        XCTAssertEqual(MemoryCoverPresentation.excerpt(for: withoutPhoto),
                       "一段纯文字回忆")
        XCTAssertEqual(MemoryCoverPresentation.moodLabel(for: withoutPhoto), "☾ 平静")
        let photoOnly = MemoryEntry(id: UUID(), text: "   ", date: .now,
                                    mood: nil, photos: ["photo.jpg"],
                                    createdAt: .now, updatedAt: .now)
        XCTAssertEqual(MemoryCoverPresentation.excerpt(for: photoOnly), "")
        XCTAssertNil(MemoryCoverPresentation.moodLabel(for: photoOnly))
        XCTAssertFalse(MemoryCoverPresentation.spokenSummary(for: photoOnly).contains("轻点"))
        XCTAssertFalse(MemoryCoverPresentation.spokenSummary(for: photoOnly).contains("这一刻"))
        XCTAssertTrue(MemoryCoverPresentation.spokenSummary(for: photoOnly).contains("照片"))
    }

    func testTimeHomepageUsesAllHistoricalMemoriesAndTextOnlyCards() {
        let older = MemoryEntry(id: UUID(), text: "很久以前的一次约会",
                                date: .distantPast, mood: nil, photos: [],
                                createdAt: .now, updatedAt: .now)
        let photo = MemoryEntry(id: UUID(), text: "",
                                date: .now, mood: nil, photos: ["old-photo.jpg"],
                                createdAt: .now, updatedAt: .now)
        let blank = MemoryEntry(id: UUID(), text: " \n ",
                                date: .now, mood: nil, photos: [],
                                createdAt: .now, updatedAt: .now)
        let order = [older.id, photo.id, older.id, blank.id]
        let selected = TimeCapsuleSelection.select(from: [photo, older, blank],
                                                     orderedIDs: order)
        XCTAssertEqual(selected.map(\.id), [older.id, photo.id],
                       "Old text-only memories are eligible regardless of the selected calendar month")
        XCTAssertEqual(TimeCapsuleSelection.select(from: [photo, older, blank],
                                                   orderedIDs: order, limit: 1).map(\.id),
                       [older.id])
        XCTAssertEqual(Set(TimeCapsuleSelection.shuffledIDs(from: [photo, older, blank])),
                       Set([photo.id, older.id]))
    }

    func testWishSaveEditAndJournalFulfillmentSurviveRestart() throws {
        let location = root()
        defer { try? FileManager.default.removeItem(at: location) }
        let store = NotebookStore(rootURL: location)
        var wish = MomentWish(ownerID: store.deviceID, title: "一起看日出",
                              city: "深圳", theme: "户外", tags: ["周末"], note: "去海边")
        try store.saveWish(wish)
        XCTAssertEqual(store.wishes.count, 1)
        wish.title = "一起看日出和日落"
        try store.saveWish(wish)
        XCTAssertEqual(store.wishes.count, 1)
        let memoryID = try store.save(text: "终于一起看到了日落", date: .now, mood: .happy,
                                      fulfilling: wish.id)
        XCTAssertEqual(store.wishes.first?.fulfilledMemoryID, memoryID)
        XCTAssertEqual(store.wishes.first?.completed, true)
        XCTAssertEqual(store.pointBalance, 3)

        let again = NotebookStore(rootURL: location)
        XCTAssertEqual(again.wishes.first?.title, "一起看日出和日落")
        XCTAssertEqual(again.wishes.first?.fulfilledMemoryID, memoryID)
        XCTAssertEqual(again.entries.first?.id, memoryID)
    }

    func testDraftCanEditAndDeleteButCannotDeliverTwice() throws {
        let location = root()
        defer { try? FileManager.default.removeItem(at: location) }
        let store = NotebookStore(rootURL: location)
        var draft = MomentVoucher(issuerID: store.deviceID,
                                  title: "一顿早餐", note: "我来做")
        try store.saveVoucherDraft(draft)
        draft.note = "我来准备一顿早餐"
        try store.saveVoucherDraft(draft)
        XCTAssertEqual(store.vouchers.count, 1)
        let receiver = UUID().uuidString
        let op = UUID()
        let prepared = try store.prepareVoucher(draft.id, route: .pool,
                                                receiverID: receiver, operationID: op)
        XCTAssertEqual(prepared.state, .sending)
        XCTAssertThrowsError(try store.saveVoucherDraft(draft))
        try store.confirmVoucherDelivery(draft.id, operationID: op)
        XCTAssertEqual(store.vouchers.first?.state, .pool)
        XCTAssertThrowsError(try store.confirmVoucherDelivery(draft.id, operationID: UUID()))
        XCTAssertThrowsError(try store.deleteVoucherDraft(draft.id))
    }

    private func give(_ store: NotebookStore, from sender: String, count: Int,
                      vouchers: Int, operationID: UUID = UUID()) throws {
        let grant = GiftGrant(id: UUID(), senderID: sender, receiverID: store.deviceID,
                              quantity: count, operationID: operationID,
                              signature: Data([1,2,3])) // trusted transport performs real signature verification
        if vouchers == 0 {
            _ = try store.applyVerifiedDelivery(opID: operationID, sender: sender,
                                                payloadHash: "valid-test-payload",
                                                voucher: nil, grant: grant)
        } else {
            let voucher = MomentVoucher(id: UUID(), issuerID: sender,
                                        receiverID: store.deviceID,
                                        title: "午后电影", note: "一场电影",
                                        route: .pool, state: .pool)
            _ = try store.applyVerifiedDelivery(opID: operationID, sender: sender,
                                                payloadHash: "valid-test-payload",
                                                voucher: voucher, grant: grant)
        }
    }

    func testPoolDrawConsumesOnlyOneOpportunityNeverPersonalPoints() throws {
        let location = root()
        defer { try? FileManager.default.removeItem(at: location) }
        let store = NotebookStore(rootURL: location)
        let sender = UUID().uuidString
        let senderKey = MomentsSigningIdentity(testingKey: P256.Signing.PrivateKey())
        try store.pinVerifiedPeer(.init(peerDeviceID: sender,
                                        fingerprint: senderKey.fingerprint,
                                        publicKey: senderKey.publicKey, epoch: 1,
                                        verifiedAt: .now))
        try give(store, from: sender, count: 2, vouchers: 1)
        XCTAssertEqual(store.availableDrawChances(from: sender), 2)
        XCTAssertEqual(store.vouchers.filter { $0.state == .pool }.count, 1)
        let stableID = UUID()
        let result = try store.drawVoucher(drawID: stableID, from: sender)
        XCTAssertEqual(result.drawID, stableID)
        XCTAssertEqual(store.availableDrawChances(from: sender), 1)
        XCTAssertEqual(store.vouchers.filter { $0.state == .usable }.count, 1)
        XCTAssertEqual(store.vouchers.filter { $0.state == .pool }.count, 0)
        XCTAssertEqual(store.pointBalance, 0)
        let repeated = try store.drawVoucher(drawID: stableID, from: sender)
        XCTAssertEqual(repeated, result)
        XCTAssertEqual(store.availableDrawChances(from: sender), 1)
        XCTAssertThrowsError(try store.drawVoucher(drawID: UUID(), from: sender))
    }

    func testChanceOnlyDoesNotPermitDraw() throws {
        let location = root()
        defer { try? FileManager.default.removeItem(at: location) }
        let store = NotebookStore(rootURL: location)
        let sender = UUID().uuidString
        try give(store, from: sender, count: 1, vouchers: 0)
        XCTAssertEqual(store.availableDrawChances(from: sender), 1)
        XCTAssertThrowsError(try store.drawVoucher(drawID: UUID(), from: sender))
        XCTAssertEqual(store.availableDrawChances(from: sender), 1)
    }

    func testVoucherOnlyCannotBeDrawnWithoutChance() throws {
        let location = root()
        defer { try? FileManager.default.removeItem(at: location) }
        let store = NotebookStore(rootURL: location)
        let sender = UUID().uuidString
        let voucher = MomentVoucher(issuerID: sender, receiverID: store.deviceID,
                                    title: "纪念日", note: "", route: .pool, state: .pool)
        _ = try store.applyVerifiedDelivery(opID: UUID(), sender: sender,
                                            payloadHash: "payload",
                                            voucher: voucher, grant: nil)
        XCTAssertEqual(store.availableDrawChances(from: sender), 0)
        XCTAssertThrowsError(try store.drawVoucher(drawID: UUID(), from: sender))
        XCTAssertEqual(store.vouchers.first?.state, .pool)
    }

    func testDuplicateOperationDoesNotMintMoreChances() throws {
        let location = root()
        defer { try? FileManager.default.removeItem(at: location) }
        let store = NotebookStore(rootURL: location)
        let sender = UUID().uuidString, id = UUID()
        let grant = GiftGrant(id: UUID(), senderID: sender, receiverID: store.deviceID,
                              quantity: 3, operationID: id, signature: Data([1]))
        XCTAssertTrue(try store.applyVerifiedDelivery(
            opID: id, sender: sender, payloadHash: "hashOne", voucher: nil, grant: grant))
        XCTAssertFalse(try store.applyVerifiedDelivery(
            opID: id, sender: sender, payloadHash: "hashOne", voucher: nil, grant: grant))
        XCTAssertThrowsError(try store.applyVerifiedDelivery(
            opID: id, sender: sender, payloadHash: "DIFFERENT", voucher: nil, grant: grant))
        XCTAssertEqual(store.availableDrawChances(from: sender), 3)
    }

    func testBundleRollsBackVoucherWhenGrantConflicts() throws {
        let location = root()
        defer { try? FileManager.default.removeItem(at: location) }
        let store = NotebookStore(rootURL: location)
        let sender = UUID().uuidString
        let grantID = UUID(), firstOp = UUID()
        let firstGrant = GiftGrant(id: grantID, senderID: sender,
                                   receiverID: store.deviceID,
                                   quantity: 1, operationID: firstOp,
                                   signature: Data([1]))
        _ = try store.applyVerifiedDelivery(opID: firstOp, sender: sender,
                                            payloadHash: "first",
                                            voucher: nil, grant: firstGrant)
        let conflictOp = UUID()
        let duplicateGrant = GiftGrant(id: grantID, senderID: sender,
                                       receiverID: store.deviceID,
                                       quantity: 1, operationID: conflictOp,
                                       signature: Data([1]))
        let voucher = MomentVoucher(issuerID: sender, receiverID: store.deviceID,
                                    title: "不能只收到券", note: "",
                                    route: .pool, state: .pool)
        XCTAssertThrowsError(try store.applyVerifiedDelivery(
            opID: conflictOp, sender: sender, payloadHash: "second",
            voucher: voucher, grant: duplicateGrant))
        XCTAssertFalse(store.vouchers.contains(where: { $0.id == voucher.id }))
        XCTAssertEqual(store.availableDrawChances(from: sender), 1)
    }

    func testSharedWishIsReadOnlyAndNotMixedWithOwnList() throws {
        let location = root()
        defer { try? FileManager.default.removeItem(at: location) }
        let store = NotebookStore(rootURL: location)
        let sender = UUID().uuidString
        let key = P256.Signing.PrivateKey().publicKey.rawRepresentation
        try store.pinVerifiedPeer(MomentsPairTrust(
            peerDeviceID: sender,
            fingerprint: MomentsSigningIdentity.fingerprint(key),
            publicKey: key, epoch: 1, verifiedAt: .now))
        let shared = MomentWish(ownerID: sender, title: "TA 想一起去看雪")
        try store.receiveExplicitSharedWish(shared, from: sender)
        XCTAssertTrue(store.wishes.isEmpty)
        XCTAssertEqual(store.sharedWishes.first?.title, shared.title)
        XCTAssertThrowsError(try store.saveWish(shared))
    }

    func testSignedPayloadTamperIsDetected() throws {
        let key = MomentsSigningIdentity(testingKey: P256.Signing.PrivateKey())
        let operation = UnsignedGiftEnvelope(
            operationID: UUID(), senderID: UUID().uuidString,
            recipientID: UUID().uuidString, senderFingerprint: key.fingerprint,
            recipientFingerprint: "partner", pairEpoch: 1,
            payload: GiftPayload(kind: .chances))
        var signed = try SignedGiftEnvelope.make(operation, identity: key)
        XCTAssertTrue(signed.verify(using: key.publicKey))
        signed.unsigned.pairEpoch = 2
        XCTAssertFalse(signed.verify(using: key.publicKey))
    }

    func testPairingSASIsSymmetricAndDetectsChangedNonce() throws {
        let a = MomentsSigningIdentity(testingKey: P256.Signing.PrivateKey())
        let b = MomentsSigningIdentity(testingKey: P256.Signing.PrivateKey())
        let aID = UUID().uuidString, bID = UUID().uuidString
        let aChallenge = PairHello.Challenge(deviceID: aID,
                           nonce: Data(repeating: 1, count: 32), publicKey: a.publicKey)
        let bChallenge = PairHello.Challenge(deviceID: bID,
                           nonce: Data(repeating: 2, count: 32), publicKey: b.publicKey)
        let aHello = PairHello(deviceID: aID, nonce: aChallenge.nonce,
                               publicKey: a.publicKey,
                               proof: try a.sign(MomentsWireCodec.encoder.encode(aChallenge)))
        let bHello = PairHello(deviceID: bID, nonce: bChallenge.nonce,
                               publicKey: b.publicKey,
                               proof: try b.sign(MomentsWireCodec.encoder.encode(bChallenge)))
        let first = try MomentsPairSAS.transcript(local: aHello, remote: bHello)
        let reversed = try MomentsPairSAS.transcript(local: bHello, remote: aHello)
        XCTAssertEqual(first, reversed)
        XCTAssertEqual(MomentsPairSAS.code(first), MomentsPairSAS.code(reversed))
        let changed = PairHello(deviceID: bID, nonce: Data(repeating: 3, count: 32),
                                publicKey: b.publicKey, proof: bHello.proof)
        XCTAssertNotEqual(try MomentsPairSAS.transcript(local: aHello, remote: changed), first)
    }

    /// Real SQLite in two isolated device roots; the transport is simulated, never
    /// a claim of real nearby Bluetooth/Wi-Fi validation.
    func testTwoDeviceSignedGiftAndRedemptionStateConvergence() throws {
        let aRoot = root(), bRoot = root()
        defer {
            try? FileManager.default.removeItem(at: aRoot)
            try? FileManager.default.removeItem(at: bRoot)
        }
        let aStore = NotebookStore(rootURL: aRoot)
        let bStore = NotebookStore(rootURL: bRoot)
        let aKey = MomentsSigningIdentity(testingKey: P256.Signing.PrivateKey())
        let bKey = MomentsSigningIdentity(testingKey: P256.Signing.PrivateKey())
        try aStore.pinVerifiedPeer(.init(peerDeviceID: bStore.deviceID,
                                      fingerprint: bKey.fingerprint,
                                      publicKey: bKey.publicKey, epoch: 1,
                                      verifiedAt: .now))
        try bStore.pinVerifiedPeer(.init(peerDeviceID: aStore.deviceID,
                                      fingerprint: aKey.fingerprint,
                                      publicKey: aKey.publicKey, epoch: 1,
                                      verifiedAt: .now))

        let draft = MomentVoucher(issuerID: aStore.deviceID, title: "一个周末早餐",
                                  note: "我亲自准备")
        try aStore.saveVoucherDraft(draft)
        let deliveryID = UUID()
        var delivered = draft
        delivered.receiverID = bStore.deviceID
        delivered.route = .pool
        delivered.state = .pool
        delivered.deliveryOperationID = deliveryID
        let grantID = UUID()
        let grantProof = "moments-grant-v1:\(grantID.uuidString):\(aStore.deviceID):\(bStore.deviceID):1:\(deliveryID.uuidString)"
        let grant = GiftGrant(id: grantID, senderID: aStore.deviceID,
                              receiverID: bStore.deviceID, quantity: 1,
                              operationID: deliveryID,
                              signature: try aKey.sign(Data(grantProof.utf8)))
        let delivery = try SignedGiftEnvelope.make(
            .init(operationID: deliveryID, senderID: aStore.deviceID,
                  recipientID: bStore.deviceID, senderFingerprint: aKey.fingerprint,
                  recipientFingerprint: bKey.fingerprint, pairEpoch: 1,
                  payload: .init(kind: .bundle, voucher: delivered, grant: grant)),
            identity: aKey)
        XCTAssertTrue(delivery.verify(using: aKey.publicKey))
        XCTAssertTrue(MomentsSigningIdentity.verify(
            grant.signature, for: Data(grantProof.utf8), using: aKey.publicKey))

        var sending = delivered
        sending.state = .sending
        try aStore.queueOutgoing(delivery, preparing: sending)
        XCTAssertEqual(aStore.vouchers.first?.state, .sending)
        XCTAssertTrue(try bStore.stageVerifiedIncoming(delivery))
        XCTAssertEqual(try bStore.pendingInbox().count, 1)
        XCTAssertTrue(try bStore.applyVerifiedDelivery(
            opID: deliveryID, sender: aStore.deviceID,
            payloadHash: delivery.payloadHash, voucher: delivered, grant: grant))
        XCTAssertFalse(try bStore.applyVerifiedDelivery(
            opID: deliveryID, sender: aStore.deviceID,
            payloadHash: delivery.payloadHash, voucher: delivered, grant: grant))
        XCTAssertEqual(bStore.vouchers.first?.state, .pool)
        XCTAssertEqual(bStore.availableDrawChances(from: aStore.deviceID), 1)

        let deliveryAck = try SignedGiftReceipt.make(
            .init(operationID: deliveryID, payloadHash: delivery.payloadHash,
                  senderID: bStore.deviceID, recipientID: aStore.deviceID,
                  status: "accepted"), identity: bKey)
        XCTAssertTrue(deliveryAck.verify(using: bKey.publicKey))
        try aStore.acceptAuthenticatedReceipt(deliveryAck)
        XCTAssertEqual(aStore.vouchers.first?.state, .pool)

        let outcome = try bStore.drawVoucher(drawID: UUID(), from: aStore.deviceID)
        XCTAssertEqual(outcome.voucherID, draft.id)
        XCTAssertEqual(bStore.availableDrawChances(from: aStore.deviceID), 0)
        XCTAssertEqual(bStore.pointBalance, 0)
        let drawReport = try SignedGiftEnvelope.make(
            .init(operationID: outcome.drawID, senderID: bStore.deviceID,
                  recipientID: aStore.deviceID, senderFingerprint: bKey.fingerprint,
                  recipientFingerprint: aKey.fingerprint, pairEpoch: 1,
                  payload: .init(kind: .drawResult, draw: outcome)),
            identity: bKey)
        try bStore.queueOutgoing(drawReport)
        XCTAssertTrue(drawReport.verify(using: bKey.publicKey))
        try aStore.recordAuthenticatedDrawReport(outcome, from: bStore.deviceID)
        XCTAssertEqual(aStore.vouchers.first?.state, .usable)
        XCTAssertEqual(aStore.vouchers.first?.claimOperationID, outcome.drawID)

        let requestID = UUID()
        let usable = try XCTUnwrap(bStore.vouchers.first)
        let request = try SignedGiftEnvelope.make(
            .init(operationID: requestID, senderID: bStore.deviceID,
                  recipientID: aStore.deviceID, senderFingerprint: bKey.fingerprint,
                  recipientFingerprint: aKey.fingerprint, pairEpoch: 1,
                  payload: .init(kind: .redeemRequest, voucher: usable,
                                 voucherID: usable.id)),
            identity: bKey)
        var waiting = usable
        waiting.state = .pendingRedemption
        waiting.redemptionOperationID = requestID
        try bStore.queueOutgoing(request, preparing: waiting)
        XCTAssertEqual(bStore.vouchers.first?.state, .pendingRedemption)
        XCTAssertTrue(try aStore.stageVerifiedIncoming(request))

        let approvalID = UUID()
        let approval = try SignedGiftEnvelope.make(
            .init(operationID: approvalID, senderID: aStore.deviceID,
                  recipientID: bStore.deviceID, senderFingerprint: aKey.fingerprint,
                  recipientFingerprint: bKey.fingerprint, pairEpoch: 1,
                  payload: .init(kind: .redeemApproval, voucherID: draft.id,
                                  redemptionRequestID: requestID)),
            identity: aKey)
        var approved = try XCTUnwrap(aStore.vouchers.first)
        approved.state = .awaitingReceipt
        approved.redemptionOperationID = approvalID
        try aStore.queueOutgoing(approval, preparing: approved,
                                 completingIncoming: (requestID, request.payloadHash))
        XCTAssertEqual(aStore.vouchers.first?.state, .awaitingReceipt)

        // An issuer approval for a different request on this same voucher is invalid.
        let mismatched = try SignedGiftEnvelope.make(
            .init(operationID: UUID(), senderID: aStore.deviceID,
                  recipientID: bStore.deviceID, senderFingerprint: aKey.fingerprint,
                  recipientFingerprint: bKey.fingerprint, pairEpoch: 1,
                  payload: .init(kind: .redeemApproval, voucherID: draft.id,
                                 redemptionRequestID: UUID())),
            identity: aKey)
        XCTAssertThrowsError(try bStore.applyVerifiedRedemptionApproval(mismatched))
        XCTAssertEqual(bStore.vouchers.first?.state, .pendingRedemption)

        XCTAssertTrue(approval.verify(using: aKey.publicKey))
        XCTAssertTrue(try bStore.applyVerifiedRedemptionApproval(approval))
        XCTAssertFalse(try bStore.applyVerifiedRedemptionApproval(approval))
        XCTAssertEqual(bStore.vouchers.first?.state, .redeemed)
        let finalAck = try SignedGiftReceipt.make(
            .init(operationID: approvalID, payloadHash: approval.payloadHash,
                  senderID: bStore.deviceID, recipientID: aStore.deviceID,
                  status: "accepted"), identity: bKey)
        try aStore.acceptAuthenticatedReceipt(finalAck)
        XCTAssertEqual(aStore.vouchers.first?.state, .redeemed)
        XCTAssertEqual(bStore.vouchers.first?.state, .redeemed)
        XCTAssertEqual(aStore.pointBalance, 0)
        XCTAssertEqual(bStore.pointBalance, 0)
    }

    func testIssuerRejectsUnissuedDrawSlotsAndPreventsReplayedClaims() throws {
        let rootURL = root()
        defer { try? FileManager.default.removeItem(at: rootURL) }
        let issuer = NotebookStore(rootURL: rootURL)
        let receiver = UUID().uuidString
        let identity = MomentsSigningIdentity(testingKey: P256.Signing.PrivateKey())
        let operation = UUID(), grantID = UUID(), voucherID = UUID()
        let voucher = MomentVoucher(id:voucherID, issuerID:issuer.deviceID,
                                    receiverID:receiver, title:"同一张券",note:"真实封套",
                                    route:.pool,state:.pool,
                                    deliveryOperationID:operation)
        let grant = GiftGrant(id:grantID,senderID:issuer.deviceID,
                              receiverID:receiver,quantity:1,
                              operationID:operation,signature:Data([1]))
        let remoteKey = P256.Signing.PrivateKey().publicKey.rawRepresentation
        let envelope = try SignedGiftEnvelope.make(
            .init(operationID:operation,senderID:issuer.deviceID,
                  recipientID:receiver,senderFingerprint:identity.fingerprint,
                  recipientFingerprint:MomentsSigningIdentity.fingerprint(remoteKey),pairEpoch:1,
                  payload:.init(kind:.bundle,voucher:voucher,grant:grant)),
            identity:identity)
        let invalid = DrawOutcome(drawID:UUID(),grantID:grantID,
                                  slotIndex:1,voucherID:voucherID)
        var pending = voucher
        pending.state = .sending
        try issuer.pinVerifiedPeer(.init(
            peerDeviceID:receiver,
            fingerprint:MomentsSigningIdentity.fingerprint(remoteKey),
            publicKey:remoteKey,epoch:1,verifiedAt:.now))
        try issuer.queueOutgoing(envelope,preparing:pending)
        XCTAssertThrowsError(try issuer.recordAuthenticatedDrawReport(invalid,from:receiver),
                             "Slot outside issuer's signed grant must be rejected")
        let outcome = DrawOutcome(drawID:UUID(),grantID:grantID,
                                  slotIndex:0,voucherID:voucherID)
        try issuer.recordAuthenticatedDrawReport(outcome,from:receiver)
        XCTAssertEqual(issuer.vouchers.first?.claimOperationID,outcome.drawID)
        XCTAssertEqual(issuer.vouchers.first?.state,.usable)
        try issuer.recordAuthenticatedDrawReport(outcome,from:receiver) // exact replay
        let replay = DrawOutcome(drawID:UUID(),grantID:grantID,
                                 slotIndex:0,voucherID:voucherID)
        XCTAssertThrowsError(try issuer.recordAuthenticatedDrawReport(replay,from:receiver))
    }

}
