import { useQuery } from "@tanstack/react-query";
import { Check, ChevronDown, ChevronUp, LibraryBig, Plus, Square, SquareCheck } from "lucide-react";
import { useMemo, useState } from "react";
import { useLocation, useParams } from "react-router-dom";
import { Back } from "../components/Back";
import { EmptyState, GameLink } from "../components/GameList";
import { Cover, Dialog, LoadFailure, Loading, Segmented } from "../components/ui";
import { api } from "../lib/api";
import { useAuth } from "../lib/auth";
import { Batch } from "../lib/batch";
import { useFollows, useToggleFollow } from "../lib/follows";
import { useCollection, useSaveItems } from "../lib/library";
import { counted, formatLabel, shortName, STATUSES, statusGameLabel, type CollectionItem, type Company, type Format, type Game } from "../lib/types";

type Answer = { id: number; name: string; developer?: boolean; publisher?: boolean; games: Game[] };

/** Page studio (avec le bouton Suivre) ou page licence. */
export function Catalog({ kind }: { kind: "studio" | "licence" }) {
  const id = Number(useParams().id);
  const given = (useLocation().state as { name?: string } | null)?.name;
  const page = useQuery({
    queryKey: [kind, id],
    queryFn: () => api<Answer>(`${kind === "studio" ? "companies" : "franchises"}/${id}`),
  });
  const collection = useCollection();
  const save = useSaveItems();
  const { state, requireAccount } = useAuth();
  const [selection, setSelection] = useState<Set<number>>(new Set());
  const [showsBatch, setShowsBatch] = useState(false);

  const owned = useMemo(() => {
    const map = new Map<number, Set<number>>();
    for (const item of collection.data ?? []) {
      if (!map.has(item.game.id)) map.set(item.game.id, new Set());
      map.get(item.game.id)!.add(item.platform.id);
    }
    return map;
  }, [collection.data]);

  const answer = page.data;
  const title = answer?.name ?? given ?? "";
  const role = answer && roleLabel(answer);
  const games = answer?.games ?? [];
  const toggle = (game: Game) =>
    requireAccount("Connecte-toi pour ajouter ces jeux à ta collection.") &&
    setSelection((old) => {
      const next = new Set(old);
      if (!next.delete(game.id)) next.add(game.id);
      return next;
    });

  return (
    <div className="screen">
      <div className="content-narrow">
        <Back fallback="/recherche" />
        <h1 className="large-title">{title}</h1>
        {kind === "studio" && (
          <div className="stack" style={{ gap: 12, margin: "8px 0 16px" }}>
            {role && <span className="secondary">{role}</span>}
            <FollowButton company={{ id, name: title, logo_image_id: "" }} />
          </div>
        )}
        {page.error || collection.error ? (
          <LoadFailure message={(page.error ?? collection.error)!.message} retry={() => (page.refetch(), collection.refetch())} />
        ) : !answer || (state === "signedIn" && !collection.data) ? (
          <Loading />
        ) : games.length === 0 ? (
          <EmptyState title="Aucun jeu" message="IGDB ne liste pas encore de jeu ici." />
        ) : (
          <>
            <h2 className="title" style={{ marginTop: 12 }}>{counted(games.length, "jeu", "jeux")}</h2>
            <div className="row" style={{ gap: 20 }}>
              {/* Les jeux déjà possédés restent de côté : on peut toujours les cocher un par un. */}
              <button className="link" onClick={() => setSelection(new Set([...selection, ...games.filter((g) => !owned.has(g.id)).map((g) => g.id)]))}>
                Tout sélectionner
              </button>
              <button className="link" disabled={!selection.size} onClick={() => setSelection(new Set())}>
                Tout désélectionner
              </button>
            </div>
            {games.map((game) => {
              const isOn = selection.has(game.id);
              const copies = owned.get(game.id);
              const names = copies && [...new Set((collection.data ?? []).filter((i) => i.game.id === game.id).map((i) => shortName(i.platform)))].sort();
              return (
                <div key={game.id} className="row" style={{ flexWrap: "nowrap", gap: 4, borderBottom: "1px solid var(--separator)" }}>
                  <button className={`checkbox${isOn ? " on" : ""}`} onClick={() => toggle(game)} aria-label={`Sélectionner ${game.name}`} aria-pressed={isOn}>
                    {isOn ? <SquareCheck size={22} /> : <Square size={22} />}
                  </button>
                  <div style={{ flex: 1, minWidth: 0 }}>
                    <GameLink game={game}>
                      {names && (
                        <span className="caption accent row" style={{ gap: 6 }}>
                          <LibraryBig size={14} aria-hidden /> Dans ta collection : {names.join(", ")}
                        </span>
                      )}
                    </GameLink>
                  </div>
                </div>
              );
            })}
            {selection.size > 0 && (
              <div className="sticky-bar">
                <button className="btn-filled btn-block" onClick={() => setShowsBatch(true)}>
                  Ajouter {counted(selection.size, "jeu", "jeux")} à ma collection
                </button>
              </div>
            )}
          </>
        )}
      </div>
      {showsBatch && (
        <BatchForm
          games={games.filter((g) => selection.has(g.id))}
          owned={owned}
          onClose={() => setShowsBatch(false)}
          add={(items) => {
            setSelection((old) => new Set([...old].filter((id) => !items.some((i) => i.game.id === id))));
            save.mutate(items);
          }}
        />
      )}
    </div>
  );
}

function roleLabel(answer: Answer) {
  if (answer.developer && answer.publisher) return "Développeur et éditeur";
  if (answer.developer) return "Développeur";
  if (answer.publisher) return "Éditeur";
  return null;
}

function FollowButton({ company }: { company: Company }) {
  const follows = useFollows();
  const toggle = useToggleFollow();
  const { state, requireAccount } = useAuth();
  const isOn = follows.data?.companies.some((c) => c.id === company.id) ?? false;
  return (
    <button
      className={`follow-btn${isOn ? " on" : ""}`}
      disabled={(state === "signedIn" && !follows.data) || toggle.isPending}
      aria-pressed={isOn}
      aria-label={`Suivre ${company.name}`}
      onClick={() =>
        requireAccount(`Connecte-toi pour suivre ${company.name} et voir ses sorties dans ton Planning.`) &&
        toggle.mutate({ kind: "companies", item: company, on: !isOn })
      }
    >
      {isOn ? <Check size={18} aria-hidden /> : <Plus size={18} aria-hidden />} {isOn ? "Suivi" : "Suivre"}
    </button>
  );
}

/** Réglages du lot, puis ajustements jeu par jeu. */
function BatchForm({
  games,
  owned,
  onClose,
  add,
}: {
  games: Game[];
  owned: Map<number, Set<number>>;
  onClose: () => void;
  add: (items: CollectionItem[]) => void;
}) {
  const [batch, setBatch] = useState(() => new Batch(games, owned));
  const [expanded, setExpanded] = useState<number | null>(null);
  const missing = batch.missing;
  const readyCount = games.length - missing.length;
  const isReady = readyCount > 0 && (batch.platform !== null || missing.length === 0);
  const formats: [Format, string][] = [
    ["physique", formatLabel.physique],
    ["digital", formatLabel.digital],
  ];
  const statuses = STATUSES.map((s) => [s, statusGameLabel[s]] as [typeof s, string]);

  return (
    <Dialog title={`Ajouter ${counted(games.length, "jeu", "jeux")}`} onClose={onClose}>
      <div className="stack" style={{ gap: 22 }}>
        <section className="stack" style={{ gap: 10 }}>
          <h3 className="headline" style={{ margin: 0 }}>Plateforme</h3>
          <div className="chips">
            {batch.platforms.map(({ platform, count }) => (
              <button
                key={platform.id}
                className={`chip${batch.platform?.id === platform.id ? " on" : ""}`}
                aria-pressed={batch.platform?.id === platform.id}
                onClick={() => setBatch(batch.with({ platform }))}
              >
                {shortName(platform)} ({count})
              </button>
            ))}
          </div>
        </section>
        <section className="stack" style={{ gap: 10 }}>
          <h3 className="headline" style={{ margin: 0 }}>Format</h3>
          <Segmented options={formats} value={batch.format} onChange={(format) => setBatch(batch.with({ format }))} label="Format" />
        </section>
        <section className="stack" style={{ gap: 10 }}>
          <h3 className="headline" style={{ margin: 0 }}>Statut</h3>
          <Segmented options={statuses} value={batch.status} onChange={(status) => setBatch(batch.with({ status }))} label="Statut" />
        </section>
        <div className="stack" style={{ gap: 4 }}>
          <h3 className="title2">Jeu par jeu</h3>
          {batch.platform && missing.length > 0 && (
            <p className="secondary" style={{ margin: 0 }}>
              Plateforme à choisir pour {counted(missing.length, "jeu", "jeux")}. Sans ce choix, seuls les autres sont ajoutés.
            </p>
          )}
        </div>
        <div>
          {games.map((game) => {
            const isOpen = expanded === game.id;
            const platform = batch.platformFor(game);
            const options = batch.options(game);
            return (
              <div key={game.id} className="stack" style={{ gap: 12, padding: "10px 0", borderBottom: "1px solid var(--separator)" }}>
                <button className="row" style={{ flexWrap: "nowrap", textAlign: "left" }} onClick={() => setExpanded(isOpen ? null : game.id)} aria-expanded={isOpen}>
                  <div style={{ width: 40, flex: "none" }}>
                    <Cover game={game} size="cover_small_2x" />
                  </div>
                  <span className="stack spacer" style={{ gap: 2 }}>
                    <span className="headline">{game.name}</span>
                    {platform ? (
                      <span className="caption secondary">
                        {shortName(platform)}, {formatLabel[batch.formatFor(game)].toLowerCase()}, {statusGameLabel[batch.statusFor(game)].toLowerCase()}
                      </span>
                    ) : options.length ? (
                      <span className="caption accent">Plateforme à choisir</span>
                    ) : (
                      <span className="caption secondary">
                        {game.platforms.length ? "Déjà possédé sur toutes ses plateformes" : "Aucune plateforme connue"}
                      </span>
                    )}
                  </span>
                  {isOpen ? <ChevronUp size={18} className="secondary" /> : <ChevronDown size={18} className="secondary" />}
                </button>
                {isOpen && (
                  <>
                    {options.length > 0 && (
                      <div className="chips">
                        {options.map((p) => (
                          <button
                            key={p.id}
                            className={`chip${platform?.id === p.id ? " on" : ""}`}
                            onClick={() => setBatch(batch.with({}, [game.id, { platform: p }]))}
                          >
                            {shortName(p)}
                          </button>
                        ))}
                      </div>
                    )}
                    <Segmented options={formats} value={batch.formatFor(game)} onChange={(f) => setBatch(batch.with({}, [game.id, { format: f }]))} label={`Format, ${game.name}`} />
                    <Segmented options={statuses} value={batch.statusFor(game)} onChange={(s) => setBatch(batch.with({}, [game.id, { status: s }]))} label={`Statut, ${game.name}`} />
                  </>
                )}
              </div>
            );
          })}
        </div>
        <button
          className="btn-filled btn-block"
          disabled={!isReady}
          onClick={() => {
            add(batch.items);
            onClose();
          }}
        >
          {isReady ? `Ajouter ${counted(readyCount, "jeu", "jeux")}` : "Choisis une plateforme"}
        </button>
      </div>
    </Dialog>
  );
}

