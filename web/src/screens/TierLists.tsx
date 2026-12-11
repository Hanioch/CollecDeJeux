import {
  DndContext,
  DragOverlay,
  MouseSensor,
  pointerWithin,
  TouchSensor,
  useDraggable,
  useDroppable,
  useSensor,
  useSensors,
  type CollisionDetection,
  type DragEndEvent,
} from "@dnd-kit/core";
import { Check, ChevronRight, CircleEllipsis, CirclePlus, Plus, Search as SearchIcon } from "lucide-react";
import { useMemo, useState } from "react";
import { Link, useNavigate, useParams } from "react-router-dom";
import { Back } from "../components/Back";
import { Confirm } from "../components/Confirm";
import { EmptyState } from "../components/GameList";
import { Cover, Dialog, LoadFailure, Loading } from "../components/ui";
import { ownedGames, useCollection, useDeleteTierList, useSaveTierList, useTierLists } from "../lib/library";
import { allGames, keeping, moveGame, newTierList, rankedCount, removeGame, renamed, resetAll, selectGames } from "../lib/tierList";
import { counted, shortName, TIER_COLORS, TIER_NAME_MAX, TIER_TITLE_MAX, type Game, type Platform, type TierList } from "../lib/types";

/** Mes tier lists, avec de quoi en créer une. */
export function TierListsSection() {
  const lists = useTierLists();
  const collection = useCollection();
  const save = useSaveTierList();
  const navigate = useNavigate();
  const [creates, setCreates] = useState(false);
  const failed = lists.error ?? collection.error;
  if (failed) return <LoadFailure message={failed.message} retry={() => (lists.refetch(), collection.refetch())} />;
  if (!lists.data || !collection.data) return <Loading />;
  const owned = new Set(collection.data.map((i) => i.game.id));
  if (!owned.size)
    return <EmptyState title="Pas encore de jeux à classer" message="Ajoute des jeux à ta collection pour faire une tier list." />;

  return (
    <div className="stack" style={{ gap: 14 }}>
      <button className="btn-filled review btn-block" onClick={() => setCreates(true)}>
        <Plus size={18} aria-hidden /> Nouvelle tier list
      </button>
      {lists.data.length === 0 && (
        <p className="secondary" style={{ margin: 0 }}>
          Choisis des jeux de ta collection, par licence ou par console, et range-les du rang S au rang D.
        </p>
      )}
      {lists.data.map((raw) => {
        const list = keeping(raw, owned);
        const ranked = rankedCount(list);
        return (
          <Link key={list.id} to={`/avis/tier/${list.id}`} className="card stack tier-card" style={{ gap: 10 }}>
            <span className="row" style={{ flexWrap: "nowrap" }}>
              <span className="headline spacer clamp2">{list.title}</span>
              <span className="caption secondary">
                {ranked}/{allGames(list).length} {ranked > 1 ? "classés" : "classé"}
              </span>
              <ChevronRight size={18} className="secondary" aria-hidden />
            </span>
            {/* Aperçu : un ruban de couleur par rang, avec ses premières jaquettes. */}
            <span className="stack" style={{ gap: 3 }} aria-hidden>
              {list.tiers.map((tier, i) => (
                <span key={i} className="row" style={{ gap: 4, flexWrap: "nowrap" }}>
                  <span className="tier-chip" style={{ background: TIER_COLORS[i % TIER_COLORS.length] }}>{tier.name}</span>
                  {tier.games.slice(0, 8).map((game) => (
                    <span key={game.id} style={{ width: 19, flex: "none" }}>
                      <Cover game={{ ...game, name: "" }} size="cover_small" />
                    </span>
                  ))}
                </span>
              ))}
            </span>
          </Link>
        );
      })}
      {creates && (
        <TierListForm
          onClose={() => setCreates(false)}
          onDone={(list) => {
            save.mutate(list);
            navigate(`/avis/tier/${list.id}`);
          }}
        />
      )}
    </div>
  );
}

/** Création d'une tier list, ou choix de ses jeux : titre, puis jeux de la collection à cocher. */
function TierListForm({ existing, onDone, onClose }: { existing?: TierList; onDone: (list: TierList) => void; onClose: () => void }) {
  const collection = useCollection();
  const items = collection.data ?? [];
  const owned = useMemo(() => ownedGames(items), [items]);
  const [title, setTitle] = useState(existing?.title ?? "");
  const [selected, setSelected] = useState(() => new Set(existing ? allGames(existing).map((g) => g.id) : []));
  const [platformId, setPlatformId] = useState<number | null>(null);
  const [query, setQuery] = useState("");

  // Consoles de la collection, la plus fournie d'abord.
  const platforms = useMemo(() => {
    const groups = new Map<number, { platform: Platform; games: Set<number> }>();
    for (const item of items) {
      const group = groups.get(item.platform.id) ?? { platform: item.platform, games: new Set<number>() };
      group.games.add(item.game.id);
      groups.set(item.platform.id, group);
    }
    return [...groups.values()].sort((a, b) => b.games.size - a.games.size || a.platform.name.localeCompare(b.platform.name));
  }, [items]);

  const needle = query.trim().toLocaleLowerCase("fr");
  const onPlatform = platformId === null ? null : platforms.find((p) => p.platform.id === platformId)?.games;
  const visible = owned.filter((g) => (!onPlatform || onPlatform.has(g.id)) && (!needle || g.name.toLocaleLowerCase("fr").includes(needle)));
  const visibleIds = visible.map((g) => g.id);
  const allChosen = visibleIds.length > 0 && visibleIds.every((id) => selected.has(id));
  const trimmed = title.trim();

  const done = () => {
    const chosen = owned.filter((g) => selected.has(g.id));
    const base = existing ? renamed(existing, { title: trimmed }) : newTierList(trimmed);
    onDone(selectGames(base, chosen));
    onClose();
  };

  return (
    <Dialog title={existing ? "Jeux de la tier list" : "Nouvelle tier list"} onClose={onClose}>
      <div className="stack" style={{ gap: 20 }}>
        <label className="stack" style={{ gap: 10 }}>
          <span className="headline">Titre</span>
          <input
            className="input"
            placeholder="Jeux Nintendo, Mes RPG…"
            maxLength={TIER_TITLE_MAX}
            value={title}
            onChange={(e) => setTitle(e.target.value)}
            aria-label="Titre de la tier list"
          />
        </label>
        <section className="stack" style={{ gap: 10 }}>
          <span className="headline">Jeux</span>
          <label className="search-field">
            <SearchIcon size={18} className="secondary" aria-hidden />
            <input type="text" placeholder="Filtrer par titre" aria-label="Filtrer par titre" value={query} onChange={(e) => setQuery(e.target.value)} />
          </label>
          {platforms.length > 1 && (
            <div className="chips">
              <button className={`chip${platformId === null ? " on" : ""}`} onClick={() => setPlatformId(null)}>
                Toutes
              </button>
              {platforms.map(({ platform }) => (
                <button key={platform.id} className={`chip${platformId === platform.id ? " on" : ""}`} onClick={() => setPlatformId(platform.id)}>
                  {shortName(platform)}
                </button>
              ))}
            </div>
          )}
          <div className="row" style={{ justifyContent: "space-between" }}>
            <span className="caption secondary">{counted(selected.size, "jeu choisi", "jeux choisis")}</span>
            <button
              className="link"
              disabled={!visibleIds.length}
              onClick={() =>
                setSelected((old) => {
                  const next = new Set(old);
                  for (const id of visibleIds) allChosen ? next.delete(id) : next.add(id);
                  return next;
                })
              }
            >
              {allChosen ? "Tout décocher" : "Tout cocher"}
            </button>
          </div>
          {visible.length === 0 ? (
            <p className="secondary" style={{ textAlign: "center" }}>Aucun jeu ne correspond.</p>
          ) : (
            <div className="pick-grid">
              {visible.map((game) => {
                const isOn = selected.has(game.id);
                return (
                  <button
                    key={game.id}
                    className={`pick${isOn ? " on" : ""}`}
                    aria-pressed={isOn}
                    aria-label={game.name}
                    onClick={() =>
                      setSelected((old) => {
                        const next = new Set(old);
                        if (!next.delete(game.id)) next.add(game.id);
                        return next;
                      })
                    }
                  >
                    <span className="pick-cover">
                      <Cover game={game} />
                      <span className="pick-check">{isOn && <Check size={14} strokeWidth={3} />}</span>
                    </span>
                    <span className="caption clamp2">{game.name}</span>
                  </button>
                );
              })}
            </div>
          )}
        </section>
        <button className="btn-filled review btn-block" disabled={!trimmed || (!existing && selected.size === 0)} onClick={done}>
          {existing ? `Valider · ${counted(selected.size, "jeu", "jeux")}` : `Créer avec ${counted(selected.size, "jeu", "jeux")}`}
        </button>
      </div>
    </Dialog>
  );
}

const UNRANKED = "u";
const zoneId = (tier: number | null) => (tier === null ? UNRANKED : `t${tier}`);
/** Déposé sur une jaquette, le jeu se place juste avant elle ; sinon, à la fin du rang. */
const collision: CollisionDetection = (args) => {
  const hits = pointerWithin(args);
  const cover = hits.find((h) => String(h.id).startsWith("c"));
  return cover ? [cover] : hits.filter((h) => !String(h.id).startsWith("c")).slice(0, 1);
};

/** Une tier list : on fait glisser les jaquettes d'un rang à l'autre, ou vers « À classer ». */
export function TierListScreen() {
  const id = useParams().id!;
  const lists = useTierLists();
  const collection = useCollection();
  const save = useSaveTierList();
  const remove = useDeleteTierList();
  const navigate = useNavigate();
  const [dragged, setDragged] = useState<Game | null>(null);
  const [picked, setPicked] = useState<{ game: Game; tier: number | null } | null>(null);
  const [renaming, setRenaming] = useState<{ kind: "title" } | { kind: "tier"; index: number } | null>(null);
  const [showsMenu, setShowsMenu] = useState(false);
  const [choosesGames, setChoosesGames] = useState(false);
  const [confirmsDeletion, setConfirmsDeletion] = useState(false);
  const sensors = useSensors(
    useSensor(MouseSensor, { activationConstraint: { distance: 6 } }),
    // Sur un écran tactile : maintenir, puis glisser. Un simple glissé fait défiler la page.
    useSensor(TouchSensor, { activationConstraint: { delay: 250, tolerance: 8 } }),
  );

  const failed = lists.error ?? collection.error;
  if (failed)
    return (
      <div className="screen">
        <Back fallback="/avis?mode=tier" />
        <LoadFailure message={failed.message} retry={() => (lists.refetch(), collection.refetch())} />
      </div>
    );
  if (!lists.data || !collection.data)
    return (
      <div className="screen">
        <Back fallback="/avis?mode=tier" />
        <Loading />
      </div>
    );
  const raw = lists.data.find((l) => l.id === id);
  if (!raw)
    return (
      <div className="screen">
        <Back fallback="/avis?mode=tier" />
        <EmptyState title="Tier list introuvable" message="Elle a été supprimée." />
      </div>
    );
  // La liste telle qu'affichée : sans les jeux sortis de la collection depuis.
  const list = keeping(raw, new Set(collection.data.map((i) => i.game.id)));
  const games = allGames(list);
  const tierOf = (gameId: number) => {
    const index = list.tiers.findIndex((t) => t.games.some((g) => g.id === gameId));
    return index < 0 ? null : index;
  };

  const onDragEnd = ({ active, over }: DragEndEvent) => {
    setDragged(null);
    const game = games.find((g) => `g${g.id}` === active.id);
    if (!game || !over) return;
    const target = String(over.id);
    let next: TierList;
    if (target.startsWith("c")) {
      const before = Number(target.slice(1));
      next = moveGame(list, game, tierOf(before), before);
    } else {
      next = moveGame(list, game, target === UNRANKED ? null : Number(target.slice(1)));
    }
    if (next !== list) save.mutate(next);
  };

  return (
    <div className="screen">
      <div className="tier-page">
        <Back fallback="/avis?mode=tier" />
        <div className="row" style={{ justifyContent: "space-between", flexWrap: "nowrap" }}>
          <h1 className="large-title clamp2">{list.title}</h1>
          <button className="icon-btn" onClick={() => setShowsMenu(true)} aria-label="Options de la tier list">
            <CircleEllipsis size={22} color="var(--collection)" />
          </button>
        </div>
        <p className="caption secondary" style={{ margin: "4px 0 16px" }}>
          Fais glisser une jaquette (sur écran tactile : maintiens-la d'abord), ou touche-la pour choisir son rang.
        </p>
        {games.length === 0 ? (
          <div className="stack" style={{ alignItems: "center" }}>
            <EmptyState title="Aucun jeu dans cette tier list" message="Choisis les jeux de ta collection à classer." />
            <button className="btn-filled review" onClick={() => setChoosesGames(true)}>
              Choisir les jeux
            </button>
          </div>
        ) : (
          <DndContext
            sensors={sensors}
            collisionDetection={collision}
            onDragStart={({ active }) => setDragged(games.find((g) => `g${g.id}` === active.id) ?? null)}
            onDragCancel={() => setDragged(null)}
            onDragEnd={onDragEnd}
          >
            <div className="stack" style={{ gap: 6 }}>
              {list.tiers.map((tier, index) => (
                <div key={index} className="tier-row">
                  <button
                    className="tier-label"
                    style={{ background: TIER_COLORS[index % TIER_COLORS.length], fontSize: tier.name.length > 3 ? 13 : 22 }}
                    onClick={() => setRenaming({ kind: "tier", index })}
                    aria-label={`Rang ${tier.name}, renommer`}
                  >
                    {tier.name}
                  </button>
                  <Zone tier={index} games={tier.games} onPick={(game) => setPicked({ game, tier: index })} />
                </div>
              ))}
            </div>
            <div className="row" style={{ justifyContent: "space-between", margin: "26px 0 8px" }}>
              <h2 className="headline" style={{ margin: 0 }}>À classer · {list.unranked.length}</h2>
              <button className="link" onClick={() => setChoosesGames(true)} aria-label="Ajouter ou retirer des jeux">
                <CirclePlus size={18} aria-hidden /> Jeux
              </button>
            </div>
            <Zone tier={null} games={list.unranked} onPick={(game) => setPicked({ game, tier: null })} empty="Tous les jeux sont classés." />
            <DragOverlay>{dragged && <div className="tier-cover dragging"><Cover game={dragged} /></div>}</DragOverlay>
          </DndContext>
        )}
      </div>

      {picked && (
        <Dialog title={picked.game.name} onClose={() => setPicked(null)}>
          <div className="stack">
            <div className="chips">
              {list.tiers.map((tier, index) =>
                index === picked.tier ? null : (
                  <button
                    key={index}
                    className="chip"
                    style={{ background: TIER_COLORS[index % TIER_COLORS.length], color: "var(--on-accent)" }}
                    onClick={() => (save.mutate(moveGame(list, picked.game, index)), setPicked(null))}
                  >
                    Placer en {tier.name}
                  </button>
                ),
              )}
            </div>
            {picked.tier !== null && (
              <button className="btn-outline btn-block" onClick={() => (save.mutate(moveGame(list, picked.game, null)), setPicked(null))}>
                Remettre à classer
              </button>
            )}
            <Link className="btn-outline btn-block" to={`/jeu/${picked.game.id}`} state={{ game: picked.game }}>
              Voir la fiche
            </Link>
            <button className="link danger" style={{ alignSelf: "center" }} onClick={() => (save.mutate(removeGame(list, picked.game.id)), setPicked(null))}>
              Retirer de la tier list
            </button>
          </div>
        </Dialog>
      )}

      {renaming && (
        <RenameDialog
          title={renaming.kind === "title" ? "Renommer la tier list" : "Renommer le rang"}
          label={renaming.kind === "title" ? "Titre" : "Nom du rang"}
          initial={renaming.kind === "title" ? list.title : list.tiers[renaming.index].name}
          max={renaming.kind === "title" ? TIER_TITLE_MAX : TIER_NAME_MAX}
          onClose={() => setRenaming(null)}
          onSave={(value) => save.mutate(renamed(list, renaming.kind === "title" ? { title: value } : { tier: [renaming.index, value] }))}
        />
      )}

      {showsMenu && (
        <Dialog title="Options" onClose={() => setShowsMenu(false)}>
          <div className="stack">
            <button className="btn-outline btn-block" onClick={() => (setShowsMenu(false), setChoosesGames(true))}>
              Ajouter ou retirer des jeux
            </button>
            <button className="btn-outline btn-block" onClick={() => (setShowsMenu(false), setRenaming({ kind: "title" }))}>
              Renommer la tier list
            </button>
            <button className="btn-outline btn-block" onClick={() => (setShowsMenu(false), save.mutate(resetAll(list)))}>
              Tout remettre à classer
            </button>
            <button className="btn-outline btn-block" style={{ color: "var(--wish)" }} onClick={() => (setShowsMenu(false), setConfirmsDeletion(true))}>
              Supprimer la tier list
            </button>
          </div>
        </Dialog>
      )}

      {choosesGames && <TierListForm existing={list} onDone={(next) => save.mutate(next)} onClose={() => setChoosesGames(false)} />}

      {confirmsDeletion && (
        <Confirm
          title={`Supprimer « ${list.title} » ?`}
          message="Tes jeux restent dans ta collection et gardent leurs avis."
          choices={[
            {
              label: "Supprimer la tier list",
              danger: true,
              action: () => {
                remove.mutate(list.id);
                navigate("/avis?mode=tier", { replace: true });
              },
            },
          ]}
          onClose={() => setConfirmsDeletion(false)}
        />
      )}
    </div>
  );
}

function Zone({ tier, games, onPick, empty }: { tier: number | null; games: Game[]; onPick: (game: Game) => void; empty?: string }) {
  const { setNodeRef, isOver } = useDroppable({ id: zoneId(tier) });
  return (
    <div ref={setNodeRef} className={`tier-zone${isOver ? " over" : ""}`}>
      {games.map((game) => (
        <DraggableCover key={game.id} game={game} onPick={() => onPick(game)} />
      ))}
      {games.length === 0 && empty && <span className="caption secondary" style={{ margin: "auto" }}>{empty}</span>}
    </div>
  );
}

function DraggableCover({ game, onPick }: { game: Game; onPick: () => void }) {
  const drag = useDraggable({ id: `g${game.id}` });
  const drop = useDroppable({ id: `c${game.id}` });
  return (
    <button
      ref={(node) => {
        drag.setNodeRef(node);
        drop.setNodeRef(node);
      }}
      className={`tier-cover${drag.isDragging ? " ghost" : ""}${drop.isOver && !drag.isDragging ? " before" : ""}`}
      onClick={onPick}
      aria-label={`${game.name}, choisir son rang`}
      {...drag.listeners}
      {...drag.attributes}
      aria-roledescription="jaquette déplaçable"
    >
      <Cover game={game} size="cover_small_2x" />
    </button>
  );
}

function RenameDialog({
  title,
  label,
  initial,
  max,
  onClose,
  onSave,
}: {
  title: string;
  label: string;
  initial: string;
  max: number;
  onClose: () => void;
  onSave: (value: string) => void;
}) {
  const [value, setValue] = useState(initial);
  const trimmed = value.trim();
  return (
    <Dialog title={title} onClose={onClose}>
      <form
        className="stack"
        onSubmit={(e) => {
          e.preventDefault();
          if (!trimmed) return;
          onSave(trimmed.slice(0, max));
          onClose();
        }}
      >
        <input className="input" aria-label={label} maxLength={max} value={value} onChange={(e) => setValue(e.target.value)} onFocus={(e) => e.currentTarget.select()} autoFocus />
        <button className="btn-filled btn-block" disabled={!trimmed}>
          Renommer
        </button>
      </form>
    </Dialog>
  );
}
