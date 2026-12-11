import type { Platform } from "./types";

/** Couleurs du bandeau de console, comme sur l'iPhone. Les autres consoles ont un bandeau gris. */
type Band = { band: string; text: string; name?: string };

const KNOWN: Record<number, Band> = {
  7: { band: "#1B1B1D", text: "#FFFFFF" },
  8: { band: "#17181B", text: "#FFFFFF" },
  9: { band: "#17181B", text: "#FFFFFF" },
  48: { band: "#00439C", text: "#FFFFFF" },
  167: { band: "#FFFFFF", text: "#0B0D10" },
  38: { band: "#17181B", text: "#FFFFFF", name: "PSP" },
  46: { band: "#0070D1", text: "#FFFFFF", name: "PS Vita" },
  11: { band: "#17181B", text: "#9BE564" },
  12: { band: "#F2F3F5", text: "#2B6A12" },
  49: { band: "#107C10", text: "#FFFFFF" },
  169: { band: "#17181B", text: "#FFFFFF", name: "Xbox Series X|S" },
  130: { band: "#D7000F", text: "#FFFFFF" },
  508: { band: "#D7000F", text: "#FFFFFF" },
  5: { band: "#F2F3F5", text: "#4A5563" },
  41: { band: "#007AA3", text: "#FFFFFF" },
  21: { band: "#4B3F8F", text: "#FFFFFF", name: "GameCube" },
  20: { band: "#5B6470", text: "#FFFFFF" },
  159: { band: "#5B6470", text: "#FFFFFF" },
  37: { band: "#C4000E", text: "#FFFFFF" },
  137: { band: "#C4000E", text: "#FFFFFF" },
  4: { band: "#2B2F86", text: "#FFFFFF" },
  18: { band: "#2A2D33", text: "#FFFFFF", name: "NES" },
  19: { band: "#3A3D45", text: "#FFFFFF", name: "Super Nintendo" },
  33: { band: "#4A5563", text: "#FFFFFF" },
  22: { band: "#6A3FA0", text: "#FFFFFF" },
  24: { band: "#33348E", text: "#FFFFFF" },
  29: { band: "#17181B", text: "#FFFFFF", name: "Mega Drive" },
  64: { band: "#E4E6EA", text: "#B00020", name: "Master System" },
  35: { band: "#17181B", text: "#FFFFFF", name: "Game Gear" },
  32: { band: "#17181B", text: "#FFFFFF", name: "Saturn" },
  23: { band: "#D95F00", text: "#FFFFFF" },
  6: { band: "#23272E", text: "#FFFFFF", name: "PC" },
};

export function bandOf(platform: Platform) {
  const known = KNOWN[platform.id];
  return { band: known?.band ?? "#23272E", text: known?.text ?? "#FFFFFF", label: known?.name ?? platform.name };
}
