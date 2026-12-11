import { ArrowDown, ArrowUp, CirclePlus, X } from "lucide-react";
import { useState } from "react";
import { Link, useSearchParams } from "react-router-dom";
import { EmptyState } from "../components/GameList";
import { ScreenHeader } from "../components/Layout";
import { Cover, Dialog, LoadFailure, Loading, Segmented } from "../components/ui";
import { useReviews, useSetTop } from "../lib/library";
import { byScore, TOP_SIZE, type Review } from "../lib/types";
import { ScoreBadge } from "./GameForms";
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
  if (reviews.error) return <LoadFailure message={reviews.error.message} retry={() => reviews.refetch()} />;
  if (!reviews.data) return <Loading />;
  if (!reviews.data.length)
    return <EmptyState title="Aucun avis pour l'instant" message="Ouvre un jeu de ta collection et choisis « Noter ce jeu »." />;

  const top = topOf(reviews.data);
  const ranked = [...reviews.data].sort(byScore);
  const places = positions(ranked);
  return (
    <div className="stack" style={{ gap: 28 }}>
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
