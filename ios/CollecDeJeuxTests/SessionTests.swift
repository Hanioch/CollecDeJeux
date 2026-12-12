import Foundation
import Testing
@testable import CollecDeJeux

extension APIClientTests {
    private nonisolated static let tokens = #"{"access":"a","refresh":"b"}"#

    @Test func newAccountsAreWelcomed() async throws {
        // L'inscription n'ouvre pas de session : le code reçu par e-mail le fait.
        let byEmail = Session(api: client { request in
            request.url!.path().hasSuffix("verify") ? (200, Self.tokens) : (201, #"{"verification_required":true}"#)
        })
        try await byEmail.register(email: "a@b.c", password: "x", handle: "abc")
        #expect(byEmail.state != .welcome && store.load()?.refresh == "r1")
        try await byEmail.verify(email: "a@b.c", code: "1234 5678")
        #expect(byEmail.state == .welcome)
        byEmail.finishWelcome()
        #expect(byEmail.state == .signedIn)

        let newApple = Session(api: client { _ in (201, #"{"access":"a","refresh":"b","created":true}"#) })
        try await newApple.signInWithApple(token: "t", nonce: "n")
        #expect(newApple.state == .welcome)
        let knownApple = Session(api: client { _ in (200, Self.tokens) })
        try await knownApple.signInWithApple(token: "t", nonce: "n")
        #expect(knownApple.state == .signedIn)
    }

    @Test func unverifiedLoginAsksForTheCode() async {
        let session = Session(api: client { _ in
            (403, #"{"detail":"Confirme ton adresse.","code":"email_unverified","email":"a@b.c"}"#)
        })
        await #expect(throws: APIError.emailUnverified(email: "a@b.c")) { try await session.signIn(email: "pseudo", password: "x") }
    }

    @Test func guestsBrowseAndAreAskedToSignIn() async throws {
        let guest = Session(api: client { request in
            (request.value(forHTTPHeaderField: "Authorization") == nil ? 200 : 500, "[]")
        })
        await guest.api.setTokens(nil)
        await guest.start()
        #expect(guest.isGuest && !guest.requireAccount("Raison") && guest.signInReason == "Raison")
        // Sans compte, le catalogue répond quand même, sans jeton.
        try await guest.api.send("GET", "genres")
    }

        @Test func appleRefusalAndConflictAreExplained() async {
        let refused = Session(api: client { _ in (401, "{}") })
        await #expect(throws: APIError.rejected("Apple n'a pas pu confirmer ton identité. Réessaie.")) {
            try await refused.signInWithApple(token: "t", nonce: "n")
        }
        let taken = Session(api: client { _ in (409, #"{"detail":"Déjà pris.","code":"email_taken"}"#) })
        await #expect(throws: APIError.rejected("Déjà pris.")) { try await taken.signInWithApple(token: "t", nonce: "n") }
        // Valeur de référence SHA-256 de « abc ».
        #expect(Session.hash("abc") == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
    }

    @Test func passwordResetDoesNotSignIn() async throws {
        let session = Session(api: client { _ in (204, "") })
        await session.api.setTokens(nil)
        await session.start()
        try await session.requestPasswordCode(email: "a@b.c")
        try await session.checkPasswordCode(email: "a@b.c", code: "1234 5678")
        try await session.resetPassword(email: "a@b.c", code: "1234 5678", password: "x")
        // Nouveau mot de passe, mais pas de session : l'app propose de se connecter.
        #expect(session.isGuest && store.load() == nil)
    }

    @Test func wrongCodeIsExplained() async {
        let session = Session(api: client { _ in (400, #"{"code":["Code incorrect ou expiré."]}"#) })
        await #expect(throws: APIError.rejected("Code incorrect ou expiré.")) {
            try await session.resetPassword(email: "a@b.c", code: "1", password: "x")
        }
        #expect(APIError(status: 400, body: Data(#"{"code":"technique"}"#.utf8)) == .server)
    }

    @Test func signOutWorksOffline() async {
        let session = Session(api: client { _ in throw URLError(.notConnectedToInternet) })
        await session.signOut()
        #expect(session.state == .signedOut && store.load() == nil)
    }

    @Test func failedDeletionKeepsTheSession() async throws {
        let failing = Session(api: client { _ in (500, "") })
        await #expect(throws: APIError.server) { try await failing.deleteAccount() }
        #expect(store.load() != nil)
        let session = Session(api: client { _ in (204, "") })
        try await session.deleteAccount()
        #expect(session.state == .signedOut && store.load() == nil)
    }

    @Test func formIsSentOnceAndShowsItsError() async {
        let submission = Submission()
        var count = 0
        let action = {
            count += 1
            await Task.yield()
            throw APIError.tooManyRequests
        }
        submission.run(action)
        submission.run(action)
        #expect(submission.isSending)
        while submission.isSending { await Task.yield() }
        #expect(count == 1 && submission.error == APIError.tooManyRequests.localizedDescription)
        submission.run {}
        while submission.isSending { await Task.yield() }
        #expect(submission.error == nil)
    }
}
