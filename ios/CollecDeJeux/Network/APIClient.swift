import Foundation

/// Accès au backend. Renouvelle le jeton une seule fois, même si plusieurs requêtes expirent ensemble.
actor APIClient {
    private let baseURL: URL
    private let session: URLSession
    private let store: any TokenStore
    private var tokens: Tokens?
    private var refreshing: Task<Tokens, Error>?
    private var onSignedOut: (@Sendable () -> Void)?

    init(baseURL: URL, session: URLSession = .shared, store: any TokenStore = KeychainTokenStore()) {
        self.baseURL = baseURL
        self.session = session
        self.store = store
        tokens = store.load()
    }

    var isSignedIn: Bool { tokens != nil }

    /// Identifiant du compte, lu dans le jeton.
    var accountID: String? {
        guard let parts = tokens?.access.split(separator: "."), parts.count == 3 else { return nil }
        var text = parts[1].replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        text += String(repeating: "=", count: (4 - text.count % 4) % 4)
        guard let data = Data(base64Encoded: text),
              let claims = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        return claims["user_id"].map { "\($0)" }
    }

    func whenSignedOut(_ action: @escaping @Sendable () -> Void) {
        onSignedOut = action
    }

    func setTokens(_ new: Tokens?) {
        refreshing?.cancel()
        refreshing = nil
        tokens = new
        store.save(new)
    }

    /// Prévient le serveur si possible. Hors ligne, l'iPhone oublie quand même la session.
    func signOut() async {
        if let tokens { _ = try? await send("POST", "auth/logout", body: ["refresh": tokens.refresh], signed: false) }
        setTokens(nil)
    }

    func get<Value: Decodable & Sendable>(_ path: String, query: [String: String] = [:]) async throws -> Value {
        try Self.decode(await send("GET", path, query: query))
    }

    func post<Value: Decodable & Sendable>(_ path: String, _ body: some Encodable & Sendable) async throws -> Value {
        try Self.decode(await send("POST", path, body: body))
    }

    /// Réponse brute. Avec `signed: false`, ni jeton ni renouvellement (connexion, inscription).
    @discardableResult
    func send(
        _ method: String,
        _ path: String,
        query: [String: String] = [:],
        body: (any Encodable & Sendable)? = nil,
        signed: Bool = true
    ) async throws -> Data {
        var request = URLRequest(url: url(path, query))
        request.httpMethod = method
        request.timeoutInterval = 30
        // Rien ne doit survivre à un changement de compte.
        request.cachePolicy = .reloadIgnoringLocalCacheData
        if let body {
            request.httpBody = try Self.encoder.encode(body)
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        // Sans compte, la requête part quand même : le catalogue est public, le reste répond 401.
        guard signed, let current = tokens else { return try await perform(request) }
        do {
            return try await perform(request, access: current.access)
        } catch APIError.signedOut {
            // Une autre requête a pu renouveler le jeton entre-temps.
            let fresh = if let tokens, tokens.access != current.access { tokens } else { try await refresh() }
            return try await perform(request, access: fresh.access)
        }
    }

    private func refresh() async throws -> Tokens {
        if let refreshing { return try await refreshing.value }
        guard let current = tokens else { throw APIError.signedOut }
        let task = Task {
            var request = URLRequest(url: url("auth/refresh", [:]))
            request.httpMethod = "POST"
            request.httpBody = try Self.encoder.encode(["refresh": current.refresh])
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            let new: Tokens = try Self.decode(await perform(request))
            // Déconnexion ou changement de compte pendant l'attente : ne pas ressusciter l'ancien.
            guard tokens == current else { throw APIError.signedOut }
            tokens = new
            store.save(new)
            return new
        }
        refreshing = task
        defer { if refreshing == task { refreshing = nil } }
        do {
            return try await task.value
        } catch APIError.signedOut {
            // Hors ligne ou serveur en panne, on garde la session : seul un refus déconnecte.
            if tokens == current {
                tokens = nil
                store.save(nil)
                onSignedOut?()
            }
            throw APIError.signedOut
        }
    }

    private func perform(_ request: URLRequest, access: String? = nil) async throws -> Data {
        var request = request
        if let access { request.setValue("Bearer \(access)", forHTTPHeaderField: "Authorization") }
        let data: Data, response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch let error as URLError {
            if error.code == .cancelled { throw CancellationError() }
            throw APIError.offline
        }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else { throw APIError(status: status, body: data) }
        return data
    }

    private func url(_ path: String, _ query: [String: String]) -> URL {
        let url = baseURL.appending(path: path)
        guard !query.isEmpty else { return url }
        // URLComponents laisse « + » tel quel, que Django lirait comme une espace.
        var components = URLComponents(url: url, resolvingAgainstBaseURL: false)!
        components.queryItems = query.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }
        components.percentEncodedQuery = components.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        return components.url!
    }
}

// MARK: - JSON

nonisolated extension APIClient {
    static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.keyEncodingStrategy = .convertToSnakeCase
        encoder.dateEncodingStrategy = .custom { date, encoder in
            var container = encoder.singleValueContainer()
            try container.encode(date.formatted(Date.ISO8601FormatStyle(includingFractionalSeconds: true)))
        }
        return encoder
    }()

    private static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            guard let date = timestamp(try container.decode(String.self)) else {
                throw DecodingError.dataCorruptedError(in: container, debugDescription: "Horodatage illisible")
            }
            return date
        }
        return decoder
    }()

    static func decode<Value: Decodable>(_ data: Data) throws -> Value {
        try decoder.decode(Value.self, from: data)
    }

    /// Django envoie de 0 à 6 décimales ; on les lit à part.
    static func timestamp(_ text: String) -> Date? {
        guard let dot = text.firstIndex(of: ".") else { return try? Date(text, strategy: .iso8601) }
        let digits = text[text.index(after: dot)...].prefix(while: \.isNumber)
        let whole = text[..<dot] + text[digits.endIndex...]
        guard let date = try? Date(String(whole), strategy: .iso8601), let fraction = Double("0.\(digits)") else {
            return nil
        }
        return date.addingTimeInterval(fraction)
    }
}
