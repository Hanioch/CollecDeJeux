export type Platform = { id: number; name: string; abbreviation: string; logo_image_id: string };
export type Company = { id: number; name: string; logo_image_id: string };
export type Precision = "day" | "month" | "year" | "q1" | "q2" | "q3" | "q4" | "tbd";

export type Game = {
  id: number;
  name: string;
  cover_image_id: string;
  first_release_date: string | null;
  platforms: Platform[];
  release_precision?: Precision;
};

export type Status = "fini" | "en_cours" | "a_faire";
export type Format = "physique" | "digital";

export type WishlistItem = { id: string; game: Game; platform: Platform; added_at: string; modified_at: string };
export type CollectionItem = WishlistItem & { format: Format; edition: string; status: Status };

export type Review = {
  id: string;
  game: Game;
  score: number;
  text: string;
  top_rank: number | null;
  added_at: string;
  modified_at: string;
};

export type Page<T> = { results: T[]; next_page: number | null };

export const STATUSES: Status[] = ["fini", "en_cours", "a_faire"];
export const statusLabel: Record<Status, string> = { fini: "Fini", en_cours: "En cours", a_faire: "À faire" };
/** Sur la fiche jeu, « à faire » se dit « Pas commencé ». */
export const statusGameLabel: Record<Status, string> = { ...statusLabel, a_faire: "Pas commencé" };
export const formatLabel: Record<Format, string> = { physique: "Physique", digital: "Digital" };

export const shortName = (p: Platform) => p.abbreviation || p.name;
export const counted = (n: number, one: string, many: string) => `${n} ${n > 1 ? many : one}`;

export function coverUrl(id: string, size = "cover_big_2x") {
  return id ? `https://images.igdb.com/igdb/image/upload/t_${size}/${id}.jpg` : "";
}

export type Named = { id: number; name: string };

export type GameDetail = Game & {
  developers: Company[];
  publishers: Company[];
  genres: Named[];
  themes: Named[];
  franchise: Named | null;
  release: { date: string; precision: Precision } | null;
  hours: { main?: number; normal?: number; complete?: number } | null;
  editions: string[];
  summary_en: string;
};

export const STANDARD_EDITION = "Standard";
export const MAX_SCORE = 20;

export const TOP_SIZE = 10;

export type Tier = { name: string; games: Game[] };
export type TierList = { id: string; title: string; tiers: Tier[]; unranked: Game[]; added_at: string; modified_at: string };
export const TIER_NAMES = ["S", "A", "B", "C", "D"];
export const TIER_NAME_MAX = 30;
export const TIER_TITLE_MAX = 100;
/** Couleurs classiques des rangs, de S à D. */
export const TIER_COLORS = ["#FF7F7F", "#FFBF7F", "#FFDF7F", "#BFFF7F", "#7FBFFF"];

/** Classement par note : la meilleure d'abord, puis la plus récente, puis le titre. */
export function byScore(a: Review, b: Review) {
  if (a.score !== b.score) return b.score - a.score;
  if (a.modified_at !== b.modified_at) return a.modified_at > b.modified_at ? -1 : 1;
  return a.game.name.localeCompare(b.game.name, "fr", { numeric: true });
}
