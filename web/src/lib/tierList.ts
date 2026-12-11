import type { Game, TierList } from "./types";
import { TIER_NAMES } from "./types";

/** Tier list modifiée : une copie, jamais l'original. Même logique que l'iPhone. */
const copy = (list: TierList): TierList => ({
  ...list,
  tiers: list.tiers.map((t) => ({ ...t, games: [...t.games] })),
  unranked: [...list.unranked],
  modified_at: new Date().toISOString(),
});

export const allGames = (list: TierList) => [...list.tiers.flatMap((t) => t.games), ...list.unranked];
export const rankedCount = (list: TierList) => list.tiers.reduce((n, t) => n + t.games.length, 0);

export function newTierList(title: string): TierList {
  const date = new Date().toISOString();
  return { id: crypto.randomUUID(), title, tiers: TIER_NAMES.map((name) => ({ name, games: [] })), unranked: [], added_at: date, modified_at: date };
}

export function removeGame(list: TierList, gameId: number): TierList {
  const next = copy(list);
  for (const tier of next.tiers) tier.games = tier.games.filter((g) => g.id !== gameId);
  next.unranked = next.unranked.filter((g) => g.id !== gameId);
  return next;
}

/** Place le jeu dans un rang (null : à classer), avant `before` s'il y est, sinon à la fin. */
export function moveGame(list: TierList, game: Game, tier: number | null, before: number | null = null): TierList {
  if (game.id === before) return list;
  const next = removeGame(list, game.id);
  const target = tier !== null && next.tiers[tier] ? next.tiers[tier].games : next.unranked;
  const position = before === null ? -1 : target.findIndex((g) => g.id === before);
  target.splice(position < 0 ? target.length : position, 0, game);
  return next;
}

/** Garde exactement ces jeux : les nouveaux arrivent à classer, les autres gardent leur place. */
export function selectGames(list: TierList, chosen: Game[]): TierList {
  const ids = new Set(chosen.map((g) => g.id));
  let next = copy(list);
  const present = new Set(allGames(next).map((g) => g.id));
  for (const game of allGames(next)) if (!ids.has(game.id)) next = removeGame(next, game.id);
  next.unranked.push(...chosen.filter((g) => !present.has(g.id)));
  return next;
}

/** Retire les jeux qui ne sont plus dans la collection. */
export function keeping(list: TierList, owned: Set<number>): TierList {
  return {
    ...list,
    tiers: list.tiers.map((t) => ({ ...t, games: t.games.filter((g) => owned.has(g.id)) })),
    unranked: list.unranked.filter((g) => owned.has(g.id)),
  };
}

export function resetAll(list: TierList): TierList {
  const next = copy(list);
  next.unranked = allGames(list);
  for (const tier of next.tiers) tier.games = [];
  return next;
}

export function renamed(list: TierList, changes: { title?: string; tier?: [number, string] }): TierList {
  const next = copy(list);
  if (changes.title) next.title = changes.title;
  if (changes.tier) next.tiers[changes.tier[0]].name = changes.tier[1];
  return next;
}
