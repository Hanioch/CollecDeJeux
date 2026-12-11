import type { Precision } from "./types";

const MONTHS = ["janvier", "février", "mars", "avril", "mai", "juin", "juillet", "août", "septembre", "octobre", "novembre", "décembre"];

/** « 19 mai 2015 », « mai 2015 », « 2e trimestre 2015 », « 2015 ». `date` : AAAA-MM-JJ. */
export function dayLabel(date: string, precision: Precision = "day") {
  const [year, month, day] = date.split("-").map(Number);
  switch (precision) {
    case "day":
      return `${day === 1 ? "1er" : day} ${MONTHS[month - 1]} ${year}`;
    case "month":
      return `${MONTHS[month - 1]} ${year}`;
    case "q1":
      return `1er trimestre ${year}`;
    case "q2":
    case "q3":
    case "q4":
      return `${precision[1]}e trimestre ${year}`;
    case "tbd":
      return "Date à confirmer";
    default:
      return String(year);
  }
}

/** Date d'un instant (ajout, modification) : « 10 décembre 2026 ». */
export function instantLabel(iso: string) {
  const date = new Date(iso);
  return `${date.getDate() === 1 ? "1er" : date.getDate()} ${MONTHS[date.getMonth()]} ${date.getFullYear()}`;
}
