import XCTest
import CryptoKit
@testable import Moments

/// M5 business-layer tests: two local SQLite stores stand in for the two iPhones.
/// They exercise signed envelopes and the same stores as production, not radio transport.
@MainActor
final class M5GiftFlowTests: XCTestCase {
    private func temporaryDirectory() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent(
            "moments-gifts-\(UUID().uuidString)", isDirectory: true)
    }

    private func pair(_ a: NotebookStore, _ b: NotebookStore,
                      _ aKey: MomentsSigningIdentity,
                      _ bKey: MomentsSigningIdentity) throws {
        try a.pinVerifiedPeer(MomentsPairTrust(
            peerDeviceID: b.deviceID, fingerprint: bKey.fingerprint,
            publicKey: bKey.publicKey, epoch: 1, verifiedAt: .now))
        try b.pinVerifiedPeer(MomentsPairTrust(
            peerDeviceID: a.deviceID, fingerprint: aKey.fingerprint,
            publicKey: aKey.publicKey, epoch: 1, verifiedAt: .now))
    }

    private func signed(_ kind: GiftWireKind, sender: NotebookStore,
                        receiver: NotebookStore, senderKey: MomentsSigningIdentity,
                        receiverKey: MomentsSigningIdentity, operationID: UUID,
                        voucher: MomentVoucher? = nil, grant: GiftGrant? = nil,
                        voucherID: UUID? = nil, requestID: UUID? = nil) throws -> SignedGiftEnvelope {
        let payload = GiftPayload(kind: kind, voucher: voucher, grant: grant,
                                  voucherID: voucherID, redemptionRequestID: requestID)
        XCTAssertTrue(payload.isWellFormed, "The test must construct a real protocol envelope")
        let unsigned = UnsignedGiftEnvelope(
            operationID: operationID, senderID: sender.deviceID,
            recipientID: receiver.deviceID,
            senderFingerprint: senderKey.fingerprint,
            recipientFingerprint: receiverKey.fingerprint,
            pairEpoch: 1, payload: payload)
        return try SignedGiftEnvelope.make(unsigned, identity: senderKey)
    }

    private func grant(sender: NotebookStore, receiver: NotebookStore,
                       identity: MomentsSigningIdentity, quantity: Int,
                       operationID: UUID) throws -> GiftGrant {
        let grantID = UUID()
        let evidence = "moments-grant-v1:\(grantID.uuidString):\(sender.deviceID):\(receiver.deviceID):\(quantity):\(operationID.uuidString)"
        return GiftGrant(id: grantID, senderID: sender.deviceID,
                         receiverID: receiver.deviceID, quantity: quantity,
                         operationID: operationID,
                         signature: try identity.sign(Data(evidence.utf8)))
    }

    func testWellFormedWireKindsDoNotAllowHiddenVoucherOrGrant() throws {
        let voucher = MomentVoucher(issuerID: UUID().uuidString,
                                    title: "早餐", note: "周末准备早餐",
                                    route: .pool, state: .pool)
        let g = GiftGrant(id: UUID(), senderID: UUID().uuidString,
                          receiverID: UUID().uuidString, quantity: 1,
                          operationID: UUID(), signature: Data([1, 2]))
        XCTAssertTrue(GiftPayload(kind: .voucher, voucher: voucher).isWellFormed)
        XCTAssertTrue(GiftPayload(kind: .chances, grant: g).isWellFormed)
        XCTAssertTrue(GiftPayload(kind: .bundle, voucher: voucher, grant: g).isWellFormed)
        XCTAssertFalse(GiftPayload(kind: .voucher, voucher: voucher, grant: g).isWellFormed,
                       "An extra chance cannot be hidden under a voucher transfer")
        XCTAssertFalse(GiftPayload(kind: .chances, voucher: voucher, grant: g).isWellFormed)
        XCTAssertFalse(GiftPayload(kind: .bundle, voucher: voucher).isWellFormed)
        XCTAssertFalse(GiftPayload(kind: .redeemApproval, voucherID: nil).isWellFormed)
        var direct = voucher
        direct.route = .direct
        XCTAssertFalse(GiftPayload(kind: .bundle, voucher: direct, grant: g).isWellFormed,
                       "Gifted chances can only be bundled with the pool delivery")
    }

    func testGiftedChanceAndPoolVoucherHaveIndependentBalancesAndFullRedemption() throws {
        let rootA = temporaryDirectory(), rootB = temporaryDirectory()
        defer {
            try? FileManager.default.removeItem(at: rootA)
            try? FileManager.default.removeItem(at: rootB)
        }
        let a = NotebookStore(rootURL: rootA)
        let b = NotebookStore(rootURL: rootB)
        let aKey = MomentsSigningIdentity(testingKey: P256.Signing.PrivateKey())
        let bKey = MomentsSigningIdentity(testingKey: P256.Signing.PrivateKey())
        try pair(a, b, aKey, bKey)

        let draft = MomentVoucher(issuerID: a.deviceID,
                                  title: "一起看电影", note: "下周末由我安排")
        try a.saveVoucherDraft(draft)
        XCTAssertTrue(b.vouchers.isEmpty, "Creating a voucher must not deliver it")

        let opID = UUID()
        let opportunity = try grant(sender: a, receiver: b, identity: aKey,
                                    quantity: 2, operationID: opID)
        var issued = draft
        issued.receiverID = b.deviceID
        issued.route = .pool
        issued.state = .pool
        issued.deliveryOperationID = opID
        let envelope = try signed(.bundle, sender: a, receiver: b, senderKey: aKey,
                                  receiverKey: bKey, operationID: opID,
                                  voucher: issued, grant: opportunity)
        XCTAssertTrue(envelope.verify(using: aKey.publicKey))
        XCTAssertFalse(envelope.verify(using: bKey.publicKey))

        var pending = issued
        pending.state = .sending
        try a.queueOutgoing(envelope, preparing: pending)
        XCTAssertEqual(a.vouchers.first?.state, .sending)
        XCTAssertTrue(try b.stageVerifiedIncoming(envelope))
        XCTAssertEqual(try b.pendingInbox().count, 1)

        let stored = try b.applyVerifiedDelivery(opID: opID, sender: a.deviceID,
                          payloadHash: envelope.payloadHash, voucher: issued,
                          grant: opportunity)
        XCTAssertTrue(stored)
        XCTAssertEqual(b.vouchers.first?.state, .pool)
        XCTAssertEqual(b.availableDrawChances(from: a.deviceID), 2)
        XCTAssertEqual(b.pointBalance, 0)
        XCTAssertFalse(try b.applyVerifiedDelivery(opID: opID, sender: a.deviceID,
                          payloadHash: envelope.payloadHash, voucher: issued,
                          grant: opportunity), "Retry must not deliver twice")
        XCTAssertEqual(b.availableDrawChances(from: a.deviceID), 2)

        let ack = try SignedGiftReceipt.make(
            GiftReceiptProof(operationID: opID,
                             payloadHash: envelope.payloadHash,
                             senderID: b.deviceID, recipientID: a.deviceID,
                             status: "accepted"), identity: bKey)
        XCTAssertTrue(ack.verify(using: bKey.publicKey))
        try a.acceptAuthenticatedReceipt(ack)
        XCTAssertEqual(a.vouchers.first?.state, .pool)

        let drawID = UUID()
        let won = try b.drawVoucher(drawID: drawID, from: a.deviceID)
        XCTAssertEqual(won.voucherID, draft.id)
        XCTAssertEqual(b.availableDrawChances(from: a.deviceID), 1)
        XCTAssertEqual(b.vouchers.first?.state, .usable)
        XCTAssertEqual(b.pointBalance, 0, "Drawing never spends personal points")
        XCTAssertEqual(try b.drawVoucher(drawID: drawID, from: a.deviceID), won,
                       "A repeated draw ID returns the same voucher without spending again")
        XCTAssertEqual(b.availableDrawChances(from: a.deviceID), 1)
        XCTAssertThrowsError(try b.drawVoucher(drawID: UUID(), from: a.deviceID),
                             "An empty pool cannot consume the remaining chance")

        // ACKed draw reports remain present in the complete outbox journal
        // but must not be queued again during reconnect recovery.
        let drawUnsigned = UnsignedGiftEnvelope(
            operationID: won.drawID, senderID: b.deviceID, recipientID: a.deviceID,
            senderFingerprint: bKey.fingerprint, recipientFingerprint: aKey.fingerprint,
            pairEpoch: 1, payload: GiftPayload(kind: .drawResult, draw: won))
        let drawEnvelope = try SignedGiftEnvelope.make(drawUnsigned, identity: bKey)
        try b.queueOutgoing(drawEnvelope)
        XCTAssertTrue(try b.hasOutgoingOperation(won.drawID))
        XCTAssertTrue(try b.pendingOutbox().contains {
            $0.unsigned.operationID == won.drawID
        })
        let drawAck = try SignedGiftReceipt.make(
            GiftReceiptProof(operationID: won.drawID, payloadHash: drawEnvelope.payloadHash,
                             senderID: a.deviceID, recipientID: b.deviceID,
                             status: "accepted"), identity: aKey)
        try b.acceptAuthenticatedReceipt(drawAck)
        XCTAssertTrue(try b.hasOutgoingOperation(won.drawID))
        XCTAssertFalse(try b.pendingOutbox().contains {
            $0.unsigned.operationID == won.drawID
        }, "Accepted draw must not appear among pending retries")
        XCTAssertThrowsError(try b.queueOutgoing(drawEnvelope),
                             "The same operation ID cannot be requeued after ACK")

        try a.recordAuthenticatedDrawReport(won, from: b.deviceID)
        XCTAssertEqual(a.vouchers.first?.state, .usable)
        try a.recordAuthenticatedDrawReport(won, from: b.deviceID)
        XCTAssertEqual(a.vouchers.first?.claimOperationID, drawID)

        // Receiver requests redemption; issuer confirms the same voucher.
        let redemptionID = UUID()
        let recipientCopy = try XCTUnwrap(b.vouchers.first)
        let request = try signed(.redeemRequest, sender: b, receiver: a,
                                 senderKey: bKey, receiverKey: aKey,
                                 operationID: redemptionID, voucher: recipientCopy,
                                 voucherID: draft.id)
        var pendingRedemption = recipientCopy
        pendingRedemption.state = .pendingRedemption
        pendingRedemption.redemptionOperationID = redemptionID
        try b.queueOutgoing(request, preparing: pendingRedemption)
        XCTAssertTrue(try a.stageVerifiedIncoming(request))
        XCTAssertEqual(a.vouchers.first?.state, .usable,
                       "A request alone must not redeem an issuer's voucher")

        // A signed issuer approval for a *different* request on the same coupon
        // must never consume this recipient's pending redemption.
        let mismatched = try signed(.redeemApproval, sender: a, receiver: b,
                                    senderKey: aKey, receiverKey: bKey,
                                    operationID: UUID(), voucherID: draft.id,
                                    requestID: UUID())
        XCTAssertThrowsError(try b.applyVerifiedRedemptionApproval(mismatched))
        XCTAssertEqual(b.vouchers.first?.state, .pendingRedemption)

        let approvalID = UUID()
        let approval = try signed(.redeemApproval, sender: a, receiver: b,
                                  senderKey: aKey, receiverKey: bKey,
                                  operationID: approvalID, voucherID: draft.id,
                                  requestID: redemptionID)
        var approving = try XCTUnwrap(a.vouchers.first)
        approving.state = .awaitingReceipt
        approving.redemptionOperationID = approvalID
        try a.queueOutgoing(approval, preparing: approving,
                            completingIncoming: (redemptionID, request.payloadHash))
        XCTAssertEqual(a.vouchers.first?.state, .awaitingReceipt)
        XCTAssertTrue(try b.applyVerifiedRedemptionApproval(approval))
        XCTAssertEqual(b.vouchers.first?.state, .redeemed)
        XCTAssertFalse(try b.applyVerifiedRedemptionApproval(approval),
                       "A repeated approval must not create a second redemption")
        XCTAssertEqual(a.vouchers.first?.state, .awaitingReceipt,
                       "Issuer cannot claim two-way completion before recipient ACK")

        let finalACK = try SignedGiftReceipt.make(
            GiftReceiptProof(operationID: approvalID,
                             payloadHash: approval.payloadHash,
                             senderID: b.deviceID, recipientID: a.deviceID,
                             status: "accepted"), identity: bKey)
        try a.acceptAuthenticatedReceipt(finalACK)
        XCTAssertEqual(a.vouchers.first?.state, .redeemed)

        let reopenedB = NotebookStore(rootURL: rootB)
        XCTAssertEqual(reopenedB.availableDrawChances(from: a.deviceID), 1)
        XCTAssertEqual(reopenedB.vouchers.first?.state, .redeemed)
        XCTAssertEqual(reopenedB.pointBalance, 0)
    }

    func testWithoutVerifiedPartnerEvenReceivedChanceCannotBeDrawn() throws {
        let root = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let b = NotebookStore(rootURL: root)
        let aID = UUID().uuidString
        let opID = UUID()
        let voucher = MomentVoucher(issuerID: aID, receiverID: b.deviceID,
                                    title: "约会惊喜", note: "一起散步",
                                    route: .pool, state: .pool)
        let signedButTestOnly = GiftGrant(id: UUID(), senderID: aID,
                          receiverID: b.deviceID, quantity: 1,
                          operationID: opID, signature: Data([1, 2]))
        _ = try b.applyVerifiedDelivery(opID: opID, sender: aID, payloadHash: "test",
                                         voucher: voucher, grant: signedButTestOnly)
        XCTAssertEqual(b.availableDrawChances(from: aID), 1)
        XCTAssertThrowsError(try b.drawVoucher(drawID: UUID(), from: aID),
                             "Local repository must require a verified partner before spending")
        XCTAssertEqual(b.availableDrawChances(from: aID), 1)
        XCTAssertEqual(b.vouchers.first?.state, .pool)
    }

    func testConflictingBatchNeverPartiallyGrantsChances() throws {
        let root = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let b = NotebookStore(rootURL: root)
        let sender = UUID().uuidString
        let firstID = UUID()
        let coupon = MomentVoucher(issuerID: sender, receiverID: b.deviceID,
                                  title: "午餐", note: "未来见面再用",
                                  route: .pool, state: .pool)
        let first = GiftGrant(id: UUID(), senderID: sender,
                              receiverID: b.deviceID, quantity: 1,
                              operationID: firstID, signature: Data([1]))
        _ = try b.applyVerifiedDelivery(opID: firstID, sender: sender, payloadHash: "batch-1",
                                         voucher: coupon, grant: first)
        let otherID = UUID()
        let second = GiftGrant(id: UUID(), senderID: sender,
                               receiverID: b.deviceID, quantity: 5,
                               operationID: otherID, signature: Data([2]))
        XCTAssertThrowsError(try b.applyVerifiedDelivery(opID: otherID, sender: sender,
                payloadHash: "batch-2", voucher: coupon, grant: second))
        XCTAssertEqual(b.vouchers.count, 1)
        XCTAssertEqual(b.availableDrawChances(from: sender), 1)
        XCTAssertEqual(try b.pendingInbox().count, 0)
    }
}
