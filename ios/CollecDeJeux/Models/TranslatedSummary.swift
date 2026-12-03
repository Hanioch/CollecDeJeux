import Foundation
import SwiftData

/// Synopsis déjà traduit sur l'iPhone, pour ne pas le refaire.
@Model
final class TranslatedSummary {
    @Attribute(.unique) var gameID: Int
    /// Texte anglais d'origine : s'il change sur IGDB, on retraduit.
    var source: String
    var text: String

    init(gameID: Int, source: String, text: String) {
        self.gameID = gameID
        self.source = source
        self.text = text
    }

    static func cached(gameID: Int, source: String, in context: ModelContext) -> String? {
        guard let found = find(gameID, in: context), found.source == source else { return nil }
        return found.text
    }

    /// Met à jour la ligne existante : insérer un doublon laisserait SwiftData choisir la version gardée.
    static func store(_ text: String, gameID: Int, source: String, in context: ModelContext) {
        if let found = find(gameID, in: context) {
            found.source = source
            found.text = text
        } else {
            context.insert(TranslatedSummary(gameID: gameID, source: source, text: text))
        }
        try? context.save()
    }

    private static func find(_ gameID: Int, in context: ModelContext) -> TranslatedSummary? {
        try? context.fetch(FetchDescriptor<TranslatedSummary>(predicate: #Predicate { $0.gameID == gameID })).first
    }
}
