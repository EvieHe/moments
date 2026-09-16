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
