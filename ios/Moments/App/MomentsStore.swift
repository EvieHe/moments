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

    func createMoment(text: String, mood: Mood?, occurredAt: Date) async -> Bool {
        guard let selectedSpaceId else { return false }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }

        do {
            let created = try await repository.createMoment(
                spaceId: selectedSpaceId,
                draft: MomentDraft(text: trimmed, mood: mood, occurredAt: occurredAt)
            )
            moments.insert(created, at: 0)
            moments.sort { $0.occurredAt > $1.occurredAt }
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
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

        let authClient = CloudBaseAuthClient(environmentId: environmentId)
        return CloudBaseMomentRepository(baseURL: url) {
            try await authClient.accessToken()
        }
    }
}
