import { BarChart3, Heart, ListFilter } from "lucide-react";
import { useMemo, useState } from "react";
import { Link } from "react-router-dom";
import { ScreenHeader } from "../components/Layout";
import { BoxCover, Dialog, LoadFailure, Loading, Segmented } from "../components/ui";
import { useCollection, useReviews, useWishlist } from "../lib/library";
import { SECTIONS, Shelf, SORTS, type Section, type Sort } from "../lib/shelf";
import { useStored } from "../lib/stored";
import { counted, shortName, statusLabel } from "../lib/types";

export function Collection() {
  const collection = useCollection();
  const wishlist = useWishlist();
  const reviews = useReviews();
  const [section, setSection] = useState<Section>("all");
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
  const optionsLabel = platform ? `${shortName(platform)}, ${sortLabel.toLowerCase()}` : sortLabel;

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
          {shelf.platforms.length > 0 && (
            <button className="link" onClick={() => setShowsOptions(true)} aria-label={`Filtrer et trier : ${optionsLabel}`}>
              <ListFilter size={18} aria-hidden /> {optionsLabel}
            </button>
          )}
        </div>
      </div>

      {entries.length === 0 ? (
        <Empty section={section} filtered={platform !== undefined} />
      ) : (
        <div className="shelf-grid">
          {entries.map((entry) => (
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
          ))}
        </div>
      )}

      {showsOptions && (
        <Dialog title="Filtrer et trier" onClose={() => setShowsOptions(false)}>
          <div className="stack">
            <span className="headline">Console</span>
            <div className="chips">
              <button className={`chip${platformId === null ? " on" : ""}`} onClick={() => setPlatformId(null)}>
                Toutes
              </button>
              {shelf.platforms.map((p) => (
                <button key={p.id} className={`chip${shelf.platformId === p.id ? " on" : ""}`} onClick={() => setPlatformId(p.id)}>
                  {p.name}
                </button>
              ))}
            </div>
            <span className="headline" style={{ marginTop: 8 }}>
              Trier par
            </span>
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
