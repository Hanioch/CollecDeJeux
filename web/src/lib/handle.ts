export const HANDLE_MIN = 3;
export const HANDLE_MAX = 20;

export function normalizeHandle(text: string) {
  return text.trim().toLowerCase().replace(/^@+/, "");
}

/** Ce qui ne va pas, ou null. */
export function handleProblem(handle: string) {
  if (handle.length < HANDLE_MIN || handle.length > HANDLE_MAX) return `Entre ${HANDLE_MIN} et ${HANDLE_MAX} caractères.`;
  if (!/^[a-z0-9](?:[a-z0-9_]|\.(?!\.))*[a-z0-9_]$/.test(handle))
    return "Lettres sans accent, chiffres, « _ » et « . » seulement, sans commencer ni finir par un point.";
  return null;
}
