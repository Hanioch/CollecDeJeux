/** Rangées de la recherche vide : les jeux les plus notés d'une console ou d'une catégorie. */
export type Kind = "console" | "genre" | "theme";
export type DiscoverRow = { title: string; kind: Kind; id: number };

export const apiPath = (kind: Kind, id: number) =>
  `${{ console: "platforms", genre: "genres", theme: "themes" }[kind]}/${id}/games`;

/** Identifiants IGDB. Xbox Series couvre la Series X et la Series S. */
export const PLATFORM_ROWS: DiscoverRow[] = [
  { title: "PC", kind: "console", id: 6 },
  { title: "Switch 2", kind: "console", id: 508 },
  { title: "PS5", kind: "console", id: 167 },
  { title: "Xbox Series X", kind: "console", id: 169 },
];

/** « Action », « Horreur » et « Monde ouvert » sont des thèmes IGDB, le reste des genres. */
export const CATEGORY_ROWS: DiscoverRow[] = [
  { title: "Action", kind: "theme", id: 1 },
  { title: "Aventure", kind: "genre", id: 31 },
  { title: "Jeu de rôle", kind: "genre", id: 12 },
  { title: "Tir", kind: "genre", id: 5 },
  { title: "Plateforme", kind: "genre", id: 8 },
  { title: "Monde ouvert", kind: "theme", id: 38 },
  { title: "Combat", kind: "genre", id: 4 },
  { title: "Course", kind: "genre", id: 10 },
  { title: "Sport", kind: "genre", id: 14 },
  { title: "Stratégie", kind: "genre", id: 15 },
  { title: "Simulation", kind: "genre", id: 13 },
  { title: "Réflexion", kind: "genre", id: 9 },
  { title: "Horreur", kind: "theme", id: 19 },
  { title: "Indépendant", kind: "genre", id: 32 },
];

export const knownTitle = (kind: Kind, id: number) =>
  [...PLATFORM_ROWS, ...CATEGORY_ROWS].find((row) => row.kind === kind && row.id === id)?.title;
