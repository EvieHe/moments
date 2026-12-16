import Foundation
import Security

actor CloudBaseAuthClient {
    struct Session: Codable {
        let accessToken: String
        let refreshToken: String?
        let expiresAt: Date
        let userId: String?

        var isUsable: Bool {
            expiresAt.timeIntervalSinceNow > 60
        }
    }

    private struct TokenResponse: Decodable {
        let accessToken: String
        let refreshToken: String?
        let expiresIn: TimeInterval
        let sub: String?

        enum CodingKeys: String, CodingKey {
            case accessToken = "access_token"
            case refreshToken = "refresh_token"
            case expiresIn = "expires_in"
            case sub
        }
    }

    private let environmentId: String
    private let gatewayBaseURL: URL
    private let session: URLSession
    private let credentialStore: KeychainCredentialStore
    private let deviceId: String

    init(
        environmentId: String,
        session: URLSession = .shared,
        credentialStore: KeychainCredentialStore = .init(),
        deviceIdOverride: String? = nil
    ) {
        self.environmentId = environmentId
        self.gatewayBaseURL = URL(string: "https://\(environmentId).api.tcloudbasegateway.com")!
        self.session = session
        self.credentialStore = credentialStore
        if let deviceIdOverride, !deviceIdOverride.isEmpty {
            self.deviceId = deviceIdOverride
        } else {
            self.deviceId = credentialStore.loadDeviceId() ?? {
                let generated = UUID().uuidString.lowercased()
                credentialStore.saveDeviceId(generated)
                return generated
            }()
        }
    }

    func accessToken() async throws -> String {
        if let stored = credentialStore.loadSession(), stored.isUsable {
            return stored.accessToken
        }

        if let stored = credentialStore.loadSession(),
           let refreshToken = stored.refreshToken,
           let refreshed = try? await refresh(refreshToken: refreshToken) {
            credentialStore.saveSession(refreshed)
            return refreshed.accessToken
        }

        let signedIn = try await signInAnonymously()
        credentialStore.saveSession(signedIn)
        return signedIn.accessToken
    }

    func clearSession() {
        credentialStore.deleteSession()
    }

    private func signInAnonymously() async throws -> Session {
        var request = URLRequest(
            url: gatewayBaseURL.appending(path: "/auth/v1/signin/anonymously")
        )
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(deviceId, forHTTPHeaderField: "x-device-id")
        request.httpBody = Data("{}".utf8)
        return try await executeTokenRequest(request)
    }

    private func refresh(refreshToken: String) async throws -> Session {
        var request = URLRequest(url: gatewayBaseURL.appending(path: "/auth/v1/token"))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(deviceId, forHTTPHeaderField: "x-device-id")
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "grant_type": "refresh_token",
            "refresh_token": refreshToken,
            "client_id": environmentId
        ])
        return try await executeTokenRequest(request)
    }

    private func executeTokenRequest(_ request: URLRequest) async throws -> Session {
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw AuthError.invalidResponse
        }
        guard (200..<300).contains(http.statusCode) else {
            let message = String(data: data, encoding: .utf8) ?? "Unknown authentication error"
            throw AuthError.server(statusCode: http.statusCode, message: message)
        }

        let payload = try JSONDecoder().decode(TokenResponse.self, from: data)
        return Session(
            accessToken: payload.accessToken,
            refreshToken: payload.refreshToken,
            expiresAt: Date().addingTimeInterval(payload.expiresIn),
            userId: payload.sub
        )
    }
}

enum AuthError: LocalizedError {
    case invalidResponse
    case server(statusCode: Int, message: String)

    var errorDescription: String? {
        switch self {
        case .invalidResponse:
            return "Invalid authentication response."
        case let .server(statusCode, message):
            return "Authentication failed (\(statusCode)): \(message)"
        }
    }
}

final class KeychainCredentialStore: @unchecked Sendable {
    private let service: String
    private let sessionAccount = "session"
    private let deviceAccount = "device-id"

    init(serviceSuffix: String? = nil) {
        let base = "com.eviehe.moments.cloudbase"
        if let serviceSuffix, !serviceSuffix.isEmpty {
            let safeSuffix = serviceSuffix
                .lowercased()
                .map { $0.isLetter || $0.isNumber ? String($0) : "-" }
                .joined()
            self.service = "\(base).\(safeSuffix)"
        } else {
            self.service = base
        }
    }

    func loadSession() -> CloudBaseAuthClient.Session? {
        guard let data = read(account: sessionAccount) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(CloudBaseAuthClient.Session.self, from: data)
    }

    func saveSession(_ session: CloudBaseAuthClient.Session) {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(session) else { return }
        write(data, account: sessionAccount)
    }

    func deleteSession() {
        delete(account: sessionAccount)
    }

    func loadDeviceId() -> String? {
        guard let data = read(account: deviceAccount) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    func saveDeviceId(_ value: String) {
        write(Data(value.utf8), account: deviceAccount)
    }

    private func read(account: String) -> Data? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]

        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess else { return nil }
        return result as? Data
    }

    private func write(_ data: Data, account: String) {
        delete(account: account)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        ]
        SecItemAdd(query as CFDictionary, nil)
    }

    private func delete(account: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(query as CFDictionary)
    }
}

private extension URL {
    func appending(path: String) -> URL {
        URL(string: path, relativeTo: self)?.absoluteURL ?? self
    }
}
