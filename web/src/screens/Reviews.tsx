import { ArrowDown, ArrowUp, CirclePlus, Plus, Search as SearchIcon, X } from "lucide-react";
import { useMemo, useState } from "react";
import { Link, useSearchParams } from "react-router-dom";
import { EmptyState } from "../components/GameList";
import { ScreenHeader } from "../components/Layout";
import { Cover, Dialog, LoadFailure, Loading, Segmented } from "../components/ui";
import { ownedGames, useCollection, useReviews, useSetTop } from "../lib/library";
import { byScore, TOP_SIZE, type Game, type Review } from "../lib/types";
import { ReviewForm, ScoreBadge } from "./GameForms";
import { TierListsSection } from "./TierLists";

type Mode = "notes" | "tier";

/** Mes notes (le Top rangé à la main, puis tous les jeux notés) et mes tier lists. */
export function Reviews() {
  const [params, setParams] = useSearchParams();
  const mode: Mode = params.get("mode") === "tier" ? "tier" : "notes";
  return (
    <div className="screen">
      <ScreenHeader title="Mes avis" />
      <div className="content-narrow stack" style={{ gap: 20 }}>
        <Segmented
          options={[
            ["notes", "Notes"],
            ["tier", "Tier lists"],
          ]}
          value={mode}
          onChange={(m) => setParams(m === "tier" ? { mode: "tier" } : {}, { replace: true })}
          label="Afficher"
        />
        {mode === "notes" ? <Notes /> : <TierListsSection />}
      </div>
    </div>
  );
}

/** Au-delà, la liste des jeux à noter a une recherche. */
const SEARCH_FROM = 10;

/** Choix du jeu à noter : ceux pas encore notés d'abord, puis ceux qu'on peut re-noter. */
function GamePicker({ reviews, onPick, onClose }: { reviews: Review[]; onPick: (game: Game) => void; onClose: () => void }) {
  const collection = useCollection();
  const owned = useMemo(() => ownedGames(collection.data ?? []).sort((a, b) => a.name.localeCompare(b.name, "fr")), [collection.data]);
  const [query, setQuery] = useState("");
  const scores = new Map(reviews.map((r) => [r.game.id, r.score]));
  const needle = query.trim().toLocaleLowerCase("fr");
  const visible = owned.filter((g) => !needle || g.name.toLocaleLowerCase("fr").includes(needle));
  const toRate = visible.filter((g) => !scores.has(g.id));
  const alreadyRated = visible.filter((g) => scores.has(g.id));

  const list = (games: Game[]) => (
    <div className="card stack" style={{ gap: 0, padding: "4px 10px" }}>
      {games.map((game) => {
        const score = scores.get(game.id);
        return (
          <button
            key={game.id}
            className="top-line"
            onClick={() => onPick(game)}
            aria-label={score === undefined ? `Noter ${game.name}` : `Modifier mon avis sur ${game.name}, ${score} sur 20`}
          >
            <div style={{ width: 36, flex: "none" }}>
              <Cover game={game} size="cover_small_2x" />
            </div>
            <span className="headline spacer clamp2" style={{ textAlign: "left" }}>{game.name}</span>
            {score !== undefined && <ScoreBadge score={score} />}
          </button>
        );
      })}
    </div>
  );

  return (
    <Dialog title="Quel jeu noter ?" onClose={onClose}>
      {collection.error ? (
        <LoadFailure message={collection.error.message} retry={() => collection.refetch()} />
      ) : !collection.data ? (
        <Loading />
      ) : owned.length === 0 ? (
        <p className="secondary">Ajoute d'abord des jeux à ta collection pour pouvoir les noter.</p>
      ) : (
        <div className="stack" style={{ gap: 16 }}>
          {owned.length > SEARCH_FROM && (
            <label className="search-field">
              <SearchIcon size={18} className="secondary" aria-hidden />
              <input
                type="text"
                placeholder="Rechercher dans ma collection"
                aria-label="Rechercher dans ma collection"
                value={query}
                onChange={(e) => setQuery(e.target.value)}
                autoFocus
              />
            </label>
          )}
          {visible.length === 0 && <p className="secondary" style={{ textAlign: "center" }}>Aucun jeu ne correspond.</p>}
          {toRate.length > 0 && (
            <section className="stack" style={{ gap: 8 }}>
              <span className="caption secondary">À noter</span>
              {list(toRate)}
            </section>
          )}
          {alreadyRated.length > 0 && (
            <section className="stack" style={{ gap: 8 }}>
              <span className="caption secondary">Déjà notés</span>
              {list(alreadyRated)}
            </section>
          )}
        </div>
      )}
    </Dialog>
  );
}

/** Deux jeux à égalité partagent la même place : 1, 2, 2, 4. */
export function positions(ranked: Review[]) {
  const result: number[] = [];
  ranked.forEach((review, i) => result.push(i > 0 && ranked[i - 1].score === review.score ? result[i - 1] : i + 1));
  return result;
}

export function topOf(reviews: Review[]) {
  return reviews
    .filter((r) => r.top_rank !== null)
    .sort((a, b) => a.top_rank! - b.top_rank! || (a.modified_at < b.modified_at ? -1 : 1));
}

function Notes() {
  const reviews = useReviews();
  const [editsTop, setEditsTop] = useState(false);
  const [picks, setPicks] = useState(false);
  const [rated, setRated] = useState<Game | null>(null);
  if (reviews.error) return <LoadFailure message={reviews.error.message} retry={() => reviews.refetch()} />;
  if (!reviews.data) return <Loading />;

  const top = topOf(reviews.data);
  const ranked = [...reviews.data].sort(byScore);
  const places = positions(ranked);
  return (
    <div className="stack" style={{ gap: 28 }}>
      <button className="btn-filled review btn-block" onClick={() => setPicks(true)}>
        <Plus size={18} aria-hidden /> Nouvel avis
      </button>
      {picks && (
        <GamePicker
          reviews={reviews.data}
          onPick={(game) => (setPicks(false), setRated(game))}
          onClose={() => setPicks(false)}
        />
      )}
      {rated && (
        <ReviewForm game={rated} existing={reviews.data.find((r) => r.game.id === rated.id)} onClose={() => setRated(null)} />
      )}
      {reviews.data.length === 0 ? (
        <EmptyState title="Aucun avis pour l'instant" message="Choisis un jeu de ta collection pour lui donner une note." />
      ) : (
        <>
          <section className="stack" style={{ gap: 8 }}>
            <div className="row" style={{ justifyContent: "space-between" }}>
              <h2 className="title">Mon Top</h2>
              <button className="link" onClick={() => setEditsTop(true)} aria-label={top.length ? "Modifier mon Top" : "Composer mon Top"}>
                {top.length ? "Modifier" : "Composer"}
              </button>
            </div>
            {top.length === 0 ? (
              <p className="secondary" style={{ margin: 0 }}>Range tes {TOP_SIZE} jeux préférés dans l'ordre que tu veux.</p>
            ) : (
              top.map((review) => <ReviewRow key={review.id} review={review} position={review.top_rank ?? 0} />)
            )}
          </section>
          <section className="stack" style={{ gap: 8 }}>
            <h2 className="title">Classement par note</h2>
            {ranked.map((review, i) => (
              <ReviewRow key={review.id} review={review} position={places[i]} />
            ))}
          </section>
          {editsTop && <TopEditor reviews={reviews.data} initial={top} onClose={() => setEditsTop(false)} />}
        </>
      )}
    </div>
  );
}

function ReviewRow({ review, position }: { review: Review; position: number }) {
  return (
    <Link
      to={`/jeu/${review.game.id}`}
      state={{ game: review.game }}
      className="review-row"
      aria-label={`${position}, ${review.game.name}, ${review.score} sur 20`}
    >
      <span className={`position${position <= 3 ? " podium" : ""}`}>{position}</span>
      <div style={{ width: 48, flex: "none" }}>
        <Cover game={review.game} size="cover_small_2x" />
      </div>
      <span className="stack spacer" style={{ gap: 4, minWidth: 0 }}>
        <span className="headline clamp2">{review.game.name}</span>
        {review.text && <span className="caption secondary clamp2">{review.text}</span>}
      </span>
      <ScoreBadge score={review.score} />
    </Link>
  );
}

/** Composer le Top : flèches pour ranger, toucher un jeu noté pour l'ajouter. */
function TopEditor({ reviews, initial, onClose }: { reviews: Review[]; initial: Review[]; onClose: () => void }) {
  const setTop = useSetTop();
  const [top, setTopDraft] = useState(initial);
  const others = reviews.filter((r) => !top.some((t) => t.id === r.id)).sort(byScore);
  const isFull = top.length >= TOP_SIZE;
  const move = (index: number, by: number) => {
    const next = [...top];
    const [item] = next.splice(index, 1);
    next.splice(index + by, 0, item);
    setTopDraft(next);
  };
  const save = () => {
    setTop.mutate(top);
    onClose();
  };

  return (
    <Dialog title="Mon Top" onClose={onClose}>
      <div className="stack" style={{ gap: 16 }}>
        <span className="caption secondary">
          Dans l'ordre · {top.length}/{TOP_SIZE}
        </span>
        <div className="card stack" style={{ gap: 0, padding: "4px 10px" }}>
          {top.length === 0 && <p className="secondary">Ajoute des jeux depuis la liste ci-dessous.</p>}
          {top.map((review, i) => (
            <div key={review.id} className="top-line">
              <span className="position podium" style={{ fontSize: 18, minWidth: 24 }}>{i + 1}</span>
              <div style={{ width: 36, flex: "none" }}>
                <Cover game={review.game} size="cover_small_2x" />
              </div>
              <span className="headline spacer clamp2">{review.game.name}</span>
              <button className="icon-btn" disabled={i === 0} onClick={() => move(i, -1)} aria-label={`Monter ${review.game.name}`}>
                <ArrowUp size={18} />
              </button>
              <button className="icon-btn" disabled={i === top.length - 1} onClick={() => move(i, 1)} aria-label={`Descendre ${review.game.name}`}>
                <ArrowDown size={18} />
              </button>
              <button className="icon-btn" onClick={() => setTopDraft(top.filter((t) => t.id !== review.id))} aria-label={`Retirer ${review.game.name} du Top`}>
                <X size={18} />
              </button>
            </div>
          ))}
        </div>
        <span className="caption secondary">{isFull ? "Ton Top est complet" : "Ajouter au Top"}</span>
        <div className="card stack" style={{ gap: 0, padding: "4px 10px" }}>
          {others.map((review) => (
            <button
              key={review.id}
              className="top-line"
              disabled={isFull}
              onClick={() => setTopDraft([...top, review])}
              aria-label={`Ajouter ${review.game.name} au Top`}
            >
              <CirclePlus size={20} color={isFull ? "var(--text-secondary)" : "var(--review)"} aria-hidden />
              <div style={{ width: 36, flex: "none" }}>
                <Cover game={review.game} size="cover_small_2x" />
              </div>
              <span className="headline spacer clamp2" style={{ textAlign: "left" }}>{review.game.name}</span>
              <ScoreBadge score={review.score} />
            </button>
          ))}
        </div>
        <button className="btn-filled review btn-block" onClick={save}>
          Terminé
        </button>
      </div>
    </Dialog>
  );
}
