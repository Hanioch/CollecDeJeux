import CryptoKit
import Foundation
import Observation

/// État de connexion partagé par toute l'app.
@Observable
final class Session {
    /// `welcome` : compte tout juste créé, genres et consoles à choisir.
    enum State { case loading, signedOut, welcome, signedIn }

    private nonisolated struct Answer: Decodable, Sendable {
        let access: String
        let refresh: String
        let created: Bool?
    }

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
        try await authenticate(
            "auth/login", ["email": clean(email), "password": password], refusal: "E-mail ou mot de passe incorrect."
        )
    }

    func register(email: String, password: String) async throws {
        try await authenticate("auth/register", ["email": clean(email), "password": password], isNew: true)
    }

    /// `nonce` est la valeur brute ; Apple a reçu `Self.hash(nonce)`.
    func signInWithApple(token: String, nonce: String) async throws {
        try await authenticate(
            "auth/apple", ["identity_token": token, "nonce": nonce],
            refusal: "Apple n'a pas pu confirmer ton identité. Réessaie."
        )
    }

    func requestPasswordCode(email: String) async throws {
        try await api.send("POST", "auth/password-reset", body: ["email": clean(email)], signed: false)
    }

    func resetPassword(email: String, code: String, password: String) async throws {
        try await authenticate(
            "auth/password-reset/confirm",
            ["email": clean(email), "code": code.filter(\.isNumber), "password": password]
        )
    }

    func finishWelcome() {
        state = .signedIn
    }

    func signOut() async {
        await api.signOut()
        state = .signedOut
    }

    /// Supprime le compte et toutes ses données sur le serveur.
    func deleteAccount() async throws {
        try await api.send("DELETE", "me")
        await api.setTokens(nil)
        state = .signedOut
    }

    private func authenticate(
        _ path: String, _ body: [String: String], isNew: Bool = false, refusal: String? = nil
    ) async throws {
        do {
            let answer: Answer = try APIClient.decode(await api.send("POST", path, body: body, signed: false))
            await api.setTokens(Tokens(access: answer.access, refresh: answer.refresh))
            state = isNew || answer.created == true ? .welcome : .signedIn
        } catch APIError.signedOut where refusal != nil {
            throw APIError.rejected(refusal!)
        }
    }

    private func clean(_ email: String) -> String {
        email.trimmingCharacters(in: .whitespaces)
    }

    static func hash(_ nonce: String) -> String {
        SHA256.hash(data: Data(nonce.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    static func live() -> Session {
        guard let text = Bundle.main.object(forInfoDictionaryKey: "APIBaseURL") as? String,
              let url = URL(string: text) else { fatalError("APIBaseURL manque dans Info.plist") }
        return Session(api: APIClient(baseURL: url))
    }
}
