import Foundation

actor CloudBaseMomentRepository: MomentRepository {
    private struct APIList<T: Decodable>: Decodable {
        let data: T
    }

    private let baseURL: URL
    private let tokenProvider: @Sendable () async throws -> String
    private let session: URLSession

    init(
        baseURL: URL,
        session: URLSession = .shared,
        tokenProvider: @escaping @Sendable () async throws -> String
    ) {
        self.baseURL = baseURL
        self.session = session
        self.tokenProvider = tokenProvider
    }

    func listSpaces() async throws -> [Space] {
        let response: APIList<[Space]> = try await request(path: "/v1/spaces", method: "GET")
        return response.data
    }

    func createSpace(name: String) async throws -> Space {
        let response: APIList<Space> = try await request(
            path: "/v1/spaces",
            method: "POST",
            body: CreateSpaceRequest(name: name)
        )
        return response.data
    }

    func createInvitation(spaceId: String) async throws -> SpaceInvitation {
        let response: APIList<SpaceInvitation> = try await request(
            path: "/v1/spaces/\(spaceId)/invitations",
            method: "POST"
        )
        return response.data
    }

    func joinInvitation(code: String) async throws -> Space {
        let normalizedCode = code.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        let response: APIList<Space> = try await request(
            path: "/v1/invitations/\(normalizedCode)/join",
            method: "POST"
        )
        return response.data
    }

    func listMoments(spaceId: String) async throws -> [Moment] {
        let response: APIList<[Moment]> = try await request(
            path: "/v1/spaces/\(spaceId)/moments",
            method: "GET"
        )
        return response.data
    }

    func createMoment(spaceId: String, draft: MomentDraft) async throws -> Moment {
        let response: APIList<Moment> = try await request(
            path: "/v1/spaces/\(spaceId)/moments",
            method: "POST",
            body: draft
        )
        return response.data
    }

    private func request<Response: Decodable, Body: Encodable>(
        path: String,
        method: String,
        body: Body
    ) async throws -> Response {
        var request = URLRequest(url: endpoint(path))
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let token = try await tokenProvider()
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.httpBody = try JSONEncoder.moments.encode(body)
        return try await execute(request)
    }

    private func request<Response: Decodable>(
        path: String,
        method: String
    ) async throws -> Response {
        var request = URLRequest(url: endpoint(path))
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let token = try await tokenProvider()
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        return try await execute(request)
    }

    private func endpoint(_ path: String) -> URL {
        path.split(separator: "/").reduce(baseURL) { partial, component in
            partial.appendingPathComponent(String(component))
        }
    }

    private func execute<Response: Decodable>(_ request: URLRequest) async throws -> Response {
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw RepositoryError.invalidResponse
        }
        guard (200..<300).contains(http.statusCode) else {
            let message = String(data: data, encoding: .utf8) ?? "Unknown error"
            throw RepositoryError.server(statusCode: http.statusCode, message: message)
        }
        return try JSONDecoder.moments.decode(Response.self, from: data)
    }
}
