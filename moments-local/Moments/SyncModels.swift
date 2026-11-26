import Foundation

struct DeletedMemory: Codable, Equatable {
    let id: UUID
    let authorDeviceID: String
    let revision: Int
}

struct DeviceCheckIn: Codable, Equatable {
    let deviceID: String
    let day: String
    let revision: Int
    let checked: Bool

    var key: String { deviceID + "|" + day }
}

struct SyncInventory: Codable {
    let deviceID: String
    let entryVersions: [String: Int]
    let deletionVersions: [String: Int]
    let checkInVersions: [String: Int]
    let photos: [String]
}

struct SyncPayload: Codable {
    let version: Int
    let deviceID: String
    let entries: [MemoryEntry]
    let deletions: [DeletedMemory]
    let checkIns: [DeviceCheckIn]
    let photos: [String: String]
}

struct PeerPacket: Codable {
    let type: String
    let inventory: SyncInventory?
}