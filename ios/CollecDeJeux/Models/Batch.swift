import Foundation

/// Ajout de plusieurs jeux : un réglage commun, puis des exceptions jeu par jeu.
nonisolated struct Batch {
    struct Adjustment {
        var platform: Platform?
        var format: GameFormat?
        var status: GameStatus?
    }

    let games: [Game]
    /// Plateformes déjà possédées, par jeu : elles ne sont plus proposées.
    let owned: [Int: Set<Int>]
    var platform: Platform?
    var format = GameFormat.physical
    var status = GameStatus.todo
    var adjustments: [Int: Adjustment] = [:]

    init(games: [Game], owned: [Int: Set<Int>] = [:]) {
        self.games = games
        self.owned = owned
        let choices = platforms
        platform = choices.count == 1 ? choices[0].platform : nil
    }

    /// Plateformes du lot, la plus répandue d'abord, avec le nombre de jeux concernés.
    var platforms: [(platform: Platform, count: Int)] {
        Dictionary(grouping: games.flatMap(options), by: \.id).values
            .map { ($0[0], $0.count) }
            .sorted { $0.count == $1.count ? $0.platform.name < $1.platform.name : $0.count > $1.count }
    }

    func options(for game: Game) -> [Platform] {
        game.platforms.filter { owned[game.id]?.contains($0.id) != true }
    }

    /// Nil quand le jeu n'existe pas sur la plateforme du lot : on ne devine pas à la place de l'utilisateur.
    func platform(for game: Game) -> Platform? {
        if let chosen = adjustments[game.id]?.platform { return chosen }
        let options = options(for: game)
        return options.first { $0.id == platform?.id } ?? (options.count == 1 ? options[0] : nil)
    }

    func format(for game: Game) -> GameFormat { adjustments[game.id]?.format ?? format }
    func status(for game: Game) -> GameStatus { adjustments[game.id]?.status ?? status }

    var missing: [Game] { games.filter { platform(for: $0) == nil } }

    var items: [CollectionItem] {
        games.compactMap { game in
            platform(for: game).map {
                CollectionItem(game: game, platform: $0, format: format(for: game), status: status(for: game))
            }
        }
    }
}
