/** Appels au serveur. Le jeton d'accès reste en mémoire ; le cookie sert à le renouveler. */

const BASE = "/api/v1/";

export class ApiError extends Error {
  status: number;
  fields: Record<string, string>;
  /** Code du serveur, quand il en donne un (« email_unverified »…). */
  code: string;

  constructor(status: number, message: string, fields: Record<string, string> = {}, code = "") {
    super(message);
    this.status = status;
    this.fields = fields;
    this.code = code;
  }
}

let access: string | null = null;
let refreshing: Promise<boolean> | null = null;
let onSignedOut: () => void = () => {};

export function setSignedOutHandler(handler: () => void) {
  onSignedOut = handler;
}

export function setAccess(token: string | null) {
  access = token;
}

/** Renouvelle le jeton d'accès à partir du cookie. Un seul appel à la fois. */
export function refresh(): Promise<boolean> {
  refreshing ??= fetch(BASE + "auth/web/refresh", { method: "POST", credentials: "same-origin" })
    .then(async (response) => {
      if (!response.ok) return false;
      access = (await response.json()).access;
      return true;
    })
    .catch(() => false)
    .finally(() => (refreshing = null));
  return refreshing;
}

async function errorFrom(response: Response): Promise<ApiError> {
  let body: unknown = null;
  try {
    body = await response.json();
  } catch {
    // Pas de JSON : message générique.
  }
  const fields: Record<string, string> = {};
  let message = "";
  if (body && typeof body === "object") {
    for (const [key, value] of Object.entries(body as Record<string, unknown>)) {
      const text = Array.isArray(value) ? String(value[0]) : typeof value === "string" ? value : "";
      // « code » en texte seul est un identifiant technique ; en liste, c'est l'erreur du champ « code ».
      if (!text || (key === "code" && !Array.isArray(value))) continue;
      if (key === "detail" || key === "non_field_errors") message ||= text;
      else fields[key] = text;
    }
    message ||= Object.values(fields)[0] ?? "";
  }
  if (response.status === 429) message = "Trop d'essais. Réessaie dans une minute.";
  if (response.status === 401 && !message) message = "Session expirée. Reconnecte-toi.";
  if (!message) message = response.status >= 500 ? "Le serveur ne répond pas. Réessaie plus tard." : "Action impossible.";
  const code = body && typeof body === "object" && typeof (body as { code?: unknown }).code === "string" ? (body as { code: string }).code : "";
  return new ApiError(response.status, message, fields, code);
}

export async function api<T = unknown>(
  path: string,
  options: { method?: string; body?: unknown; auth?: boolean } = {},
): Promise<T> {
  const { method = "GET", body, auth = true } = options;
  const send = () => {
    const headers: Record<string, string> = { Accept: "application/json" };
    if (body !== undefined) headers["Content-Type"] = "application/json";
    if (auth && access) headers.Authorization = `Bearer ${access}`;
    return fetch(BASE + path, {
      method,
      headers,
      credentials: "same-origin",
      body: body === undefined ? undefined : JSON.stringify(body),
    });
  };

  let response: Response;
  try {
    response = await send();
    if (response.status === 401 && auth) {
      if (await refresh()) response = await send();
      else {
        access = null;
        onSignedOut();
      }
    }
  } catch {
    throw new ApiError(0, "Pas de connexion. Vérifie ton accès à internet.");
  }
  if (!response.ok) throw await errorFrom(response);
  if (response.status === 204) return undefined as T;
  return response.json() as Promise<T>;
}
