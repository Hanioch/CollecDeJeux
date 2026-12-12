import { ArrowUpDown, BarChart3, Check, CheckCircle2, Heart, Trash2, X } from "lucide-react";
import { useMemo, useState } from "react";
import { Link } from "react-router-dom";
import { ScreenHeader } from "../components/Layout";
import { BoxCover, Dialog, LoadFailure, Loading, Segmented } from "../components/ui";
import { useCollection, useDeleteWishes, useReviews, useWishlist } from "../lib/library";
import { SECTIONS, Shelf, SORTS, type Section, type Sort } from "../lib/shelf";
import { useStored } from "../lib/stored";
import { counted, shortName, statusLabel } from "../lib/types";

export function Collection() {
  const collection = useCollection();
  const wishlist = useWishlist();
  const reviews = useReviews();
  const [section, setSectionState] = useState<Section>("all");
  /** Envies cochées en mode sélection ; `null` hors de ce mode. */
  const [selection, setSelection] = useState<Set<string> | null>(null);
  const [confirmsRemoval, setConfirmsRemoval] = useState(false);
  const deleteWishes = useDeleteWishes();
  // Quitter les envies quitte aussi la sélection.
  const setSection = (next: Section) => {
    setSectionState(next);
    if (next !== "wishes") setSelection(null);
  };
  const [platformId, setPlatformId] = useState<number | null>(null);
  const [sort, setSort] = useStored<Sort>("collectionSort", "added");
  const [showsOptions, setShowsOptions] = useState(false);

  const shelf = useMemo(() => {
    const scores = new Map<number, number>();
    for (const review of reviews.data ?? []) scores.set(review.game.id, Math.max(review.score, scores.get(review.game.id) ?? 0));
    return new Shelf(collection.data ?? [], wishlist.data ?? [], platformId, scores);
  }, [collection.data, wishlist.data, reviews.data, platformId]);

  const failed = collection.error ?? wishlist.error;
  if (failed) {
    return (
      <div className="screen">
        <ScreenHeader title="Collection" />
        <LoadFailure message={failed.message} retry={() => (collection.refetch(), wishlist.refetch())} />
      </div>
    );
  }
  if (!collection.data || !wishlist.data) {
    return (
      <div className="screen">
        <ScreenHeader title="Collection" />
        <Loading />
      </div>
    );
  }

  const entries = shelf.entries(section, sort);
  const platform = shelf.platforms.find((p) => p.id === shelf.platformId);
  const sortLabel = SORTS.find(([key]) => key === sort)![1];

  return (
    <div className="screen">
      <ScreenHeader title="Collection">
        {/* Sur téléphone, les envies ont leur cœur à côté des réglages. */}
        <button
          className={`wish-heart mobile-only${section === "wishes" ? " on" : ""}`}
          aria-pressed={section === "wishes"}
          aria-label={shelf.count("wishes") ? `Envies, ${shelf.count("wishes")}` : "Envies, aucune"}
          onClick={() => setSection(section === "wishes" ? "all" : "wishes")}
        >
          <Heart size={22} fill={section === "wishes" ? "currentColor" : "none"} aria-hidden />
          {shelf.count("wishes") > 0 && (
            <span className="badge" aria-hidden>{shelf.count("wishes") > 9 ? "9+" : shelf.count("wishes")}</span>
          )}
        </button>
      </ScreenHeader>

      {/* Les statuts d'un côté, les envies à part : ce ne sont pas des jeux possédés.
          Sur téléphone, l'onglet des envies laisse la place au cœur de l'en-tête. */}
      <div className="collection-tabs" role="tablist" aria-label="Sections">
        <div className="collection-statuses">
          {SECTIONS.filter(([key]) => key !== "wishes").map(([key, title]) => {
            const on = key === section;
            return (
              <button key={key} role="tab" aria-selected={on} className={`collection-tab${on ? " on" : ""}`} onClick={() => setSection(key)}>
                <span className="headline">{shelf.count(key)}</span>
                <span className="caption">{title}</span>
              </button>
            );
          })}
        </div>
        <button
          role="tab"
          aria-selected={section === "wishes"}
          className={`collection-tab wish desktop-only${section === "wishes" ? " on" : ""}`}
          onClick={() => setSection("wishes")}
        >
          <span className="row" style={{ gap: 4, flexWrap: "nowrap" }}>
            <Heart size={15} fill={section === "wishes" ? "currentColor" : "none"} aria-hidden />
            <span className="headline">{shelf.count("wishes")}</span>
          </span>
          <span className="caption">Envies</span>
        </button>
      </div>

      <div style={{ margin: "20px 0" }}>
        <h2 className="title">{counted(collection.data.length, "jeu", "jeux")}</h2>
        <p className="secondary" style={{ margin: "4px 0" }}>
          {shelf.donePercent} % finis, {counted(wishlist.data.length, "envie", "envies")}
        </p>
        <div className="row" style={{ gap: 20 }}>
          <Link className="link" to="/collection/statistiques">
            <BarChart3 size={18} aria-hidden /> Statistiques
          </Link>
          {section === "wishes" && shelf.count("wishes") > 0 && (
            <button className="link" onClick={() => setSelection(selection ? null : new Set())}>
              {selection ? <X size={18} aria-hidden /> : <CheckCircle2 size={18} aria-hidden />} {selection ? "Annuler" : "Sélectionner"}
            </button>
          )}
          {shelf.platforms.length > 0 && !selection && (
            <button className="link" onClick={() => setShowsOptions(true)} aria-label={`Trier par : ${sortLabel}`}>
              <ArrowUpDown size={18} aria-hidden /> Tri : {sortLabel.toLowerCase()}
            </button>
          )}
        </div>
      </div>

      {/* Filtre par console, toujours visible dès qu'il y a plus d'une console. */}
      {shelf.platforms.length > 1 && (
        <div className="console-filter" role="group" aria-label="Console">
          <button className={`chip${shelf.platformId === null ? " on" : ""}`} aria-pressed={shelf.platformId === null} onClick={() => setPlatformId(null)}>
            Toutes
          </button>
          {shelf.platforms.map((p) => {
            const on = shelf.platformId === p.id;
            return (
              <button key={p.id} className={`chip${on ? " on" : ""}`} aria-pressed={on} onClick={() => setPlatformId(on ? null : p.id)}>
                {shortName(p)}
              </button>
            );
          })}
        </div>
      )}

      {entries.length === 0 ? (
        <Empty section={section} filtered={platform !== undefined} />
      ) : (
        <div className="shelf-grid">
          {entries.map((entry) => {
            if (selection) {
              const on = selection.has(entry.id);
              return (
                <button
                  key={entry.id}
                  className={`shelf-item selectable${on ? " on" : ""}`}
                  aria-pressed={on}
                  aria-label={`${entry.game.name}, ${entry.platform.name}`}
                  onClick={() => {
                    const next = new Set(selection);
                    if (on) next.delete(entry.id);
                    else next.add(entry.id);
                    setSelection(next);
                  }}
                >
                  <div className="select-cover">
                    <BoxCover game={entry.game} platform={entry.platform} />
                    <span className="select-mark" aria-hidden>{on && <Check size={16} strokeWidth={3} />}</span>
                  </div>
                  <div className="plank" />
                  <span className="caption secondary" style={{ whiteSpace: "nowrap", overflow: "hidden", textOverflow: "ellipsis" }}>
                    {entry.game.name}
                  </span>
                </button>
              );
            }
            return (
            <Link
              key={entry.id}
              to={`/jeu/${entry.game.id}`}
              state={{ game: entry.game }}
              className="shelf-item"
              aria-label={[entry.game.name, entry.platform.name, entry.status && statusLabel[entry.status]].filter(Boolean).join(", ")}
            >
              <BoxCover game={entry.game} platform={entry.platform} />
              <div className="plank" />
              <span className="caption secondary" style={{ whiteSpace: "nowrap", overflow: "hidden", textOverflow: "ellipsis" }}>
                {entry.game.name}
              </span>
            </Link>
            );
          })}
        </div>
      )}

      {selection && (() => {
        const visible = entries.map((entry) => entry.id);
        const allOn = visible.length > 0 && visible.every((id) => selection.has(id));
        return (
          <div className="sticky-bar selection-bar">
            <button
              className="link"
              onClick={() => {
                const next = new Set(selection);
                for (const id of visible) {
                  if (allOn) next.delete(id);
                  else next.add(id);
                }
                setSelection(next);
              }}
            >
              {allOn ? "Tout décocher" : "Tout cocher"}
            </button>
            <button className="btn-filled danger" disabled={selection.size === 0} onClick={() => setConfirmsRemoval(true)}>
              <Trash2 size={18} aria-hidden /> {selection.size ? `Retirer (${selection.size})` : "Retirer"}
            </button>
          </div>
        );
      })()}

      {confirmsRemoval && selection && (
        <Dialog title={selection.size === 1 ? "Retirer 1 envie ?" : `Retirer ${selection.size} envies ?`} onClose={() => setConfirmsRemoval(false)}>
          <div className="stack">
            <p className="secondary">Les jeux quittent ta liste d'envies. Tu pourras les remettre depuis leur fiche.</p>
            <button
              className="btn-filled danger btn-block"
              onClick={() => {
                deleteWishes.mutate([...selection]);
                setConfirmsRemoval(false);
                setSelection(null);
              }}
            >
              Retirer
            </button>
            <button className="btn-outline btn-block neutral" onClick={() => setConfirmsRemoval(false)}>
              Annuler
            </button>
          </div>
        </Dialog>
      )}

      {showsOptions && (
        <Dialog title="Trier" onClose={() => setShowsOptions(false)}>
          <div className="stack">
            <span className="headline">Trier par</span>
            <Segmented options={SORTS} value={sort} onChange={setSort} label="Trier par" />
            <button className="btn-filled btn-block" style={{ marginTop: 12 }} onClick={() => setShowsOptions(false)}>
              Terminé
            </button>
          </div>
        </Dialog>
      )}
    </div>
  );
}

function Empty({ section, filtered }: { section: Section; filtered: boolean }) {
  const text = filtered
    ? "Aucun jeu de cette console ici."
    : section === "wishes"
      ? "Ajoute des envies depuis la fiche d'un jeu."
      : section === "all"
        ? "Ta collection est vide. Cherche un jeu pour l'ajouter."
        : "Aucun jeu ici pour l'instant.";
  return (
    <div className="center stack" style={{ textAlign: "center" }}>
      <p className="secondary">{text}</p>
      {section === "all" && !filtered && (
        <Link className="btn-filled" to="/recherche">
          Chercher un jeu
        </Link>
      )}
    </div>
  );
}
