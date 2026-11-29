import XCTest
import CryptoKit
@testable import Moments

@MainActor
final class MomentsV7DomainTests: XCTestCase {
    private func root() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent(
            UUID().uuidString, isDirectory: true)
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
}
