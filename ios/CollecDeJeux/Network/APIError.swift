import Foundation

nonisolated enum APIError: LocalizedError, Equatable {
    case offline
    case signedOut
    case notFound
    case catalogUnavailable
    case tooManyRequests
    /// Bon mot de passe, adresse pas encore confirmée : un code vient de partir par e-mail.
    case emailUnverified(email: String)
    /// Messages du serveur, déjà en français.
    case rejected(String)
    case server

    var errorDescription: String? {
        switch self {
        case .offline: "Pas de connexion. Vérifie ton réseau, puis réessaie."
        case .signedOut: "Ta session a expiré. Reconnecte-toi."
        case .notFound: "Introuvable. Cet élément a peut-être été supprimé."
        case .catalogUnavailable: "Le catalogue ne répond pas. Réessaie dans quelques minutes."
        case .tooManyRequests: "Trop d'essais. Attends une minute."
        case .emailUnverified: "Confirme ton adresse e-mail avec le code qu'on vient de t'envoyer."
        case .rejected(let message): message
        case .server: "Le serveur a rencontré une erreur. Réessaie plus tard."
        }
    }

    /// Réessayer plus tard peut réussir.
    var isTemporary: Bool {
        switch self {
        case .offline, .catalogUnavailable, .tooManyRequests, .server: true
        case .signedOut, .notFound, .rejected, .emailUnverified: false
        }
    }

    /// Le serveur refuse cette demande pour de bon.
    var isFinal: Bool {
        switch self {
        case .notFound, .rejected: true
        default: false
        }
    }

    init(status: Int, body: Data) {
        switch status {
        case 401: self = .signedOut
        // L'adresse revient avec l'erreur : la personne a pu se connecter avec son pseudo.
        case 403 where Self.field("code", in: body) == "email_unverified":
            self = .emailUnverified(email: Self.field("email", in: body) ?? "")
        case 404: self = .notFound
        case 429: self = .tooManyRequests
        case 503: self = .catalogUnavailable
        case 400..<500: self = Self.message(in: body).map(APIError.rejected) ?? .server
        default: self = .server
        }
    }

    private static func field(_ name: String, in body: Data) -> String? {
        (try? JSONSerialization.jsonObject(with: body) as? [String: Any])?[name] as? String
    }

    /// Premier texte d'une erreur Django : {"detail": "…"} ou {"champ": ["…"]}.
    private static func message(in body: Data) -> String? {
        func text(_ value: Any?) -> String? {
            switch value {
            case let string as String: string
            case let list as [Any]: list.lazy.compactMap(text).first
            case let object as [String: Any]:
                // « code » en texte seul est un identifiant technique ; en liste, c'est l'erreur du champ.
                text(object["detail"]) ?? object.sorted { $0.key < $1.key }
                    .lazy.filter { $0.key != "code" || $0.value is [Any] }.compactMap { text($0.value) }.first
            default: nil
            }
        }
        return text(try? JSONSerialization.jsonObject(with: body))
    }
}
