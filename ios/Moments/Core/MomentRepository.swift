import Foundation

protocol MomentRepository: Sendable {
    func listSpaces() async throws -> [Space]
    func listMoments(spaceId: String) async throws -> [Moment]
    func createMoment(spaceId: String, draft: MomentDraft) async throws -> Moment
}

enum RepositoryError: LocalizedError {
    case invalidConfiguration
    case invalidResponse
    case server(statusCode: Int, message: String)

    var errorDescription: String? {
        switch self {
        case .invalidConfiguration:
            return "Moments backend is not configured."
        case .invalidResponse:
            return "The server returned an invalid response."
        case let .server(statusCode, message):
            return "Server error (\(statusCode)): \(message)"
        }
    }
}
