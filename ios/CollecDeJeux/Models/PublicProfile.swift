import Foundation

/// Profil public d'un utilisateur, tel que le serveur le montre.
/// Une rubrique absente est une rubrique que son propriétaire ne montre pas.
nonisolated struct PublicProfile: Decodable, Sendable {
    nonisolated struct PublicReview: Decodable, Identifiable, Hashable, Sendable {
        let id: UUID
        let game: Game
        let score: Int
        let text: String
        let topRank: Int?
    }

    nonisolated struct PublicTierList: Decodable, Identifiable, Hashable, Sendable {
        nonisolated struct Tier: Decodable, Hashable, Sendable {
            let name: String
            let games: [Game]
        }

        let id: UUID
        let title: String
        let tiers: [Tier]
        let unranked: [Game]
    }

    nonisolated struct Item: Decodable, Hashable, Sendable {
        let game: Game
        let platform: Platform
    }

    let handle: String
    let memberSince: Date
    let reviews: [PublicReview]?
    let top: [PublicReview]?
    let tierLists: [PublicTierList]?
    let collection: [Item]?
}

/// Ouvre le profil public d'un pseudo.
struct UserRoute: Hashable, Identifiable {
    let handle: String
    var id: String { handle }

    /// `https://…/u/luna` (lien universel) ou `collessio://u/luna`.
    init?(url: URL) {
        let parts = url.scheme == "collessio"
            ? [url.host() ?? ""] + url.pathComponents.filter { $0 != "/" }
            : url.pathComponents.filter { $0 != "/" }
        guard parts.count == 2, parts[0] == "u", !parts[1].isEmpty else { return nil }
        handle = parts[1].lowercased()
    }

    init(handle: String) {
        self.handle = handle
    }
}

enum Site {
    /// Le site est servi par le même serveur que l'API.
    static let url = (Bundle.main.object(forInfoDictionaryKey: "APIBaseURL") as? String)
        .flatMap { URL(string: "../../", relativeTo: URL(string: $0)) }?.absoluteURL

    static func profile(_ handle: String) -> URL? {
        url?.appending(path: "u").appending(path: handle)
    }
}

/// Règles des pseudos, les mêmes que sur le serveur, pour répondre avant l'envoi.
enum Handle {
    static let minLength = 3
    static let maxLength = 20

    static func normalize(_ text: String) -> String {
        var value = text.trimmingCharacters(in: .whitespaces).lowercased()
        while value.hasPrefix("@") { value.removeFirst() }
        return value
    }

    /// Ce qui ne va pas, ou nil.
    static func problem(_ handle: String) -> String? {
        guard (minLength...maxLength).contains(handle.count) else {
            return "Entre \(minLength) et \(maxLength) caractères."
        }
        guard handle.wholeMatch(of: /[a-z0-9](?:[a-z0-9_]|\.(?!\.))*[a-z0-9_]/) != nil else {
            return "Lettres sans accent, chiffres, « _ » et « . » seulement, sans commencer ni finir par un point."
        }
        return nil
    }
}

/// Signalements et blocages.
nonisolated enum ReportKind: String, Encodable, Sendable {
    case profile, handle, review, tierlist
}

nonisolated enum ReportReason: String, Encodable, CaseIterable, Identifiable, Sendable {
    case offensive, harassment, sexual, spam, impersonation, other

    var id: Self { self }

    var label: String {
        switch self {
        case .offensive: "Propos choquants ou haineux"
        case .harassment: "Harcèlement"
        case .sexual: "Contenu sexuel"
        case .spam: "Spam ou publicité"
        case .impersonation: "Usurpation d'identité"
        case .other: "Autre"
        }
    }
}

nonisolated struct ReportRequest: Encodable, Sendable {
    let handle: String
    let kind: ReportKind
    let objectId: UUID?
    let reason: ReportReason
    let details: String
}

nonisolated struct BlockedAccount: Codable, Hashable, Identifiable, Sendable {
    let handle: String
    var id: String { handle }
}

extension APIClient {
    func publicProfile(_ handle: String) async throws -> PublicProfile {
        try await get("users/\(handle)")
    }

    func report(_ request: ReportRequest) async throws {
        try await send("POST", "reports", body: request)
    }

    func block(_ handle: String) async throws {
        try await send("POST", "blocks", body: ["handle": handle])
    }

    func unblock(_ handle: String) async throws {
        try await send("DELETE", "blocks/\(handle)")
    }

    func blockedAccounts() async throws -> [BlockedAccount] {
        try await get("blocks")
    }
}
