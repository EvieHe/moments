import Foundation

actor LocalMomentRepository: MomentRepository {
    private struct Snapshot: Codable {
        var spaces: [Space]
        var moments: [Moment]
    }

    private let fileURL: URL
    private var snapshot: Snapshot

    init(fileManager: FileManager = .default) {
        let baseURL = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let directory = baseURL.appendingPathComponent("Moments", isDirectory: true)
        try? fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        fileURL = directory.appendingPathComponent("local-store.json")

        if let data = try? Data(contentsOf: fileURL),
           let decoded = try? JSONDecoder.moments.decode(Snapshot.self, from: data) {
            snapshot = decoded
        } else {
            snapshot = Snapshot(
                spaces: [Space(id: "local-personal", name: "My Space", kind: .personal, memberCount: 1)],
                moments: []
            )
        }
    }

    func listSpaces() async throws -> [Space] {
        snapshot.spaces
    }

    func createSpace(name: String) async throws -> Space {
        let space = Space(
            id: "local-\(UUID().uuidString)",
            name: name,
            kind: .shared,
            memberCount: 1
        )
        snapshot.spaces.append(space)
        try persist()
        return space
    }

    func createInvitation(spaceId: String) async throws -> SpaceInvitation {
        throw RepositoryError.server(statusCode: 501, message: "Invitations require the online service.")
    }

    func joinInvitation(code: String) async throws -> Space {
        throw RepositoryError.server(statusCode: 501, message: "Joining a shared space requires the online service.")
    }

    func listMoments(spaceId: String) async throws -> [Moment] {
        snapshot.moments
            .filter { $0.spaceId == spaceId }
            .sorted { $0.occurredAt > $1.occurredAt }
    }

    func createMoment(spaceId: String, draft: MomentDraft) async throws -> Moment {
        let moment = Moment(
            spaceId: spaceId,
            authorId: "local-user",
            authorName: "You",
            text: draft.text,
            mood: draft.mood,
            occurredAt: draft.occurredAt
        )
        snapshot.moments.append(moment)
        try persist()
        return moment
    }

    func uploadMedia(spaceId: String, momentId: String, photo: MomentPhotoDraft) async throws -> MomentMedia {
        throw RepositoryError.server(statusCode: 501, message: "Photo upload requires the online service.")
    }

    func deleteMoment(_ moment: Moment) async throws {
        snapshot.moments.removeAll { $0.id == moment.id }
        try persist()
    }

    private func persist() throws {
        let data = try JSONEncoder.moments.encode(snapshot)
        try data.write(to: fileURL, options: .atomic)
    }
}

extension JSONEncoder {
    static var moments: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }
}

extension JSONDecoder {
    static var moments: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}
