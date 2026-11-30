import Foundation

struct MomentWish: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var ownerID: String
    var title: String
    var city: String = ""
    var theme: String = "自由安排"
    var tags: [String] = []
    var note: String = ""
    var completed: Bool = false
    var fulfilledMemoryID: UUID?
    var fulfilledJournalPageID: UUID? = nil // V8.1; optional for old payloads
    var createdAt: Date = .now
    var updatedAt: Date = .now

    var isValid: Bool {
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && title.count <= 150 && note.count <= 4_000
            && tags.count <= 12 && tags.allSatisfy { $0.count <= 40 }
    }
}

enum VoucherRoute: String, Codable, CaseIterable {
    case direct, pool
    var label: String { self == .direct ? "直接送出" : "放进奖池" }
}

enum VoucherState: String, Codable {
    case draft, sending, pool, usable, pendingRedemption, awaitingReceipt, redeemed
}

struct MomentVoucher: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var issuerID: String
    var receiverID: String?
    var title: String
    var note: String
    var route: VoucherRoute?
    var state: VoucherState = .draft
    var deliveryOperationID: UUID?
    var claimOperationID: UUID?
    var redemptionOperationID: UUID?
    var createdAt: Date = .now
    var updatedAt: Date = .now

    var isValid: Bool {
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && title.count <= 120 && note.count <= 2_000
    }
}

struct GiftGrant: Identifiable, Codable, Equatable {
    var id: UUID
    var senderID: String
    var receiverID: String
    var quantity: Int
    var operationID: UUID
    var signature: Data
}

struct DrawOutcome: Codable, Equatable {
    var drawID: UUID
    var grantID: UUID
    var slotIndex: Int
    var voucherID: UUID
}

enum MomentsDomainError: LocalizedError {
    case invalidWish, invalidVoucher, notOwner, invalidState, noDrawChances, emptyPool
    case unknownVoucher, duplicateExchange, identityRequired, recoveryLocked, outOfRange

    var errorDescription: String? {
        switch self {
        case .invalidWish: return "请写下一个完整的约会心愿。"
        case .invalidVoucher: return "请填写礼物券名称和内容。"
        case .notOwner: return "只能修改自己的内容。"
        case .invalidState: return "这张礼物券当前不能执行该操作。"
        case .noDrawChances: return "目前没有 TA 送来的抽奖机会。"
        case .emptyPool: return "奖池里暂时没有可以抽取的券。"
        case .unknownVoucher: return "找不到这张礼物券。"
        case .duplicateExchange: return "重复或冲突的交换请求。"
        case .identityRequired: return "请先与 TA 完成双方身份确认。"
        case .recoveryLocked: return "需要与 TA 对账后才能继续使用恢复的礼物。"
        case .outOfRange: return "赠送次数须介于 1–99。"
        }
    }
}
