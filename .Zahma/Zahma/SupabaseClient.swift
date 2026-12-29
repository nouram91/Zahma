import Foundation

protocol ZahmaAPIProtocol {
    func signIn(email: String, password: String) async throws -> AuthSession
    func refreshSession(refreshToken: String) async throws -> AuthSession
    func signOut(accessToken: String) async
    func fetchTodayOrders(accessToken: String) async throws -> [ZahmaOrder]
    func createNextOrder(accessToken: String) async throws -> ZahmaOrder
    func setOrderStatus(accessToken: String, orderId: UUID, status: OrderStatus) async throws -> ZahmaOrder
}

final class SupabaseClient: ZahmaAPIProtocol {
    private let config: AppConfig
    private let urlSession: URLSession

    init(config: AppConfig, urlSession: URLSession? = nil) {
        self.config = config
        if let urlSession {
            self.urlSession = urlSession
        } else {
            let configuration = URLSessionConfiguration.ephemeral
            configuration.timeoutIntervalForRequest = 12
            configuration.timeoutIntervalForResource = 20
            configuration.waitsForConnectivity = false
            self.urlSession = URLSession(configuration: configuration)
        }
    }

    // MARK: - Auth

    func signIn(email: String, password: String) async throws -> AuthSession {
        var components = URLComponents(url: endpoint("/auth/v1/token"), resolvingAgainstBaseURL: false)!
        components.queryItems = [URLQueryItem(name: "grant_type", value: "password")]

        let body = SignInPayload(email: email.trimmingCharacters(in: .whitespacesAndNewlines), password: password)
        let data = try await send(
            url: components.url!,
            method: "POST",
            bearerToken: config.supabaseAnonKey,
            body: body,
            isAuthRequest: true
        )
        return try decodeSession(from: data)
    }

    func refreshSession(refreshToken: String) async throws -> AuthSession {
        var components = URLComponents(url: endpoint("/auth/v1/token"), resolvingAgainstBaseURL: false)!
        components.queryItems = [URLQueryItem(name: "grant_type", value: "refresh_token")]

        let body = RefreshPayload(refreshToken: refreshToken)
        let data = try await send(
            url: components.url!,
            method: "POST",
            bearerToken: config.supabaseAnonKey,
            body: body,
            isAuthRequest: true
        )
        return try decodeSession(from: data)
    }

    func signOut(accessToken: String) async {
        _ = try? await send(
            url: endpoint("/auth/v1/logout"),
            method: "POST",
            bearerToken: accessToken,
            body: EmptyBody(),
            isAuthRequest: true
        )
    }

    // MARK: - Orders RPCs

    func fetchTodayOrders(accessToken: String) async throws -> [ZahmaOrder] {
        let data = try await send(
            url: endpoint("/rest/v1/rpc/get_today_orders"),
            method: "POST",
            bearerToken: accessToken,
            body: EmptyBody(),
            isAuthRequest: false
        )
        return try makeDecoder().decode([ZahmaOrder].self, from: data)
    }

    func createNextOrder(accessToken: String) async throws -> ZahmaOrder {
        let data = try await send(
            url: endpoint("/rest/v1/rpc/create_next_order"),
            method: "POST",
            bearerToken: accessToken,
            body: EmptyBody(),
            isAuthRequest: false
        )
        let rows = try makeDecoder().decode([ZahmaOrder].self, from: data)
        guard let order = rows.first else {
            throw ZahmaError.invalidResponse
        }
        return order
    }

    func setOrderStatus(accessToken: String, orderId: UUID, status: OrderStatus) async throws -> ZahmaOrder {
        let payload = SetStatusPayload(orderId: orderId, newStatus: status.rawValue)
        let data = try await send(
            url: endpoint("/rest/v1/rpc/set_order_status"),
            method: "POST",
            bearerToken: accessToken,
            body: payload,
            isAuthRequest: false
        )
        let rows = try makeDecoder().decode([ZahmaOrder].self, from: data)
        guard let order = rows.first else {
            throw ZahmaError.invalidResponse
        }
        return order
    }

    // MARK: - Helpers

    private func endpoint(_ path: String) -> URL {
        let base = config.supabaseURL.absoluteString.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        return URL(string: base + path)!
    }

    private func send<T: Encodable>(
        url: URL,
        method: String,
        bearerToken: String,
        body: T,
        isAuthRequest: Bool
    ) async throws -> Data {
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue(config.supabaseAnonKey, forHTTPHeaderField: "apikey")
        request.setValue("Bearer \(bearerToken)", forHTTPHeaderField: "Authorization")
        request.httpBody = try JSONEncoder().encode(body)

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await urlSession.data(for: request)
        } catch let error as URLError {
            switch error.code {
            case .notConnectedToInternet, .networkConnectionLost, .timedOut,
                 .cannotFindHost, .cannotConnectToHost, .dataNotAllowed, .internationalRoamingOff:
                throw ZahmaError.offline
            default:
                throw ZahmaError.network(error.localizedDescription)
            }
        } catch {
            throw ZahmaError.network(error.localizedDescription)
        }

        guard let http = response as? HTTPURLResponse else {
            throw ZahmaError.invalidResponse
        }

        if (200...299).contains(http.statusCode) {
            return data
        }

        let apiError = try? JSONDecoder().decode(SupabaseAPIError.self, from: data)
        let message = apiError?.displayMessage ?? ""

        if http.statusCode == 400 && isAuthRequest {
            throw ZahmaError.invalidCredentials
        }
        if http.statusCode == 401 || http.statusCode == 403 {
            throw ZahmaError.unauthorized
        }

        throw ZahmaError.server(message.isEmpty ? "حدث خطأ من السيرفر (رمز \(http.statusCode))." : message)
    }

    private func decodeSession(from data: Data) throws -> AuthSession {
        let dto = try JSONDecoder().decode(TokenResponseDTO.self, from: data)
        return AuthSession(
            accessToken: dto.accessToken,
            refreshToken: dto.refreshToken,
            expiresAt: Date().addingTimeInterval(TimeInterval(dto.expiresIn)),
            userEmail: dto.user.email,
            userId: dto.user.id
        )
    }

    private func makeDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        let isoWithFractional = ISO8601DateFormatter()
        isoWithFractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]

        let isoStandard = ISO8601DateFormatter()
        isoStandard.formatOptions = [.withInternetDateTime]

        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let string = try container.decode(String.self)
            if let date = isoWithFractional.date(from: string) {
                return date
            }
            if let date = isoStandard.date(from: string) {
                return date
            }
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Invalid date: \(string)")
        }
        return decoder
    }
}

// MARK: - Request / Response DTOs

private nonisolated struct EmptyBody: Encodable {}

private nonisolated struct SignInPayload: Encodable {
    let email: String
    let password: String
}

private nonisolated struct RefreshPayload: Encodable {
    let refreshToken: String

    enum CodingKeys: String, CodingKey {
        case refreshToken = "refresh_token"
    }
}

private nonisolated struct SetStatusPayload: Encodable {
    let orderId: UUID
    let newStatus: String

    enum CodingKeys: String, CodingKey {
        case orderId = "p_order_id"
        case newStatus = "p_new_status"
    }
}

private nonisolated struct TokenResponseDTO: Decodable {
    let accessToken: String
    let refreshToken: String
    let expiresIn: Int
    let user: UserDTO

    enum CodingKeys: String, CodingKey {
        case accessToken = "access_token"
        case refreshToken = "refresh_token"
        case expiresIn = "expires_in"
        case user
    }
}

private nonisolated struct UserDTO: Decodable {
    let id: String
    let email: String?
}

private nonisolated struct SupabaseAPIError: Decodable {
    let message: String?
    let errorDescription: String?
    let msg: String?

    enum CodingKeys: String, CodingKey {
        case message
        case errorDescription = "error_description"
        case msg
    }

    var displayMessage: String? {
        message ?? errorDescription ?? msg
    }
}
