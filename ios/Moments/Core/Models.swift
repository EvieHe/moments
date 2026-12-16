import Foundation

enum Mood: String, CaseIterable, Codable, Identifiable {
    case happy
    case calm
    case loved
    case tired
    case sad
    case angry

    var id: String { rawValue }

    var emoji: String {
        switch self {
        case .happy: return "😊"
        case .calm: return "😌"
        case .loved: return "🥰"
        case .tired: return "😴"
        case .sad: return "😢"
        case .angry: return "😡"
        }
    }

    var title: String {
        rawValue.capitalized
    }
}

struct MomentMedia: Identifiable, Codable, Hashable {
    let id: String
    let storagePath: String
    let mimeType: String?
    let width: Int?
    let height: Int?
    let sortOrder: Int
    let downloadURL: URL?

    init(
        id: String,
        storagePath: String,
        mimeType: String? = nil,
        width: Int? = nil,
        height: Int? = nil,
        sortOrder: Int = 0,
        downloadURL: URL? = nil
    ) {
        self.id = id
        self.storagePath = storagePath
        self.mimeType = mimeType
        self.width = width
        self.height = height
        self.sortOrder = sortOrder
        self.downloadURL = downloadURL
    }
}

struct Moment: Identifiable, Codable, Hashable {
    let id: String
    let spaceId: String
    let authorId: String
    let authorName: String?
    let text: String
    let mood: Mood?
    let occurredAt: Date
    let media: [MomentMedia]

    init(
        id: String = UUID().uuidString,
        spaceId: String,
        authorId: String,
        authorName: String? = nil,
        text: String,
        mood: Mood?,
        occurredAt: Date,
        media: [MomentMedia] = []
    ) {
        self.id = id
        self.spaceId = spaceId
        self.authorId = authorId
        self.authorName = authorName
        self.text = text
        self.mood = mood
        self.occurredAt = occurredAt
        self.media = media
    }
}

struct MomentDraft: Codable {
    let text: String
    let mood: Mood?
    let occurredAt: Date
}

struct MomentPhotoDraft: Sendable {
    let data: Data
    let mimeType: String
    let width: Int
    let height: Int
}

struct Space: Identifiable, Codable, Hashable {
    enum Kind: String, Codable {
        case personal
        case shared
    }

    let id: String
    let name: String
    let kind: Kind
    let memberCount: Int
}

struct SpaceInvitation: Codable, Hashable {
    let code: String
    let expiresAt: Date
}

struct CreateSpaceRequest: Codable {
    let name: String
}
