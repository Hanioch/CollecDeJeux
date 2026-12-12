import CryptoKit
import Foundation
import Observation
import SwiftData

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
    /// Raison de la demande de connexion montrée au visiteur, ou nil quand la fenêtre est fermée.
    var signInReason: String?

    /// Visiteur sans compte : le catalogue reste ouvert, le reste demande de se connecter.
    var isGuest: Bool { state == .signedOut }

    /// Connecté : vrai. Visiteur : ouvre la fenêtre de connexion avec cette raison et renvoie faux.
    func requireAccount(_ reason: String) -> Bool {
        guard isGuest else { return true }
        signInReason = reason
        return false
    }
    let api: APIClient
    let store: OfflineStore

    init(api: APIClient, store: OfflineStore = .inMemory()) {
        self.api = api
        self.store = store
    }

    func start() async {
        await api.whenSignedOut { [weak self] in
            Task { @MainActor in self?.state = .signedOut }
        }
        if await api.isSignedIn {
            await openStore()
            state = .signedIn
        } else {
            state = .signedOut
        }
    }

    func signIn(email: String, password: String) async throws {
        try await authenticate(
            // « email » reçoit aussi un pseudo : le serveur retrouve le compte.
            "auth/login", ["email": clean(email), "password": password], refusal: "E-mail, pseudo ou mot de passe incorrect."
        )
    }

    /// Pas encore de session : l'app demande ensuite le code reçu par e-mail (`verify`).
    func register(email: String, password: String, handle: String) async throws {
        try await api.send(
            "POST", "auth/register", body: ["email": clean(email), "password": password, "handle": handle], signed: false
        )
    }

    /// Code reçu à l'inscription : confirme l'adresse et ouvre la session.
    func verify(email: String, code: String) async throws {
        try await authenticate("auth/verify", ["email": clean(email), "code": code.filter(\.isNumber)], isNew: true)
    }

    func resendVerification(email: String) async throws {
        try await api.send("POST", "auth/verify/resend", body: ["email": clean(email)], signed: false)
    }

    /// `nonce` est la valeur brute ; Apple a reçu `Self.hash(nonce)`.
    /// `code` permet au serveur de révoquer l'accès chez Apple si le compte est supprimé.
    func signInWithApple(token: String, nonce: String, code: String? = nil) async throws {
        var body = ["identity_token": token, "nonce": nonce]
        body["authorization_code"] = code
        try await authenticate(
            "auth/apple", body,
            refusal: "Apple n'a pas pu confirmer ton identité. Réessaie."
        )
    }

    func requestPasswordCode(email: String) async throws {
        try await api.send("POST", "auth/password-reset", body: ["email": clean(email)], signed: false)
    }

    /// Étape 1 : le code est-il bon ? Il reste valable pour l'étape 2.
    func checkPasswordCode(email: String, code: String) async throws {
        try await api.send(
            "POST", "auth/password-reset/check", body: ["email": clean(email), "code": code.filter(\.isNumber)], signed: false
        )
    }

    /// Étape 2 : nouveau mot de passe. Pas de connexion : l'app propose ensuite de se connecter.
    func resetPassword(email: String, code: String, password: String) async throws {
        try await api.send(
            "POST", "auth/password-reset/confirm",
            body: ["email": clean(email), "code": code.filter(\.isNumber), "password": password], signed: false
        )
    }

    func finishWelcome() {
        state = .signedIn
    }

    func signOut() async {
        await api.signOut()
        state = .signedOut
        store.clear()
    }

    /// Supprime le compte et toutes ses données sur le serveur.
    func deleteAccount() async throws {
        try await api.send("DELETE", "me")
        await api.setTokens(nil)
        state = .signedOut
        store.clear()
    }

    private func authenticate(
        _ path: String, _ body: [String: String], isNew: Bool = false, refusal: String? = nil
    ) async throws {
        do {
            let answer: Answer = try APIClient.decode(await api.send("POST", path, body: body, signed: false))
            await api.setTokens(Tokens(access: answer.access, refresh: answer.refresh))
            await openStore()
            signInReason = nil
            state = isNew || answer.created == true ? .welcome : .signedIn
        } catch APIError.signedOut where refusal != nil {
            throw APIError.rejected(refusal!)
        }
    }

    /// Session expirée puis même compte : les modifications en attente sont toujours là.
    private func openStore() async {
        store.open(for: await api.accountID ?? "")
    }

    func clean(_ email: String) -> String {
        email.trimmingCharacters(in: .whitespaces).lowercased()
    }

    static func hash(_ nonce: String) -> String {
        SHA256.hash(data: Data(nonce.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    static func live(container: ModelContainer) -> Session {
        guard let text = Bundle.main.object(forInfoDictionaryKey: "APIBaseURL") as? String,
              let url = URL(string: text) else { fatalError("APIBaseURL manque dans Info.plist") }
        // Sans cache réseau : les données du compte ne vivent que dans OfflineStore.
        let network = URLSession(configuration: .ephemeral)
        return Session(api: APIClient(baseURL: url, session: network), store: OfflineStore(container: container))
    }
}
