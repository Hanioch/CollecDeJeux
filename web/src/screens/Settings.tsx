import { useQuery } from "@tanstack/react-query";
import { Check, ChevronRight, Search as SearchIcon, Share, X } from "lucide-react";
import { useState, type ReactNode } from "react";
import { Link, useNavigate } from "react-router-dom";
import { Back } from "../components/Back";
import { Confirm } from "../components/Confirm";
import { EmptyState } from "../components/GameList";
import { Dialog, Field, LoadFailure, Loading } from "../components/ui";
import { api } from "../lib/api";
import { useAuth } from "../lib/auth";
import { useFollows, useToggleFollow } from "../lib/follows";
import { HANDLE_MAX, HANDLE_MIN, handleProblem, normalizeHandle } from "../lib/handle";
import { handleLockedUntil, useMe, useUpdateMe, visibilityOf, type Me, type Visibility } from "../lib/profile";
import type { Named, Platform } from "../lib/types";

function Page({ title, children, fallback = "/reglages" }: { title: string; children: ReactNode; fallback?: string }) {
  return (
    <div className="screen">
      <div className="content-narrow">
        <Back fallback={fallback} />
        <h1 className="large-title" style={{ marginBottom: 20 }}>{title}</h1>
        {children}
      </div>
    </div>
  );
}

function Row({ to, children }: { to: string; children: ReactNode }) {
  return (
    <Link to={to} className="settings-row">
      <span className="headline">{children}</span>
      <ChevronRight size={18} className="secondary" aria-hidden />
    </Link>
  );
}

export function Settings() {
  const me = useMe();
  const { state, signOut } = useAuth();
  const [confirms, setConfirms] = useState<"signOut" | "delete" | null>(null);
  const [error, setError] = useState("");
  const [busy, setBusy] = useState(false);

  const deleteAccount = async () => {
    setBusy(true);
    setError("");
    try {
      await api("me", { method: "DELETE" });
      await signOut();
    } catch (e) {
      setError((e as Error).message);
      setBusy(false);
    }
  };

  if (state !== "signedIn") {
    return (
      <Page title="Réglages" fallback="/nouveautes">
        <div className="stack" style={{ gap: 6, marginBottom: 16 }}>
          <span className="caption secondary">Compte</span>
          <span className="secondary">Tu navigues sans compte. Connecte-toi pour garder ta collection, tes envies et tes avis.</span>
        </div>
        <Link className="btn-filled btn-block" to="/connexion" state={{ from: "/reglages" }}>
          Se connecter
        </Link>
        <Link className="btn-outline btn-block" to="/inscription" state={{ from: "/reglages" }} style={{ marginTop: 10, marginBottom: 16 }}>
          Créer un compte
        </Link>
        <Row to="/reglages/a-propos">À propos</Row>
      </Page>
    );
  }

  return (
    <Page title="Réglages" fallback="/collection">
      {me.data && (
        <div className="stack" style={{ gap: 2, marginBottom: 16 }}>
          <span className="caption secondary">Compte</span>
          <span className="headline">{me.data.email}</span>
          {me.data.handle && <span className="secondary">@{me.data.handle}</span>}
        </div>
      )}
      <Row to="/reglages/profil">Profil et confidentialité</Row>
      <Row to="/reglages/genres">Genres favoris</Row>
      <Row to="/reglages/suivis">Studios et consoles suivis</Row>
      <Row to="/reglages/a-propos">À propos</Row>
      <div className="stack" style={{ gap: 4, marginTop: 24, alignItems: "flex-start" }}>
        <button className="link" disabled={busy} onClick={() => setConfirms("signOut")}>
          Me déconnecter
        </button>
        <button className="link danger" disabled={busy} onClick={() => setConfirms("delete")}>
          Supprimer mon compte
        </button>
        {error && <p className="error-text">{error}</p>}
      </div>
      {confirms === "signOut" && (
        <Confirm
          title="Te déconnecter ?"
          message="Ta collection reste enregistrée sur ton compte."
          choices={[{ label: "Me déconnecter", action: () => void signOut() }]}
          onClose={() => setConfirms(null)}
        />
      )}
      {confirms === "delete" && (
        <Confirm
          title="Supprimer ton compte ?"
          message="Ta collection, tes envies, tes avis, tes tier lists et ton profil public seront effacés définitivement."
          choices={[{ label: "Supprimer", danger: true, action: () => void deleteAccount() }]}
          onClose={() => setConfirms(null)}
        />
      )}
    </Page>
  );
}

export function About() {
  return (
    <Page title="À propos">
      <div className="stack" style={{ gap: 16, alignItems: "flex-start" }}>
        <span className="headline">Collessio pour le web</span>
        <p style={{ margin: 0 }}>Application gratuite, sans publicité et sans usage commercial.</p>
        <a className="link" href="https://www.igdb.com" target="_blank" rel="noreferrer">
          Données : IGDB.com
        </a>
        <a className="link" href="/confidentialite">Confidentialité</a>
        <a className="link" href="/assistance">Assistance</a>
        <a className="link" href="/regles">Règles de la communauté</a>
        <p className="secondary" style={{ margin: 0 }}>
          Police Manrope, sous licence SIL Open Font License 1.1.
        </p>
      </div>
    </Page>
  );
}

/** Pastilles de genres, plusieurs choix possibles. */
export function GenrePicker({ selection, onChange }: { selection: Set<number>; onChange: (next: Set<number>) => void }) {
  const genres = useQuery({ queryKey: ["genres"], queryFn: () => api<Named[]>("genres"), staleTime: Infinity });
  if (genres.error) return <LoadFailure message={genres.error.message} retry={() => genres.refetch()} />;
  if (!genres.data) return <Loading />;
  return (
    <div className="chips">
      {genres.data.map((genre) => {
        const on = selection.has(genre.id);
        return (
          <button
            key={genre.id}
            className={`chip${on ? " on" : ""}`}
            aria-pressed={on}
            onClick={() => {
              const next = new Set(selection);
              if (!next.delete(genre.id)) next.add(genre.id);
              onChange(next);
            }}
          >
            {genre.name}
          </button>
        );
      })}
    </div>
  );
}

/** Genres favoris, depuis les Nouveautés ou les réglages. */
export function GenresSettings() {
  const me = useMe();
  const update = useUpdateMe();
  const navigate = useNavigate();
  const [draft, setDraft] = useState<Set<number> | null>(null);
  const saved = new Set(me.data?.favorite_genre_ids ?? []);
  const selection = draft ?? saved;
  const unchanged = !draft || (draft.size === saved.size && [...draft].every((id) => saved.has(id)));

  return (
    <Page title="Genres favoris">
      <div className="stack" style={{ gap: 20 }}>
        <p className="secondary" style={{ margin: 0 }}>
          Les Nouveautés montrent les sorties de ces genres. Sans choix, elles les montrent tous.
        </p>
        {me.error ? (
          <LoadFailure message={me.error.message} retry={() => me.refetch()} />
        ) : !me.data ? (
          <Loading />
        ) : (
          <>
            <GenrePicker selection={selection} onChange={setDraft} />
            <button
              className="btn-filled btn-block"
              disabled={update.isPending || unchanged}
              onClick={() =>
                update.mutate({ favorite_genre_ids: [...selection].sort((a, b) => a - b) }, { onSuccess: () => navigate(-1) })
              }
            >
              Enregistrer
            </button>
            {update.error && <p className="error-text">{update.error.message}</p>}
          </>
        )}
      </div>
    </Page>
  );
}

/** Consoles actuelles, dans l'ordre de l'iPhone. */
const CURRENT_PLATFORMS = [508, 130, 167, 48, 169, 49, 6];

const byName = (a: { name: string }, b: { name: string }) => a.name.localeCompare(b.name, "fr", { numeric: true });

/** Champ de recherche des consoles. */
export function PlatformSearch({ text, onChange }: { text: string; onChange: (text: string) => void }) {
  return (
    <label className="search-field" style={{ marginBottom: 8 }}>
      <SearchIcon size={18} className="secondary" aria-hidden />
      <input type="text" placeholder="Nom d'une console" aria-label="Nom d'une console" value={text} onChange={(e) => onChange(e.target.value)} />
      {text && (
        <button className="icon-btn" onClick={() => onChange("")} aria-label="Effacer">
          <X size={16} />
        </button>
      )}
    </label>
  );
}

/** Consoles à cocher ; avec `withStudios`, les studios suivis d'abord. */
export function PlatformList({ text, withStudios = false }: { text: string; withStudios?: boolean }) {
  const follows = useFollows();
  const toggle = useToggleFollow();
  const platforms = useQuery({ queryKey: ["platforms"], queryFn: () => api<Platform[]>("platforms"), staleTime: Infinity });
  const query = text.trim().toLocaleLowerCase("fr");

  const failed = follows.error ?? platforms.error;
  let body;
  if (failed) body = <LoadFailure message={failed.message} retry={() => (follows.refetch(), platforms.refetch())} />;
  else if (!follows.data || !platforms.data) body = <Loading />;
  else {
    const followed = new Set(follows.data.platforms.map((p) => p.id));
    const row = (platform: Platform) => (
      <CheckRow
        key={platform.id}
        name={platform.name}
        on={followed.has(platform.id)}
        toggle={() => toggle.mutate({ kind: "platforms", item: platform, on: !followed.has(platform.id) })}
      />
    );
    if (query) {
      const found = platforms.data
        .filter((p) => p.name.toLocaleLowerCase("fr").includes(query) || p.abbreviation?.toLocaleLowerCase("fr").includes(query))
        .sort(byName);
      body = found.length ? found.map(row) : <EmptyState title="Aucune console trouvée" message="Essaie un autre nom." />;
    } else {
      body = (
        <>
          {withStudios && follows.data.companies.length > 0 && (
            <>
              <h2 className="title list-title">Studios</h2>
              {[...follows.data.companies].sort(byName).map((company) => (
                <CheckRow key={company.id} name={company.name} on toggle={() => toggle.mutate({ kind: "companies", item: company, on: false })} />
              ))}
            </>
          )}
          <h2 className="title list-title">Consoles actuelles</h2>
          {CURRENT_PLATFORMS.map((id) => platforms.data.find((p) => p.id === id)).filter((p): p is Platform => !!p).map(row)}
          <h2 className="title list-title">Autres consoles</h2>
          {platforms.data.filter((p) => !CURRENT_PLATFORMS.includes(p.id)).sort(byName).map(row)}
        </>
      );
    }
  }

  return <>{body}</>;
}

/** Studios et consoles suivis, avec le choix des consoles. */
export function FollowsSettings() {
  const [text, setText] = useState("");
  return (
    <Page title="Suivis">
      <PlatformSearch text={text} onChange={setText} />
      <PlatformList text={text} withStudios />
    </Page>
  );
}

function CheckRow({ name, on, toggle }: { name: string; on: boolean; toggle: () => void }) {
  return (
    <button className="settings-row" role="checkbox" aria-checked={on} onClick={toggle}>
      <span className="headline" style={{ textAlign: "left" }}>{name}</span>
      <span className={`check-box${on ? " on" : ""}`} aria-hidden>
        {on && <Check size={16} strokeWidth={3} />}
      </span>
    </button>
  );
}

function Switch({ label, note, on, disabled, onChange }: { label: string; note?: string; on: boolean; disabled?: boolean; onChange: (on: boolean) => void }) {
  return (
    <button className="switch-row" role="switch" aria-checked={on} disabled={disabled} onClick={() => onChange(!on)}>
      <span className="stack" style={{ gap: 2, textAlign: "left" }}>
        <span className="headline">{label}</span>
        {note && <span className="caption secondary">{note}</span>}
      </span>
      <span className={`switch${on ? " on" : ""}`} aria-hidden />
    </button>
  );
}

const RULES = [
  "Pas d'insultes, de harcèlement ni de menaces.",
  "Pas de propos haineux ou discriminatoires.",
  "Pas de contenu sexuel ou violent.",
  "Pas de spam ni de publicité.",
  "Ne te fais pas passer pour quelqu'un d'autre.",
];

/** Réglages du profil public : pseudo, visibilité, partage et comptes bloqués. */
export function ProfileSettings() {
  const me = useMe();
  const update = useUpdateMe();
  const [editsHandle, setEditsHandle] = useState(false);
  const [showsRules, setShowsRules] = useState(false);
  const [copied, setCopied] = useState(false);

  if (me.error)
    return (
      <Page title="Profil et confidentialité">
        <LoadFailure message={me.error.message} retry={() => me.refetch()} />
      </Page>
    );
  if (!me.data)
    return (
      <Page title="Profil et confidentialité">
        <Loading />
      </Page>
    );
  const profile = me.data;
  const visibility = visibilityOf(profile);
  const locked = handleLockedUntil(profile);
  const save = (change: Partial<Visibility>, acceptRules = false) =>
    update.mutate({ ...visibility, ...change, ...(acceptRules ? { accept_rules: true } : {}) });
  const url = profile.handle ? `${location.origin}/u/${profile.handle}` : "";

  const share = async () => {
    if (navigator.share) {
      await navigator.share({ url }).catch(() => {});
    } else {
      await navigator.clipboard.writeText(url);
      setCopied(true);
      setTimeout(() => setCopied(false), 2000);
    }
  };

  return (
    <Page title="Profil et confidentialité">
      <div className="stack" style={{ gap: 24 }}>
        <div className="row" style={{ justifyContent: "space-between", flexWrap: "nowrap" }}>
          <span className="stack" style={{ gap: 2 }}>
            <span className="caption secondary">Pseudo</span>
            <span className="headline">{profile.handle ? `@${profile.handle}` : "Aucun"}</span>
            {locked && (
              <span className="caption secondary">
                Modifiable à partir du {locked.toLocaleDateString("fr-FR", { day: "numeric", month: "long" })}
              </span>
            )}
          </span>
          {!locked && (
            <button className="link" onClick={() => setEditsHandle(true)}>
              Modifier
            </button>
          )}
        </div>

        {profile.public_suspended ? (
          <p className="error-text">Ton profil public a été suspendu par la modération. Pour en savoir plus, écris à l'assistance.</p>
        ) : (
          <div className="stack" style={{ gap: 4 }}>
            <Switch
              label="Rendre mon profil public"
              note="Toute personne qui a ton lien peut le voir, même sans l'app."
              on={visibility.is_public}
              disabled={update.isPending || !profile.handle}
              onChange={(on) => (on && !profile.rules_accepted ? setShowsRules(true) : save({ is_public: on }))}
            />
            <span className="caption secondary" style={{ marginTop: 16 }}>Ce que ton profil montre</span>
            <Switch label="Mes avis et mon Top" on={visibility.show_reviews} disabled={update.isPending || !profile.handle} onChange={(on) => save({ show_reviews: on })} />
            <Switch label="Mes tier lists" on={visibility.show_tier_lists} disabled={update.isPending || !profile.handle} onChange={(on) => save({ show_tier_lists: on })} />
            <Switch label="Ma collection" on={visibility.show_collection} disabled={update.isPending || !profile.handle} onChange={(on) => save({ show_collection: on })} />
          </div>
        )}
        {update.error && <p className="error-text">{update.error.message}</p>}

        {visibility.is_public && !profile.public_suspended && profile.handle && (
          <div className="stack" style={{ gap: 8 }}>
            <button className="btn-filled btn-block" onClick={share}>
              <Share size={18} aria-hidden /> {copied ? "Lien copié" : "Partager mon profil"}
            </button>
            <span className="caption secondary" style={{ userSelect: "all", wordBreak: "break-all" }}>{url}</span>
            <Link className="link" to={`/u/${profile.handle}`}>
              Voir mon profil
            </Link>
          </div>
        )}

        <div>
          <Row to="/reglages/bloques">Comptes bloqués</Row>
          <a className="link" href="/regles" style={{ display: "inline-block", marginTop: 8 }}>
            Règles de la communauté
          </a>
        </div>
      </div>

      {editsHandle && (
        <HandleDialog
          me={profile}
          title="Changer de pseudo"
          message="Ton ancien lien de profil ne fonctionnera plus, et tu ne pourras plus changer de pseudo pendant 30 jours."
          action="Enregistrer"
          onClose={() => setEditsHandle(false)}
        />
      )}

      {showsRules && (
        <Dialog title="Règles de la communauté" onClose={() => setShowsRules(false)}>
          <div className="stack" style={{ gap: 16 }}>
            <p className="secondary" style={{ margin: 0 }}>
              Ton pseudo et ce que tu choisis de montrer seront visibles par toute personne qui a ton lien.
            </p>
            <ul className="rules">
              {RULES.map((rule) => (
                <li key={rule}>
                  <X size={16} aria-hidden /> {rule}
                </li>
              ))}
            </ul>
            <p className="secondary" style={{ margin: 0 }}>
              Aucune tolérance pour ces contenus. Tout signalement est examiné sous 24 heures ; un contenu peut être retiré, un pseudo
              libéré, un profil suspendu ou un compte fermé.
            </p>
            <a className="link" href="/regles" target="_blank" rel="noreferrer">
              Lire les règles complètes
            </a>
            <button
              className="btn-filled btn-block"
              onClick={() => {
                save({ is_public: true }, true);
                setShowsRules(false);
              }}
            >
              J'accepte et je rends mon profil public
            </button>
            <button className="btn-outline btn-block neutral" onClick={() => setShowsRules(false)}>
              Annuler
            </button>
          </div>
        </Dialog>
      )}
    </Page>
  );
}

/** Champ du pseudo, avec la règle à respecter sous le champ. */
export function HandleField({ text, onChange, error, autoFocus }: { text: string; onChange: (text: string) => void; error?: string; autoFocus?: boolean }) {
  const handle = normalizeHandle(text);
  const problem = handle ? handleProblem(handle) : null;
  return (
    <>
      <Field label="Pseudo" error={error}>
        <span className="input handle-input">
          <span className="secondary" aria-hidden>@</span>
          <input
            value={text}
            maxLength={HANDLE_MAX + 1}
            placeholder="ton_pseudo"
            autoComplete="username"
            autoCapitalize="none"
            spellCheck={false}
            autoFocus={autoFocus}
            onChange={(e) => onChange(e.target.value)}
          />
        </span>
      </Field>
      <span className={`caption ${problem ? "error-text" : "secondary"}`}>
        {problem ?? `Unique. ${HANDLE_MIN} à ${HANDLE_MAX} caractères : lettres, chiffres, « _ » et « . ».`}
      </span>
    </>
  );
}

export const HANDLE_MESSAGE =
  "Il est unique et sert à partager ton profil public, si tu le souhaites. Tu pourras le changer dans les réglages.";

/** Choix du pseudo : formulaire seul, pour une fenêtre ou une page. */
export function HandleForm({ me, message, action, onSaved }: { me: Me; message: string; action: string; onSaved: () => void }) {
  const update = useUpdateMe();
  const [text, setText] = useState(me.handle ?? "");
  const handle = normalizeHandle(text);
  const canSend = !!handle && !handleProblem(handle) && handle !== me.handle && !update.isPending;
  return (
    <form
      className="stack"
      style={{ gap: 16 }}
      onSubmit={(e) => {
        e.preventDefault();
        if (canSend) update.mutate({ handle }, { onSuccess: onSaved });
      }}
    >
      <p className="secondary" style={{ margin: 0 }}>{message}</p>
      <HandleField text={text} onChange={setText} autoFocus />
      {update.error && <p className="error-text">{update.error.message}</p>}
      <button className="btn-filled btn-block" disabled={!canSend}>
        {action}
      </button>
    </form>
  );
}

/** Choix du pseudo dans une fenêtre. Obligatoire (`required`) pour un compte qui n'en a pas. */
export function HandleDialog({
  me,
  title = "Choisis ton pseudo",
  message = HANDLE_MESSAGE,
  action = "Valider",
  required = false,
  onClose,
}: {
  me: Me;
  title?: string;
  message?: string;
  action?: string;
  required?: boolean;
  onClose: () => void;
}) {
  return (
    <Dialog title={title} onClose={onClose} dismissible={!required}>
      <HandleForm me={me} message={message} action={action} onSaved={onClose} />
    </Dialog>
  );
}

/** Comptes bloqués, à débloquer. */
export function BlockedAccounts() {
  const blocked = useQuery({ queryKey: ["blocks"], queryFn: () => api<{ handle: string }[]>("blocks"), staleTime: 0 });
  const [error, setError] = useState("");
  const unblock = async (handle: string) => {
    setError("");
    try {
      await api(`blocks/${encodeURIComponent(handle)}`, { method: "DELETE" });
      blocked.refetch();
    } catch (e) {
      setError((e as Error).message);
    }
  };
  return (
    <Page title="Comptes bloqués" fallback="/reglages/profil">
      {error && <p className="error-text">{error}</p>}
      {blocked.error ? (
        <LoadFailure message={blocked.error.message} retry={() => blocked.refetch()} />
      ) : !blocked.data ? (
        <Loading />
      ) : blocked.data.length === 0 ? (
        <EmptyState title="Personne n'est bloqué" message="Bloque quelqu'un depuis le bouton ⋯ de son profil." />
      ) : (
        blocked.data.map(({ handle }) => (
          <div key={handle} className="settings-row">
            <span className="headline">@{handle}</span>
            <button className="link" onClick={() => unblock(handle)}>
              Débloquer
            </button>
          </div>
        ))
      )}
    </Page>
  );
}
