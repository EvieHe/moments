import Foundation

protocol MomentRepository: Sendable {
    func listSpaces() async throws -> [Space]
    func createSpace(name: String) async throws -> Space
    func createInvitation(spaceId: String) async throws -> SpaceInvitation
    func joinInvitation(code: String) async throws -> Space
    func listMoments(spaceId: String) async throws -> [Moment]
    func createMoment(spaceId: String, draft: MomentDraft) async throws -> Moment
}

struct UnavailableMomentRepository: MomentRepository {
    let reason: RepositoryError

    init(reason: RepositoryError = .invalidConfiguration) {
        self.reason = reason
    }

    func listSpaces() async throws -> [Space] {
        throw reason
    }

    func createSpace(name: String) async throws -> Space {
        throw reason
    }

    func createInvitation(spaceId: String) async throws -> SpaceInvitation {
        throw reason
    }

    func joinInvitation(code: String) async throws -> Space {
        throw reason
    }

    func listMoments(spaceId: String) async throws -> [Moment] {
        throw reason
    }

    func createMoment(spaceId: String, draft: MomentDraft) async throws -> Moment {
        throw reason
    }
}

enum RepositoryError: LocalizedError {
    case invalidConfiguration
    case invalidResponse
    case server(statusCode: Int, message: String)

    var errorDescription: String? {
        switch self {
        case .invalidConfiguration:
            return "Moments could not connect to its online service. Please check the app configuration and try again."
        case .invalidResponse:
            return "The server returned an invalid response."
        case let .server(statusCode, message):
            return "Server error (\(statusCode)): \(message)"
        }
    }
}
