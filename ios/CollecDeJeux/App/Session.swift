import Foundation
import Observation

/// État de connexion partagé par toute l'app.
@Observable
final class Session {
    enum State { case loading, signedOut, signedIn }

    private(set) var state = State.loading
    let api: APIClient

    init(api: APIClient) {
        self.api = api
    }

    func start() async {
        await api.whenSignedOut { [weak self] in
            Task { @MainActor in self?.state = .signedOut }
        }
        state = await api.isSignedIn ? .signedIn : .signedOut
    }

    func signIn(email: String, password: String) async throws {
        do {
            try await authenticate("auth/login", email: email, password: password)
        } catch APIError.signedOut {
            throw APIError.rejected("E-mail ou mot de passe incorrect.")
        }
    }

    func register(email: String, password: String) async throws {
        try await authenticate("auth/register", email: email, password: password)
    }

    private func authenticate(_ path: String, email: String, password: String) async throws {
        let body = ["email": email.trimmingCharacters(in: .whitespaces), "password": password]
        let data = try await api.send("POST", path, body: body, signed: false)
        let tokens: Tokens = try APIClient.decode(data)
        await api.setTokens(tokens)
        state = .signedIn
    }

    static func live() -> Session {
        guard let text = Bundle.main.object(forInfoDictionaryKey: "APIBaseURL") as? String,
              let url = URL(string: text) else { fatalError("APIBaseURL manque dans Info.plist") }
        return Session(api: APIClient(baseURL: url))
    }
}
