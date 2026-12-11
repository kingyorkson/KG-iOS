import Foundation

struct APIError: LocalizedError {
    let status: Int
    let message: String
    var errorDescription: String? { message }
}

/// Small dependency-free Supabase client. Only the publishable key is used;
/// row level security is the only thing protecting the data.
@MainActor
final class SupabaseClient {
    static let shared = SupabaseClient()

    let base = URL(string: "https://gbwktktsjyxrnyudvrkq.supabase.co")!
    let anonKey = "sb_publishable_GW_h0ZenxDHBEhbl8HwAzg_XM9Zi19m"

    private var token: String?
    private var refreshToken: String?
    private var expiresAt: Date = .distantPast
    private let session = URLSession(configuration: .ephemeral)

    private let tokenKey = "ss.token"
    private let refreshKey = "ss.refresh"
    private let expiryKey = "ss.expiry"

    private init() {
        let d = UserDefaults.standard
        token = d.string(forKey: tokenKey)
        refreshToken = d.string(forKey: refreshKey)
        expiresAt = Date(timeIntervalSince1970: d.double(forKey: expiryKey))
    }

    // MARK: - Auth

    func ensureSignedIn() async throws {
        if let token, expiresAt.timeIntervalSinceNow > 120, token.isEmpty == false {
            return
        }
        if refreshToken != nil, (try? await refresh()) != nil {
            return
        }
        try await signUpAnonymous()
    }

    func signUpAnonymous() async throws {
        let body = try JSONSerialization.data(withJSONObject: [:])
        let data = try await send("/auth/v1/signup", method: "POST", body: body, auth: false)
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw APIError(status: 0, message: "Unexpected auth response")
        }
        try storeTokens(json)
    }

    func refresh() async throws {
        guard let refreshToken else { throw APIError(status: 401, message: "No session") }
        let body = try JSONSerialization.data(withJSONObject: ["refresh_token": refreshToken])
        let data = try await send("/auth/v1/token?grant_type=refresh_token", method: "POST", body: body, auth: false)
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw APIError(status: 0, message: "Unexpected refresh response")
        }
        try storeTokens(json)
    }

    private func storeTokens(_ json: [String: Any]) throws {
        guard let access = json["access_token"] as? String else {
            throw APIError(status: 0, message: (json["message"] as? String) ?? "Sign-in failed")
        }
        token = access
        refreshToken = json["refresh_token"] as? String
        let ttl = (json["expires_in"] as? Double) ?? 3600
        expiresAt = Date().addingTimeInterval(ttl)

        let d = UserDefaults.standard
        d.set(access, forKey: tokenKey)
        d.set(refreshToken, forKey: refreshKey)
        d.set(expiresAt.timeIntervalSince1970, forKey: expiryKey)
    }

    // MARK: - REST

    func rpc<T: Decodable>(_ name: String, _ params: [String: Any] = [:]) async throws -> T {
        try await ensureSignedIn()
        let body = try JSONSerialization.data(withJSONObject: params)
        let data = try await send("/rest/v1/rpc/\(name)", method: "POST", body: body, auth: true)
        return try Self.decoder.decode(T.self, from: data)
    }

    @discardableResult
    func rpcData(_ name: String, _ params: [String: Any] = [:]) async throws -> Data {
        try await ensureSignedIn()
        let body = try JSONSerialization.data(withJSONObject: params)
        return try await send("/rest/v1/rpc/\(name)", method: "POST", body: body, auth: true)
    }

    func rpcVoid(_ name: String, _ params: [String: Any] = [:]) async throws {
        _ = try await rpcData(name, params)
    }

    func select<T: Decodable>(_ table: String, query: String = "select=*") async throws -> [T] {
        try await ensureSignedIn()
        let data = try await send("/rest/v1/\(table)?\(query)", method: "GET", body: nil, auth: true)
        return try Self.decoder.decode([T].self, from: data)
    }

    func insert<T: Decodable>(_ table: String, values: [String: Any]) async throws -> [T] {
        try await ensureSignedIn()
        let body = try JSONSerialization.data(withJSONObject: [values])
        let data = try await send("/rest/v1/\(table)", method: "POST", body: body, auth: true, prefer: "return=representation")
        return try Self.decoder.decode([T].self, from: data)
    }

    func insertMany<T: Decodable>(_ table: String, values: [[String: Any]]) async throws -> [T] {
        try await ensureSignedIn()
        let body = try JSONSerialization.data(withJSONObject: values)
        let data = try await send("/rest/v1/\(table)", method: "POST", body: body, auth: true, prefer: "return=representation")
        return try Self.decoder.decode([T].self, from: data)
    }

    func update<T: Decodable>(_ table: String, query: String, values: [String: Any]) async throws -> [T] {
        try await ensureSignedIn()
        let body = try JSONSerialization.data(withJSONObject: values)
        let data = try await send("/rest/v1/\(table)?\(query)", method: "PATCH", body: body, auth: true, prefer: "return=representation")
        return try Self.decoder.decode([T].self, from: data)
    }

    func upsert(_ table: String, onConflict: String, values: [String: Any]) async throws {
        try await ensureSignedIn()
        let body = try JSONSerialization.data(withJSONObject: [values])
        _ = try await send("/rest/v1/\(table)?on_conflict=\(onConflict)", method: "POST", body: body,
                           auth: true, prefer: "resolution=merge-duplicates,return=minimal")
    }

    func delete(_ table: String, query: String) async throws {
        try await ensureSignedIn()
        _ = try await send("/rest/v1/\(table)?\(query)", method: "DELETE", body: nil, auth: true)
    }

    // MARK: - Transport

    private func send(_ path: String, method: String, body: Data?, auth: Bool,
                      prefer: String? = nil, retry: Bool = true) async throws -> Data {
        var request = URLRequest(url: URL(string: path, relativeTo: base)!)
        request.httpMethod = method
        request.setValue(anonKey, forHTTPHeaderField: "apikey")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let prefer { request.setValue(prefer, forHTTPHeaderField: "Prefer") }
        if auth, let token { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        request.httpBody = body

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw APIError(status: 0, message: "No response")
        }

        if http.statusCode == 401, auth, retry, refreshToken != nil {
            try await refresh()
            return try await send(path, method: method, body: body, auth: auth, prefer: prefer, retry: false)
        }

        guard (200..<300).contains(http.statusCode) else {
            let message = Self.errorMessage(from: data) ?? "Request failed (\(http.statusCode))"
            throw APIError(status: http.statusCode, message: message)
        }
        return data
    }

    private static func errorMessage(from data: Data) -> String? {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        return (json["message"] as? String) ?? (json["error_description"] as? String) ?? (json["hint"] as? String)
    }

    static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.keyDecodingStrategy = .convertFromSnakeCase
        return d
    }()

    static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.keyEncodingStrategy = .convertToSnakeCase
        return e
    }()
}
