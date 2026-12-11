import { useQuery } from "@tanstack/react-query";
import { ChevronRight, Search as SearchIcon, X } from "lucide-react";
import { useEffect, useState } from "react";
import { Link, useSearchParams } from "react-router-dom";
import { EmptyState, GameList, useNearScreen } from "../components/GameList";
import { ScreenHeader } from "../components/Layout";
import { Cover, LoadFailure, Loading, Segmented } from "../components/ui";
import { api } from "../lib/api";
import { apiPath, CATEGORY_ROWS, PLATFORM_ROWS, type DiscoverRow } from "../lib/discover";
import { handleProblem, normalizeHandle } from "../lib/handle";
import { useGamePages } from "../lib/pager";
import type { Company, Named } from "../lib/types";

type Mode = "jeux" | "genre" | "studio" | "profil";
const MODES: [Mode, string][] = [
  ["jeux", "Jeux"],
  ["genre", "Genre"],
  ["studio", "Studio"],
  ["profil", "Profil"],
];
const PROMPTS: Record<Mode, string> = {
  jeux: "Titre d'un jeu",
  genre: "Filtrer les genres",
  studio: "Nom d'un studio",
  profil: "Pseudo exact",
};

/** Attend une pause dans la frappe. */
function useDebounced(value: string, delay = 350) {
  const [debounced, setDebounced] = useState(value);
  useEffect(() => {
    const timer = setTimeout(() => setDebounced(value), delay);
    return () => clearTimeout(timer);
  }, [value, delay]);
  return debounced;
}

export function Search() {
  // Mode et texte dans l'adresse : le retour depuis une fiche retrouve la recherche.
  // Le champ a son propre état ; l'adresse le suit, sans être relue à chaque touche.
  const [params, setParams] = useSearchParams();
  const [mode, setMode] = useState<Mode>(() =>
    MODES.some(([m]) => m === params.get("mode")) ? (params.get("mode") as Mode) : "jeux",
  );
  const [text, setText] = useState(() => params.get("q") ?? "");
  const query = useDebounced(text.trim());

  useEffect(() => {
    const search = new URLSearchParams();
    if (mode !== "jeux") search.set("mode", mode);
    if (query) search.set("q", query);
    setParams(search, { replace: true });
  }, [mode, query, setParams]);

  const update = (next: { mode?: Mode; q?: string }) => {
    if (next.mode && next.mode !== mode) {
      setMode(next.mode);
      setText("");
    }
    if (next.q !== undefined) setText(next.q);
  };

  return (
    <div className="screen">
      <ScreenHeader title="Recherche" />
      <div className="stack content-narrow" style={{ gap: 12, marginBottom: 20 }}>
        <label className="search-field">
          <SearchIcon size={18} className="secondary" aria-hidden />
          <input
            type="text"
            enterKeyHint="search"
            aria-label={PROMPTS[mode]}
            placeholder={PROMPTS[mode]}
            value={text}
            autoComplete="off"
            onChange={(e) => update({ q: e.target.value })}
          />
          {text && (
            <button className="icon-btn" style={{ width: 32, height: 32 }} onClick={() => update({ q: "" })} aria-label="Effacer">
              <X size={16} />
            </button>
          )}
        </label>
        <Segmented options={MODES} value={mode} onChange={(m) => update({ mode: m })} label="Chercher parmi" />
      </div>
      {mode === "jeux" && (query ? <GameResults query={query} /> : <Discover />)}
      {mode === "genre" && <Genres filter={text.trim()} />}
      {mode === "studio" && <Studios query={query} />}
      {mode === "profil" && <Profile text={text} />}
    </div>
  );
}

function GameResults({ query }: { query: string }) {
  const pager = useGamePages("search/games", { q: query });
  return (
    <div className="content-narrow">
      <GameList pager={pager} emptyTitle="Aucun jeu trouvé" emptyMessage="Vérifie l'orthographe ou essaie un mot du titre." />
    </div>
  );
}

function NameRow({ to, name, state }: { to: string; name: string; state?: unknown }) {
  return (
    <Link className="name-row" to={to} state={state}>
      {name}
      <ChevronRight size={18} className="secondary" aria-hidden />
    </Link>
  );
}

function Genres({ filter }: { filter: string }) {
  const genres = useQuery({ queryKey: ["genres"], queryFn: () => api<Named[]>("genres"), staleTime: Infinity });
  if (genres.error) return <LoadFailure message={genres.error.message} retry={() => genres.refetch()} />;
  if (!genres.data) return <Loading />;
  const needle = filter.toLocaleLowerCase("fr");
  const shown = genres.data.filter((g) => g.name.toLocaleLowerCase("fr").includes(needle));
  if (!shown.length) return <EmptyState title="Aucun genre trouvé" message="Essaie un autre nom." />;
  return (
    <div className="content-narrow">
      {shown.map((genre) => (
        <NameRow key={genre.id} to={`/genre/${genre.id}`} name={genre.name} state={{ name: genre.name }} />
      ))}
    </div>
  );
}

function Studios({ query }: { query: string }) {
  const studios = useQuery({
    queryKey: ["studios", query],
    enabled: query !== "",
    queryFn: () => api<{ results: Company[] }>(`search/companies?${new URLSearchParams({ q: query })}`),
  });
  if (!query) return <EmptyState title="Trouve un studio" message="Tape le nom d'un développeur ou d'un éditeur." />;
  if (studios.error) return <LoadFailure message={studios.error.message} retry={() => studios.refetch()} />;
  if (!studios.data) return <Loading />;
  if (!studios.data.results.length) return <EmptyState title="Aucun studio trouvé" message="Essaie un autre nom." />;
  return (
    <div className="content-narrow">
      {studios.data.results.map((company) => (
        <NameRow key={company.id} to={`/studio/${company.id}`} name={company.name} state={{ name: company.name }} />
      ))}
    </div>
  );
}

/** Pas de recherche côté serveur : un profil s'ouvre par son pseudo exact. */
function Profile({ text }: { text: string }) {
  const handle = normalizeHandle(text);
  if (!handle) return <EmptyState title="Trouve un profil" message="Tape le pseudo exact d'une personne dont le profil est public." />;
  const problem = handleProblem(handle);
  return (
    <div className="content-narrow">
      {problem ? <p className="secondary">{problem}</p> : <NameRow to={`/u/${handle}`} name={`Voir le profil de @${handle}`} />}
    </div>
  );
}

function Discover() {
  return (
    <div className="stack" style={{ gap: 28 }}>
      <h2 className="title">Consoles</h2>
      {PLATFORM_ROWS.map((row) => (
        <Shelf key={`${row.kind}${row.id}`} row={row} />
      ))}
      <h2 className="title">Catégories</h2>
      {CATEGORY_ROWS.map((row) => (
        <Shelf key={`${row.kind}${row.id}`} row={row} />
      ))}
    </div>
  );
}

/** Titre, lien « Tout voir » et jaquettes qui défilent de côté. La suite se charge en approchant du bout. */
function Shelf({ row }: { row: DiscoverRow }) {
  const [visible, setVisible] = useState(false);
  const appear = useNearScreen(() => setVisible(true), !visible);
  const pager = useGamePages(visible ? apiPath(row.kind, row.id) : null);
  const more = useNearScreen(() => pager.fetchNextPage(), pager.hasNextPage && !pager.isFetching && !pager.isError);
  if (pager.isSuccess && pager.games.length === 0) return null;
  return (
    <section className="stack" style={{ gap: 10 }} ref={appear}>
      <div className="row" style={{ justifyContent: "space-between" }}>
        <h3 className="headline" style={{ margin: 0 }}>{row.title}</h3>
        <Link className="link" to={`/${row.kind}/${row.id}`} state={{ name: row.title }} aria-label={`Tout voir : ${row.title}`}>
          Tout voir
        </Link>
      </div>
      <div className="discover-shelf">
        {pager.games.map((game) => (
          <Link key={game.id} to={`/jeu/${game.id}`} state={{ game }} className="discover-card" aria-label={game.name}>
            <Cover game={game} />
            <span className="name">{game.name}</span>
          </Link>
        ))}
        <div ref={more} style={{ flex: "none", width: 1 }} />
        {pager.isError ? (
          <button className="link" style={{ flex: "none" }} onClick={() => (pager.games.length ? pager.fetchNextPage() : pager.refetch())}>
            Réessayer
          </button>
        ) : (
          (pager.isFetching || !visible) && (
            <div style={{ flex: "none", width: pager.games.length ? 44 : 128, display: "grid", placeItems: "center", minHeight: 180 }}>
              <div className="spinner" />
            </div>
          )
        )}
      </div>
    </section>
  );
}
