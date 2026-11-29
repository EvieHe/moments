import Foundation

enum NotebookMood: String, Codable, CaseIterable, Identifiable {
    case loved, happy, calm, grateful, tired, sad

    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .loved: return "♡"
        case .happy: return "☀︎"
        case .calm: return "☾"
        case .grateful: return "✦"
        case .tired: return "☁"
        case .sad: return "☂"
        }
    }
    var label: String {
        switch self {
        case .loved: return "心动"
        case .happy: return "开心"
        case .calm: return "平静"
        case .grateful: return "感激"
        case .tired: return "疲惫"
        case .sad: return "难过"
        }
    }
}

struct MemoryEntry: Identifiable, Codable, Equatable {
    var id: UUID
    var text: String
    var date: Date
    var mood: NotebookMood?
    var photos: [String]
    var createdAt: Date
    var updatedAt: Date
    var authorDeviceID: String? = nil
    var revision: Int? = nil
}

struct NotebookSnapshot: Codable {
    var version: Int = 1
    var entries: [MemoryEntry] = []
    var checkedDays: [String] = []
    var deletions: [DeletedMemory]? = nil
    var checkIns: [DeviceCheckIn]? = nil
    var counter: Int? = nil
    var linkedPeerID: String? = nil
}

struct NotebookBackup: Codable {
    var version: Int
    var entries: [MemoryEntry]
    var checkedDays: [String]
    var images: [String: String]
    var deletions: [DeletedMemory]? = nil
    var checkIns: [DeviceCheckIn]? = nil
}

/// Portable backup V2 restores personal data, not spendable remote entitlements.
/// Signed grants and delivered voucher records are preserved only as read-only
/// recovery evidence until a later trusted partner reconciliation.
struct NotebookBackupV2: Codable {
    var version: Int = 2
    var sourceDeviceID: String
    var entries: [MemoryEntry]
    var checkedDays: [String]
    var images: [String: String]
    var deletions: [DeletedMemory]
    var checkIns: [DeviceCheckIn]
    var wishes: [MomentWish]
    var draftVouchers: [MomentVoucher]
    var pointEvents: [SQLiteNotebookDatabase.PointRecord]
    var archivedVouchers: [MomentVoucher]
    var archivedGrants: [GiftGrant]
    var archivedDraws: [DrawOutcome]
}

enum NotebookError: LocalizedError {
    case emptyRecord, invalidBackup, unsupportedBackup, missingImage, notOwner, partnerMismatch, tooLarge, invalidSync, pastCheckIn, legacySyncDisabled

    var errorDescription: String? {
        switch self {
        case .emptyRecord: return "写一点文字，或放入一张照片。"
        case .invalidBackup: return "备份文件无效。"
        case .unsupportedBackup: return "暂不支持这个版本的备份。"
        case .missingImage: return "备份中的照片不完整。"
        case .notOwner: return "只能编辑自己写下的记录。"
        case .partnerMismatch: return "这本 Moments 已与另一台设备配对。"
        case .tooLarge: return "这次交换的照片太多，请整理后重试。"
        case .invalidSync: return "收到的同步数据无效。"
        case .pastCheckIn: return "只能为今天打卡；过去的日期可以补写回忆。"
        case .legacySyncDisabled: return "为保护私人记录，旧版整本同步已停用。请选择一条内容明确分享（新交换方式正在开发）。"
        }
    }
}

extension Calendar {
    func notebookDayKey(_ date: Date) -> String {
        let c = dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    func notebookMonthStart(_ date: Date) -> Date {
        self.date(from: dateComponents([.year, .month], from: date)) ?? date
    }
}
