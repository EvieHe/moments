import Foundation

// Isolated M2 transaction proof. Deliberately excludes radio, UI and cryptographic identity.
enum ProofError: Error, Equatable {
    case invalidState, wrongRecipient, insufficientPoints, emptyPool, invalidReceipt
}
enum VoucherRoute: String, Codable { case direct, pool }
enum VoucherStage: String, Codable { case draft, pendingDelivery, inPool, usable, pendingRedemption, redeemed }

struct ProofVoucher: Codable, Equatable {
    let id: UUID
    let issuerID: String
    let title: String
    var recipientID: String?
    var route: VoucherRoute?
    var stage: VoucherStage = .draft
    var deliveryID: UUID?
    var claimID: UUID?
    var redemptionID: UUID?
}
struct DeliveryOffer: Codable, Equatable {
    let operationID: UUID
    let senderID: String
    let recipientID: String
    let route: VoucherRoute
    let voucher: ProofVoucher
}
struct DeliveryReceipt: Codable, Equatable {
    let operationID: UUID
    let voucherID: UUID
    let recipientID: String
}
struct ClaimNotice: Codable, Equatable {
    let voucherID: UUID
    let claimID: UUID
    let recipientID: String
}
struct RedemptionRequest: Codable, Equatable {
    let operationID: UUID
    let voucherID: UUID
    let recipientID: String
    let claimID: UUID?
}
struct RedemptionReceipt: Codable, Equatable {
    let operationID: UUID
    let voucherID: UUID
    let issuerID: String
}
struct PointEvent: Codable, Equatable {
    let key: String
    let amount: Int
}

struct ProofWallet: Codable, Equatable {
    let ownerID: String
    private(set) var vouchers: [UUID: ProofVoucher] = [:]
    private(set) var points: [PointEvent] = []
    var balance: Int { points.reduce(0) { $0 + $1.amount } }

    @discardableResult
    mutating func createVoucher(_ title: String) -> UUID {
        let id = UUID()
        vouchers[id] = ProofVoucher(id: id, issuerID: ownerID, title: title)
        return id
    }

    mutating func prepareDelivery(_ id: UUID, to recipient: String, via route: VoucherRoute,
                                  operation: UUID) throws -> DeliveryOffer {
        guard recipient != ownerID, var v = vouchers[id], v.issuerID == ownerID else {
            throw ProofError.wrongRecipient
        }
        if v.stage == .draft {
            v.stage = .pendingDelivery
            v.route = route
            v.recipientID = recipient
            v.deliveryID = operation
            vouchers[id] = v
        } else {
            guard v.stage == .pendingDelivery, v.deliveryID == operation,
                  v.recipientID == recipient, v.route == route else { throw ProofError.invalidState }
        }
        return DeliveryOffer(operationID: operation, senderID: ownerID,
                             recipientID: recipient, route: route, voucher: v)
    }

    // Duplicate delivery receipts are returned without duplicating the voucher.
    mutating func receive(_ offer: DeliveryOffer) throws -> DeliveryReceipt {
        guard offer.recipientID == ownerID, offer.senderID == offer.voucher.issuerID,
              offer.voucher.recipientID == ownerID, offer.voucher.route == offer.route,
              offer.voucher.deliveryID == offer.operationID,
              offer.voucher.stage == .pendingDelivery else { throw ProofError.wrongRecipient }
        if let existing = vouchers[offer.voucher.id] {
            guard existing.deliveryID == offer.operationID, existing.issuerID == offer.senderID,
                  existing.recipientID == ownerID, existing.route == offer.route else {
                throw ProofError.invalidState
            }
        } else {
            var copy = offer.voucher
            copy.stage = offer.route == .direct ? .usable : .inPool
            vouchers[copy.id] = copy
        }
        return DeliveryReceipt(operationID: offer.operationID,
                               voucherID: offer.voucher.id, recipientID: ownerID)
    }

    // Never reset a sender's uncertain delivery without reconciling the same operation ID.
    mutating func acknowledge(_ receipt: DeliveryReceipt) throws {
        guard var v = vouchers[receipt.voucherID], v.issuerID == ownerID,
              v.deliveryID == receipt.operationID, v.recipientID == receipt.recipientID,
              let route = v.route else { throw ProofError.invalidReceipt }
        let finished: VoucherStage = route == .direct ? .usable : .inPool
        if v.stage == finished { return }
        guard v.stage == .pendingDelivery else { throw ProofError.invalidState }
        v.stage = finished
        vouchers[v.id] = v
    }

    // Caller enforces that day is today. Explicit dates enable clock simulation in tests.
    @discardableResult
    mutating func checkIn(day: String) throws -> Int {
        let key = "checkin:" + day
        if points.contains(where: { $0.key == key }) { return 0 }
        guard let date = Self.dayDate(day) else { throw ProofError.invalidState }
        let checked = Set(points.filter { $0.key.hasPrefix("checkin:") }
                          .map { String($0.key.dropFirst(8)) })
        if let newest = checked.max(), day < newest { throw ProofError.invalidState }
        var streakBefore = 0
        var current = date
        while let previous = Calendar.proofUTC.date(byAdding: .day, value: -1, to: current) {
            if !checked.contains(Self.dayString(previous)) { break }
            streakBefore += 1
            current = previous
        }
        let amount = 5 + min(5, streakBefore / 7)
        points.append(PointEvent(key: key, amount: amount))
        return amount
    }

    @discardableResult
    mutating func recordFirstToday(day: String) throws -> Int {
        guard Self.dayDate(day) != nil else { throw ProofError.invalidState }
        let key = "record:" + day
        if points.contains(where: { $0.key == key }) { return 0 }
        points.append(PointEvent(key: key, amount: 3))
        return 3
    }

    // Atomic snapshot: a draw debits points AND grants exactly one pre-delivered pool voucher.
    mutating func draw(operation: UUID) throws -> UUID {
        if let earlier = vouchers.values.first(where: { $0.claimID == operation }) { return earlier.id }
        guard balance >= 15 else { throw ProofError.insufficientPoints }
        let available = vouchers.values.filter { $0.recipientID == ownerID && $0.stage == .inPool }
        guard var picked = available.randomElement() else { throw ProofError.emptyPool }
        picked.stage = .usable
        picked.claimID = operation
        vouchers[picked.id] = picked
        points.append(PointEvent(key: "draw:" + operation.uuidString, amount: -15))
        return picked.id
    }

    func claimNotice(_ id: UUID) throws -> ClaimNotice {
        guard let v = vouchers[id], v.recipientID == ownerID, v.stage == .usable,
              v.route == .pool, let claim = v.claimID else { throw ProofError.invalidState }
        return ClaimNotice(voucherID: id, claimID: claim, recipientID: ownerID)
    }

    mutating func synchronizeClaim(_ notice: ClaimNotice) throws {
        guard var v = vouchers[notice.voucherID], v.issuerID == ownerID,
              v.recipientID == notice.recipientID, v.route == .pool else {
            throw ProofError.invalidReceipt
        }
        if v.stage == .usable && v.claimID == notice.claimID { return }
        guard v.stage == .inPool else { throw ProofError.invalidState }
        v.stage = .usable
        v.claimID = notice.claimID
        vouchers[v.id] = v
    }

    mutating func requestRedemption(_ id: UUID, operation: UUID) throws -> RedemptionRequest {
        guard var v = vouchers[id], v.recipientID == ownerID else { throw ProofError.wrongRecipient }
        if v.stage == .usable {
            v.stage = .pendingRedemption
            v.redemptionID = operation
            vouchers[id] = v
        } else {
            guard v.stage == .pendingRedemption, v.redemptionID == operation else {
                throw ProofError.invalidState
            }
        }
        return RedemptionRequest(operationID: operation, voucherID: id,
                                 recipientID: ownerID, claimID: v.claimID)
    }

    // Explicit approval is a caller action; no "delay" feature or automatic expiry.
    mutating func approve(_ request: RedemptionRequest) throws -> RedemptionReceipt {
        guard var v = vouchers[request.voucherID], v.issuerID == ownerID,
              v.recipientID == request.recipientID else { throw ProofError.invalidReceipt }
        if v.stage == .redeemed && v.redemptionID == request.operationID {
            return RedemptionReceipt(operationID: request.operationID,
                                     voucherID: v.id, issuerID: ownerID)
        }
        guard v.stage == .usable ||
              (v.stage == .inPool && v.route == .pool && request.claimID != nil) else {
            throw ProofError.invalidState
        }
        if v.route == .pool {
            guard let claim = request.claimID, v.claimID == nil || v.claimID == claim else {
                throw ProofError.invalidReceipt
            }
            v.claimID = claim
        } else {
            guard request.claimID == nil else { throw ProofError.invalidReceipt }
        }
        v.stage = .redeemed
        v.redemptionID = request.operationID
        vouchers[v.id] = v
        return RedemptionReceipt(operationID: request.operationID,
                                 voucherID: v.id, issuerID: ownerID)
    }

    mutating func confirm(_ receipt: RedemptionReceipt) throws {
        guard var v = vouchers[receipt.voucherID], v.recipientID == ownerID,
              v.issuerID == receipt.issuerID, v.redemptionID == receipt.operationID else {
            throw ProofError.invalidReceipt
        }
        if v.stage == .redeemed { return }
        guard v.stage == .pendingRedemption else { throw ProofError.invalidState }
        v.stage = .redeemed
        vouchers[v.id] = v
    }

    private static func dayDate(_ key: String) -> Date? {
        guard key.count == 10 else { return nil }
        return iso.date(from: key).flatMap { dayString($0) == key ? $0 : nil }
    }
    private static func dayString(_ date: Date) -> String { iso.string(from: date) }
    private static var iso: DateFormatter {
        let f = DateFormatter()
        f.calendar = Calendar.proofUTC
        f.timeZone = TimeZone(secondsFromGMT: 0)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        f.isLenient = false
        return f
    }
}

private extension Calendar {
    static var proofUTC: Calendar {
        var result = Calendar(identifier: .gregorian)
        result.timeZone = TimeZone(secondsFromGMT: 0)!
        return result
    }
}

// Prototype local file transaction. No cross-device atomicity is claimed.
final class AtomicProofStore {
    let url: URL
    init(url: URL) { self.url = url }

    func load() throws -> ProofWallet {
        try JSONDecoder().decode(ProofWallet.self, from: Data(contentsOf: url))
    }

    func initialize(owner: String) throws {
        guard !FileManager.default.fileExists(atPath: url.path) else { return }
        try JSONEncoder().encode(ProofWallet(ownerID: owner)).write(to: url, options: .atomic)
    }

    @discardableResult
    func transact<T>(_ change: (inout ProofWallet) throws -> T) throws -> T {
        var candidate = try load()
        let value = try change(&candidate)
        try JSONEncoder().encode(candidate).write(to: url, options: .atomic)
        return value
    }
}
