import Foundation
import XCTest
@testable import MomentsM2Transaction

final class M2TransactionsTests: XCTestCase {
    private func wallets() -> (ProofWallet, ProofWallet) {
        (ProofWallet(ownerID: "A"), ProofWallet(ownerID: "B"))
    }

    func testCreateSaveDirectDeliveryAndIdempotentRedemption() throws {
        var (a, b) = wallets()
        let id = a.createVoucher("早餐")
        XCTAssertEqual(a.vouchers[id]?.stage, .draft)
        let operation = UUID()
        let offer = try a.prepareDelivery(id, to: "B", via: .direct, operation: operation)
        XCTAssertEqual(a.vouchers[id]?.stage, .pendingDelivery)
        let receipt = try b.receive(offer)
        XCTAssertEqual(try b.receive(offer), receipt)
        XCTAssertEqual(b.vouchers.count, 1)
        try a.acknowledge(receipt)
        try a.acknowledge(receipt)
        XCTAssertEqual(a.vouchers[id]?.stage, .usable)
        XCTAssertThrowsError(try a.prepareDelivery(id, to: "B", via: .pool, operation: UUID()))
        let redemption = try b.requestRedemption(id, operation: UUID())
        let approved = try a.approve(redemption)
        XCTAssertEqual(try a.approve(redemption), approved)
        XCTAssertEqual(b.vouchers[id]?.stage, .pendingRedemption)
        try b.confirm(approved)
        try b.confirm(approved)
        XCTAssertEqual(b.vouchers[id]?.stage, .redeemed)
        XCTAssertThrowsError(try b.requestRedemption(id, operation: UUID()))
    }

    func testLostDeliveryReceiptRetryDoesNotDuplicate() throws {
        var (a, b) = wallets()
        let id = a.createVoucher("散步")
        let op = UUID()
        let offer = try a.prepareDelivery(id, to: "B", via: .pool, operation: op)
        _ = try b.receive(offer) // The receipt is lost after the recipient saved the voucher.
        XCTAssertEqual(a.vouchers[id]?.stage, .pendingDelivery)
        XCTAssertThrowsError(try a.prepareDelivery(id, to: "B", via: .direct, operation: UUID()))
        XCTAssertEqual(try a.prepareDelivery(id, to: "B", via: .pool, operation: op), offer)
        try a.acknowledge(b.receive(offer))
        XCTAssertEqual(b.vouchers.count, 1)
        XCTAssertEqual(a.vouchers[id]?.stage, .inPool)
    }

    func testOfflineDrawConsumes15OnceAndSynchronizesClaim() throws {
        var (a, b) = wallets()
        for n in 1...2 {
            let day = String(format: "2026-11-%02d", n)
            try b.checkIn(day: day)
            try b.recordFirstToday(day: day)
        }
        XCTAssertEqual(b.balance, 16)
        let id = a.createVoucher("电影选择")
        try a.acknowledge(b.receive(a.prepareDelivery(id, to: "B", via: .pool, operation: UUID())))
        let draw = UUID()
        XCTAssertEqual(try b.draw(operation: draw), id)
        XCTAssertEqual(try b.draw(operation: draw), id)
        XCTAssertEqual(b.balance, 1)
        XCTAssertEqual(b.vouchers[id]?.stage, .usable)
        XCTAssertThrowsError(try b.draw(operation: UUID()))
        try a.synchronizeClaim(b.claimNotice(id))
        try a.synchronizeClaim(b.claimNotice(id))
        XCTAssertEqual(a.vouchers[id]?.stage, .usable)
        let req = try b.requestRedemption(id, operation: UUID())
        try b.confirm(a.approve(req))
        XCTAssertEqual(a.vouchers[id]?.stage, .redeemed)
        XCTAssertEqual(b.vouchers[id]?.stage, .redeemed)
    }

    func testRedeemPoolTicketBeforeIssuerGetsClaimUpdate() throws {
        var (a, b) = wallets()
        for n in 1...3 {
            let day = String(format: "2026-11-%02d", n)
            try b.checkIn(day: day)
            try b.recordFirstToday(day: day)
        }
        let id = a.createVoucher("咖啡")
        try a.acknowledge(b.receive(a.prepareDelivery(id, to: "B", via: .pool, operation: UUID())))
        _ = try b.draw(operation: UUID())
        let req = try b.requestRedemption(id, operation: UUID())
        XCTAssertEqual(a.vouchers[id]?.stage, .inPool)
        try b.confirm(a.approve(req))
        XCTAssertEqual(a.vouchers[id]?.stage, .redeemed)
        XCTAssertEqual(b.vouchers[id]?.stage, .redeemed)
    }

    func testInsufficientFundsEmptyPoolAndWrongPeerNeverConsume() throws {
        var (a, b) = wallets()
        try b.checkIn(day: "2026-11-01")
        XCTAssertThrowsError(try b.draw(operation: UUID())) {
            XCTAssertEqual($0 as? ProofError, .insufficientPoints)
        }
        try b.recordFirstToday(day: "2026-11-01")
        try b.checkIn(day: "2026-11-02")
        try b.recordFirstToday(day: "2026-11-02")
        let before = b.balance
        XCTAssertThrowsError(try b.draw(operation: UUID())) {
            XCTAssertEqual($0 as? ProofError, .emptyPool)
        }
        XCTAssertEqual(b.balance, before)
        let id = a.createVoucher("散步")
        XCTAssertThrowsError(try b.receive(a.prepareDelivery(id, to: "C", via: .direct, operation: UUID()))) {
            XCTAssertEqual($0 as? ProofError, .wrongRecipient)
        }
    }

    func testSevenDayProgressionBreakAndDailyIdempotency() throws {
        var (_, b) = wallets()
        let base = ISO8601DateFormatter().date(from: "2026-10-01T00:00:00Z")!
        let formatter = DateFormatter()
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyy-MM-dd"
        for index in 0..<36 {
            let date = Calendar(identifier: .gregorian).date(byAdding: .day, value: index, to: base)!
            let day = formatter.string(from: date)
            XCTAssertEqual(try b.checkIn(day: day), 5 + min(5, index / 7))
            XCTAssertEqual(try b.checkIn(day: day), 0)
        }
        XCTAssertEqual(try b.checkIn(day: "2026-11-08"), 5)
        XCTAssertEqual(try b.recordFirstToday(day: "2026-11-08"), 3)
        XCTAssertEqual(try b.recordFirstToday(day: "2026-11-08"), 0)
        XCTAssertThrowsError(try b.checkIn(day: "2026-11-07")) // Missed date before Nov 8
        XCTAssertThrowsError(try b.checkIn(day: "2026-02-31"))
    }

    func testOfflineDrawPersistsDebitAndVoucherTogetherAcrossRestart() throws {
        var a = ProofWallet(ownerID: "A")
        let id = a.createVoucher("一顿下午茶")
        let offer = try a.prepareDelivery(id, to: "B", via: .pool, operation: UUID())
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = AtomicProofStore(url: dir.appendingPathComponent("wallet.json"))
        try store.initialize(owner: "B")
        try store.transact { b in
            _ = try b.checkIn(day: "2026-11-01")
            _ = try b.recordFirstToday(day: "2026-11-01")
            _ = try b.checkIn(day: "2026-11-02")
            _ = try b.recordFirstToday(day: "2026-11-02")
            _ = try b.receive(offer)
        }
        let operation = UUID()
        XCTAssertEqual(try store.transact { wallet in try wallet.draw(operation: operation) }, id)
        let reopened = try store.load()
        XCTAssertEqual(reopened.balance, 1)
        XCTAssertEqual(reopened.vouchers[id]?.stage, .usable)
        XCTAssertEqual(reopened.vouchers[id]?.claimID, operation)
        XCTAssertEqual(try store.transact { wallet in try wallet.draw(operation: operation) }, id)
        XCTAssertEqual(try store.load(), reopened)
        XCTAssertThrowsError(try store.transact { (wallet: inout ProofWallet) -> Void in
            _ = try wallet.requestRedemption(id, operation: UUID())
            throw ProofError.invalidState
        })
        XCTAssertEqual(try store.load(), reopened)
    }

    func testAtomicPersistenceNeverPartiallyCommitsFailedTransaction() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = AtomicProofStore(url: dir.appendingPathComponent("wallet.json"))
        try store.initialize(owner: "B")
        try store.transact { wallet in
            _ = try wallet.checkIn(day: "2026-11-01")
            _ = try wallet.recordFirstToday(day: "2026-11-01")
        }
        let before = try store.load()
        XCTAssertEqual(before.balance, 8)
        XCTAssertThrowsError(try store.transact { (wallet: inout ProofWallet) -> Int in
            _ = try wallet.checkIn(day: "2026-11-02")
            throw ProofError.invalidState
        })
        XCTAssertEqual(try store.load(), before)
        XCTAssertEqual(try store.transact { wallet in try wallet.checkIn(day: "2026-11-02") }, 5)
        XCTAssertEqual(try store.load().balance, 13)
    }
}
