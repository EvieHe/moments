import Foundation

actor CloudBaseMomentRepository: MomentRepository {
    private struct APIList<T: Decodable>: Decodable {
        let data: T
    }

    private let baseURL: URL
    private let tokenProvider: @Sendable () async -> String?
    private let session: URLSession

    init(
        baseURL: URL,
        session: URLSession = .shared,
        tokenProvider: @escaping @Sendable () async -> String?
    ) {
        self.baseURL = baseURL
        self.session = session
        self.tokenProvider = tokenProvider
    }

    func listSpaces() async throws -> [Space] {
        let response: APIList<[Space]> = try await request(path: "/v1/spaces", method: "GET")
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
        var request = URLRequest(url: baseURL.appending(path: path))
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let token = await tokenProvider(), !token.isEmpty {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        request.httpBody = try JSONEncoder.moments.encode(body)
        return try await execute(request)
    }

    private func request<Response: Decodable>(
        path: String,
        method: String
    ) async throws -> Response {
        var request = URLRequest(url: baseURL.appending(path: path))
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let token = await tokenProvider(), !token.isEmpty {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        return try await execute(request)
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

private extension URL {
    func appending(path: String) -> URL {
        guard let url = URL(string: path, relativeTo: self)?.absoluteURL else { return self }
        return url
    }
}
