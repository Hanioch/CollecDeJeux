import { newItem } from "./library";
import type { CollectionItem, Format, Game, Platform, Status } from "./types";

export type Adjustment = { platform?: Platform; format?: Format; status?: Status };

/** Ajout de plusieurs jeux : un réglage commun, puis des exceptions jeu par jeu. Même logique que l'iPhone. */
export class Batch {
  games: Game[];
  owned: Map<number, Set<number>>;
  platform: Platform | null;
  format: Format;
  status: Status;
  adjustments: Map<number, Adjustment>;

  constructor(
    games: Game[],
    owned: Map<number, Set<number>>,
    platform: Platform | null | undefined = undefined,
    format: Format = "physique",
    status: Status = "a_faire",
    adjustments = new Map<number, Adjustment>(),
  ) {
    this.games = games;
    this.owned = owned;
    this.format = format;
    this.status = status;
    this.adjustments = adjustments;
    const choices = this.platforms;
    this.platform = platform === undefined ? (choices.length === 1 ? choices[0].platform : null) : platform;
  }

  with(changes: Partial<Pick<Batch, "platform" | "format" | "status">>, adjust?: [number, Adjustment]) {
    const adjustments = new Map(this.adjustments);
    if (adjust) adjustments.set(adjust[0], { ...adjustments.get(adjust[0]), ...adjust[1] });
    return new Batch(
      this.games,
      this.owned,
      "platform" in changes ? changes.platform : this.platform,
      changes.format ?? this.format,
      changes.status ?? this.status,
      adjustments,
    );
  }

  /** Plateformes du lot, la plus répandue d'abord, avec le nombre de jeux concernés. */
  get platforms(): { platform: Platform; count: number }[] {
    const counts = new Map<number, { platform: Platform; count: number }>();
    for (const game of this.games)
      for (const p of this.options(game)) counts.set(p.id, { platform: p, count: (counts.get(p.id)?.count ?? 0) + 1 });
    return [...counts.values()].sort((a, b) => b.count - a.count || a.platform.name.localeCompare(b.platform.name));
  }

  options(game: Game) {
    return game.platforms.filter((p) => !this.owned.get(game.id)?.has(p.id));
  }

  /** Null quand le jeu n'existe pas sur la plateforme du lot : on ne devine pas à la place de l'utilisateur. */
  platformFor(game: Game): Platform | null {
    const chosen = this.adjustments.get(game.id)?.platform;
    if (chosen) return chosen;
    const options = this.options(game);
    return options.find((p) => p.id === this.platform?.id) ?? (options.length === 1 ? options[0] : null);
  }

  formatFor(game: Game) {
    return this.adjustments.get(game.id)?.format ?? this.format;
  }

  statusFor(game: Game) {
    return this.adjustments.get(game.id)?.status ?? this.status;
  }

  get missing() {
    return this.games.filter((g) => !this.platformFor(g));
  }

  get items(): CollectionItem[] {
    return this.games.flatMap((game) => {
      const platform = this.platformFor(game);
      return platform ? [newItem(game, platform, this.formatFor(game), "Standard", this.statusFor(game))] : [];
    });
  }
}
