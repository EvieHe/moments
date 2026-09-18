import Foundation

actor CloudBaseMomentRepository: MomentRepository {
    private struct APIList<T: Decodable>: Decodable {
        let data: T
    }

    private struct SignedURLResponse: Decodable {
        let fullSignedURL: URL?

        enum CodingKeys: String, CodingKey {
            case fullSignedURL
        }
    }

    private let baseURL: URL
    private let gatewayBaseURL: URL
    private let tokenProvider: @Sendable () async throws -> String
    private let session: URLSession
    private let mediaBucket = "moments-media"

    init(
        baseURL: URL,
        environmentId: String,
        session: URLSession = .shared,
        tokenProvider: @escaping @Sendable () async throws -> String
    ) {
        self.baseURL = baseURL
        self.gatewayBaseURL = URL(string: "https://\(environmentId).api.tcloudbasegateway.com")!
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
        let token = try await tokenProvider()
        var hydrated: [Moment] = []
        hydrated.reserveCapacity(response.data.count)

        for moment in response.data {
            var media: [MomentMedia] = []
            media.reserveCapacity(moment.media.count)
            for item in moment.media {
                let signed = try? await signedURL(for: item.storagePath, token: token)
                media.append(
                    MomentMedia(
                        id: item.id,
                        storagePath: item.storagePath,
                        mimeType: item.mimeType,
                        width: item.width,
                        height: item.height,
                        sortOrder: item.sortOrder,
                        downloadURL: signed
                    )
                )
            }
            hydrated.append(
                Moment(
                    id: moment.id,
                    spaceId: moment.spaceId,
                    authorId: moment.authorId,
                    authorName: moment.authorName,
                    text: moment.text,
                    mood: moment.mood,
                    occurredAt: moment.occurredAt,
                    media: media
                )
            )
        }
        return hydrated
    }

    func createMoment(spaceId: String, draft: MomentDraft) async throws -> Moment {
        let response: APIList<Moment> = try await request(
            path: "/v1/spaces/\(spaceId)/moments",
            method: "POST",
            body: draft
        )
        return response.data
    }

    func uploadMedia(spaceId: String, momentId: String, photo: MomentPhotoDraft) async throws -> MomentMedia {
        let token = try await tokenProvider()
        let ext = photo.mimeType == "image/png" ? "png" : "jpg"
        let objectName = "\(spaceId)/\(momentId)/\(UUID().uuidString.lowercased()).\(ext)"

        try await uploadObject(path: objectName, data: photo.data, mimeType: photo.mimeType, token: token)

        do {
            struct RegisterMediaRequest: Encodable {
                let storagePath: String
                let mimeType: String
                let width: Int
                let height: Int
                let sortOrder: Int
            }

            let response: APIList<MomentMedia> = try await request(
                path: "/v1/moments/\(momentId)/media",
                method: "POST",
                body: RegisterMediaRequest(
                    storagePath: objectName,
                    mimeType: photo.mimeType,
                    width: photo.width,
                    height: photo.height,
                    sortOrder: 0
                )
            )
            let signed = try? await signedURL(for: objectName, token: token)
            return MomentMedia(
                id: response.data.id,
                storagePath: response.data.storagePath,
                mimeType: response.data.mimeType,
                width: response.data.width,
                height: response.data.height,
                sortOrder: response.data.sortOrder,
                downloadURL: signed
            )
        } catch {
            try? await deleteObject(path: objectName, token: token)
            throw error
        }
    }

    func deleteMoment(momentId: String) async throws {
        let _: APIList<DeleteMomentResponse> = try await request(
            path: "/v1/moments/\(momentId)",
            method: "DELETE"
        )
    }

    private struct DeleteMomentResponse: Decodable {
        let deleted: Bool
    }

    private func uploadObject(path: String, data: Data, mimeType: String, token: String) async throws {
        var request = URLRequest(url: storageObjectURL(path: path))
        request.httpMethod = "POST"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue(mimeType, forHTTPHeaderField: "Content-Type")
        request.httpBody = data
        try await executeEmpty(request)
    }

    private func deleteObject(path: String, token: String) async throws {
        var request = URLRequest(url: storageObjectURL(path: path))
        request.httpMethod = "DELETE"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        try await executeEmpty(request, allowedStatusCodes: [200, 204, 404])
    }

    private func signedURL(for path: String, token: String) async throws -> URL {
        let encodedPath = path.split(separator: "/").map(String.init).map {
            $0.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? $0
        }.joined(separator: "/")
        let url = gatewayBaseURL
            .appendingPathComponent("v1")
            .appendingPathComponent("storages")
            .appendingPathComponent("object")
            .appendingPathComponent("sign")
            .appendingPathComponent(mediaBucket)
            .appendingPathComponent(encodedPath)

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = Data(#"{"expiresIn":3600}"#.utf8)

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw RepositoryError.invalidResponse
        }
        guard (200..<300).contains(http.statusCode) else {
            let message = String(data: data, encoding: .utf8) ?? "Unable to sign media URL"
            throw RepositoryError.server(statusCode: http.statusCode, message: message)
        }

        if let payload = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            let candidates: [Any?] = [
                payload["fullSignedURL"],
                payload["fullSignedUrl"],
                payload["url"],
                payload["signedURL"],
                payload["signedUrl"],
                (payload["data"] as? [String: Any])?["fullSignedURL"],
                (payload["data"] as? [String: Any])?["fullSignedUrl"],
                (payload["data"] as? [String: Any])?["url"],
                (payload["data"] as? [String: Any])?["signedURL"],
                (payload["data"] as? [String: Any])?["signedUrl"]
            ]
            for candidate in candidates {
                if let raw = candidate as? String, let url = URL(string: raw) {
                    return url
                }
            }
        }
        throw RepositoryError.invalidResponse
    }

    private func storageObjectURL(path: String) -> URL {
        path.split(separator: "/").reduce(
            gatewayBaseURL
                .appendingPathComponent("v1")
                .appendingPathComponent("storages")
                .appendingPathComponent("object")
                .appendingPathComponent(mediaBucket)
        ) { partial, component in
            partial.appendingPathComponent(String(component))
        }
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

    private func executeEmpty(_ request: URLRequest, allowedStatusCodes: Set<Int>? = nil) async throws {
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw RepositoryError.invalidResponse
        }
        let ok = allowedStatusCodes?.contains(http.statusCode) ?? (200..<300).contains(http.statusCode)
        guard ok else {
            let message = String(data: data, encoding: .utf8) ?? "Unknown storage error"
            throw RepositoryError.server(statusCode: http.statusCode, message: message)
        }
    }
}
