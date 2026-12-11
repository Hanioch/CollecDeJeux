import type { CollectionItem, Game, Platform, Status, WishlistItem } from "./types";

export type Section = "all" | "fini" | "en_cours" | "a_faire" | "wishes";
export const SECTIONS: [Section, string][] = [
  ["all", "Tout"],
  ["fini", "Finis"],
  ["en_cours", "En cours"],
  ["a_faire", "À faire"],
  ["wishes", "Envie"],
];

export type Sort = "title" | "added" | "release" | "score" | "platform";
export const SORTS: [Sort, string][] = [
  ["title", "Titre"],
  ["added", "Date d'ajout"],
  ["release", "Date de sortie"],
  ["score", "Note"],
  ["platform", "Console"],
];

export type Entry = { id: string; game: Game; platform: Platform; status: Status | null; added_at: string };

const compare = (a: string, b: string) => a.localeCompare(b, "fr", { numeric: true, sensitivity: "base" });

/** Même logique que l'onglet Collection de l'iPhone. */
export class Shelf {
  items: CollectionItem[];
  wishes: WishlistItem[];
  platformId: number | null;
  scores: Map<number, number>;

  constructor(items: CollectionItem[], wishes: WishlistItem[], platformId: number | null, scores: Map<number, number>) {
    this.items = items;
    this.wishes = wishes;
    this.scores = scores;
    // Le dernier jeu de la console filtrée a pu partir : le filtre tombe avec lui.
    this.platformId = this.platforms.some((p) => p.id === platformId) ? platformId : null;
  }

  get platforms(): Platform[] {
    const all = new Map<number, Platform>();
    for (const entry of [...this.items, ...this.wishes]) if (!all.has(entry.platform.id)) all.set(entry.platform.id, entry.platform);
    return [...all.values()].sort((a, b) => compare(a.name, b.name));
  }

  get donePercent() {
    const items = this.items;
    return items.length ? Math.round((100 * items.filter((i) => i.status === "fini").length) / items.length) : 0;
  }

  count(section: Section) {
    return this.unsorted(section).length;
  }

  entries(section: Section, sort: Sort): Entry[] {
    const score = (entry: Entry) => this.scores.get(entry.game.id);
    return this.unsorted(section).sort((a, b) => {
      if (sort === "added" && a.added_at !== b.added_at) return a.added_at > b.added_at ? -1 : 1;
      if (sort === "release" && a.game.first_release_date !== b.game.first_release_date) {
        if (!a.game.first_release_date) return 1;
        if (!b.game.first_release_date) return -1;
        return a.game.first_release_date > b.game.first_release_date ? -1 : 1;
      }
      if (sort === "score" && score(a) !== score(b)) {
        if (score(a) === undefined) return 1;
        if (score(b) === undefined) return -1;
        return score(b)! - score(a)!;
      }
      if (sort === "platform" && a.platform.id !== b.platform.id) return compare(a.platform.name, b.platform.name);
      return compare(a.game.name, b.game.name) || a.platform.id - b.platform.id || (a.id < b.id ? -1 : 1);
    });
  }

  private unsorted(section: Section): Entry[] {
    const entries: Entry[] =
      section === "wishes"
        ? this.wishes.map((w) => ({ id: w.id, game: w.game, platform: w.platform, status: null, added_at: w.added_at }))
        : this.items
            .filter((i) => section === "all" || i.status === section)
            .map((i) => ({ id: i.id, game: i.game, platform: i.platform, status: i.status, added_at: i.added_at }));
    return entries.filter((e) => this.platformId === null || e.platform.id === this.platformId);
  }
}
