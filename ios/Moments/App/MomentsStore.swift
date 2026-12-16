import Foundation
import SwiftUI

@MainActor
final class MomentsStore: ObservableObject {
    @Published private(set) var spaces: [Space] = []
    @Published private(set) var moments: [Moment] = []
    @Published var selectedSpaceId: String?
    @Published var isCreatePresented = false
    @Published var isLoading = false
    @Published private(set) var isSpaceActionLoading = false
    @Published var errorMessage: String?

    private let repository: any MomentRepository

    init(repository: any MomentRepository) {
        self.repository = repository
    }

    func start() async {
        guard spaces.isEmpty else { return }
        await reloadSpaces()
    }

    func reloadSpaces() async {
        isLoading = true
        defer { isLoading = false }
        do {
            spaces = try await repository.listSpaces()
            if selectedSpaceId == nil {
                selectedSpaceId = spaces.first?.id
            }
            await reloadMoments()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func reloadMoments() async {
        guard let selectedSpaceId else {
            moments = []
            return
        }
        do {
            moments = try await repository.listMoments(spaceId: selectedSpaceId)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func select(space: Space) async {
        selectedSpaceId = space.id
        await reloadMoments()
    }

    func createSharedSpace(name: String) async -> Space? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        isSpaceActionLoading = true
        defer { isSpaceActionLoading = false }
        do {
            let space = try await repository.createSpace(name: trimmed)
            upsert(space: space)
            selectedSpaceId = space.id
            moments = []
            return space
        } catch {
            errorMessage = error.localizedDescription
            return nil
        }
    }

    func createInvitation(spaceId: String) async -> SpaceInvitation? {
        isSpaceActionLoading = true
        defer { isSpaceActionLoading = false }
        do {
            return try await repository.createInvitation(spaceId: spaceId)
        } catch {
            errorMessage = error.localizedDescription
            return nil
        }
    }

    func joinSharedSpace(code: String) async -> Space? {
        let normalizedCode = code.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard !normalizedCode.isEmpty else { return nil }

        isSpaceActionLoading = true
        defer { isSpaceActionLoading = false }
        do {
            let joined = try await repository.joinInvitation(code: normalizedCode)
            spaces = try await repository.listSpaces()
            upsert(space: joined)
            selectedSpaceId = joined.id
            moments = try await repository.listMoments(spaceId: joined.id)
            return joined
        } catch {
            errorMessage = error.localizedDescription
            return nil
        }
    }

    func createMoment(
        text: String,
        mood: Mood?,
        occurredAt: Date,
        photo: MomentPhotoDraft? = nil
    ) async -> Bool {
        guard let selectedSpaceId else { return false }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }

        var created: Moment?
        do {
            let moment = try await repository.createMoment(
                spaceId: selectedSpaceId,
                draft: MomentDraft(text: trimmed, mood: mood, occurredAt: occurredAt)
            )
            created = moment

            if let photo {
                let media = try await repository.uploadMedia(
                    spaceId: selectedSpaceId,
                    momentId: moment.id,
                    photo: photo
                )
                created = Moment(
                    id: moment.id,
                    spaceId: moment.spaceId,
                    authorId: moment.authorId,
                    authorName: moment.authorName,
                    text: moment.text,
                    mood: moment.mood,
                    occurredAt: moment.occurredAt,
                    media: [media]
                )
                moments = try await repository.listMoments(spaceId: selectedSpaceId)
            } else {
                moments.insert(moment, at: 0)
                moments.sort { $0.occurredAt > $1.occurredAt }
            }
            return true
        } catch {
            if let created {
                try? await repository.deleteMoment(created)
            }
            errorMessage = error.localizedDescription
            return false
        }
    }

    func deleteMoment(_ moment: Moment) async {
        do {
            try await repository.deleteMoment(moment)
            moments.removeAll { $0.id == moment.id }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func upsert(space: Space) {
        if let index = spaces.firstIndex(where: { $0.id == space.id }) {
            spaces[index] = space
        } else {
            spaces.append(space)
        }
    }
}

enum AppEnvironment {
    @MainActor
    static func makeRepository(bundle: Bundle = .main) -> any MomentRepository {
        let rawURL = (bundle.object(forInfoDictionaryKey: "MOMENTS_API_BASE_URL") as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let environmentId = (bundle.object(forInfoDictionaryKey: "CLOUDBASE_ENV_ID") as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

        guard !rawURL.isEmpty,
              !rawURL.contains("$("),
              !environmentId.isEmpty,
              let url = URL(string: rawURL) else {
            return UnavailableMomentRepository()
        }

        let testDeviceId = ProcessInfo.processInfo.environment["MOMENTS_TEST_DEVICE_ID"]?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let credentialStore = KeychainCredentialStore(serviceSuffix: testDeviceId)
        let authClient = CloudBaseAuthClient(
            environmentId: environmentId,
            credentialStore: credentialStore,
            deviceIdOverride: testDeviceId
        )
        return CloudBaseMomentRepository(baseURL: url, environmentId: environmentId) {
            try await authClient.accessToken()
        }
    }
}
