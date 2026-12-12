import { useQuery } from "@tanstack/react-query";
import { Heart, LibraryBig, Pencil, Star } from "lucide-react";
import { useState } from "react";
import { Link, useLocation, useParams } from "react-router-dom";
import { Back } from "../components/Back";
import { Confirm, type ConfirmChoice } from "../components/Confirm";
import { Cover, LoadFailure, Loading, Segmented } from "../components/ui";
import { api } from "../lib/api";
import { useAuth } from "../lib/auth";
import { bandOf } from "../lib/caseStyle";
import { dayLabel } from "../lib/dates";
import { useCollection, useDeleteItem, useReviews, useSaveItems, useToggleWish, useWishlist } from "../lib/library";
import {
  formatLabel,
  STATUSES,
  statusGameLabel,
  type CollectionItem,
  type Company,
  type Game as GameModel,
  type GameDetail,
} from "../lib/types";
import { CopyForm, ReviewForm, ScoreBadge, WishForm } from "./GameForms";

type Sheet = { kind: "add" } | { kind: "edit"; item: CollectionItem } | { kind: "wish" } | { kind: "review" } | null;

/** Fiche jeu. Ce que la liste connaît déjà s'affiche tout de suite, le reste arrive ensuite. */
export function Game() {
  const id = Number(useParams().id);
  const initial = (useLocation().state as { game?: GameModel } | null)?.game;
  const detail = useQuery({ queryKey: ["game", id], queryFn: () => api<GameDetail>(`games/${id}`) });
  const collection = useCollection();
  const wishlist = useWishlist();
  const reviews = useReviews();
  const save = useSaveItems();
  const remove = useDeleteItem();
  const toggleWish = useToggleWish();
  const { requireAccount } = useAuth();
  const [sheet, setSheet] = useState<Sheet>(null);
  const [question, setQuestion] = useState<{ title: string; message: string; choices: ConfirmChoice[] } | null>(null);

  const game: GameModel | undefined = detail.data ?? (initial?.id === id ? initial : undefined);
  // Dans l'ordre d'ajout, comme sur l'iPhone.
  const copies = (collection.data ?? [])
    .filter((item) => item.game.id === id)
    .sort((a, b) => (a.added_at < b.added_at ? -1 : a.added_at > b.added_at ? 1 : 0));
  const wishes = (wishlist.data ?? []).filter((wish) => wish.game.id === id);
  const review = (reviews.data ?? []).find((r) => r.game.id === id);

  const back = <Back />;

  if (!game) {
    return (
      <div className="screen">
        {back}
        {detail.error ? <LoadFailure message={detail.error.message} retry={() => detail.refetch()} /> : <Loading />}
      </div>
    );
  }

  const copyName = (copy: CollectionItem) => `${bandOf(copy.platform).label}, ${formatLabel[copy.format]}, ${copy.edition}`;

  /** Bouton Collection d'un jeu déjà possédé : supprimer, ou ajouter un autre exemplaire. */
  function collectionTapped() {
    if (!requireAccount("Connecte-toi pour ajouter ce jeu à ta collection.")) return;
    if (copies.length === 0) return setSheet({ kind: "add" });
    if (copies.length === 1) {
      const copy = copies[0];
      return setQuestion({
        title: "Veux-tu le supprimer de ta collection ?",
        message: `${copyName(copy)}. Son statut et son édition seront perdus.`,
        choices: [
          { label: "Supprimer", danger: true, action: () => remove.mutate(copy.id) },
          { label: "Ajouter un autre exemplaire", action: () => setSheet({ kind: "add" }) },
        ],
      });
    }
    setQuestion({
      title: `Tu as ${copies.length} exemplaires`,
      message: "Veux-tu en ajouter un nouveau ou en supprimer un ?",
      choices: [
        { label: "Ajouter un exemplaire", action: () => setSheet({ kind: "add" }) },
        {
          label: "Supprimer un exemplaire",
          danger: true,
          action: () =>
            setQuestion({
              title: "Lequel supprimer ?",
              message: "Son statut et son édition seront perdus.",
              choices: copies.map((copy) => ({ label: copyName(copy), danger: true, action: () => remove.mutate(copy.id) })),
            }),
        },
      ],
    });
  }

  /** Une seule plateforme : pas de question à poser. */
  function wishTapped() {
    if (!requireAccount("Connecte-toi pour ajouter ce jeu à tes envies.")) return;
    if (game!.platforms.length === 1 && copies.length === 0) toggleWish.mutate({ game: game!, platform: game!.platforms[0] });
    else setSheet({ kind: "wish" });
  }

  const d = detail.data;
  const sameCompanies = d && d.publishers.map((c) => c.id).join() === d.developers.map((c) => c.id).join();

  return (
    <div className="screen">
      <div className="game-page stack" style={{ gap: 24 }}>
        {back}
        <div className="game-hero">
          <Cover game={game} />
          <div className="stack" style={{ gap: 14 }}>
            <h1 className="title">{game.name}</h1>
            {d && (
              <div className="stack" style={{ gap: 4 }}>
                {sameCompanies ? (
                  <Credit role="Développeur et éditeur" companies={d.developers} />
                ) : (
                  <>
                    <Credit role="Développeur" companies={d.developers} />
                    <Credit role="Éditeur" companies={d.publishers} />
                  </>
                )}
              </div>
            )}
            {d && d.genres.length > 0 && (
              <div className="chips genres">
                {d.genres.map((genre) => (
                  <Link key={genre.id} className="pill" to={`/genre/${genre.id}`} state={{ name: genre.name }}>
                    {genre.name}
                  </Link>
                ))}
              </div>
            )}
          </div>
        </div>

        <div className="actions">
          <button className={`toggle-action collection${copies.length ? " on" : ""}`} onClick={collectionTapped} aria-pressed={copies.length > 0}>
            <LibraryBig size={20} aria-hidden /> Collection
          </button>
          <button className={`toggle-action wish${wishes.length ? " on" : ""}`} onClick={wishTapped} aria-pressed={wishes.length > 0}>
            <Heart size={20} aria-hidden fill={wishes.length ? "currentColor" : "none"} /> Envie
          </button>
        </div>

        {copies.map((item) => (
          <div key={item.id} className="card stack">
            <div className="row" style={{ flexWrap: "nowrap" }}>
              <div className="stack spacer" style={{ gap: 2 }}>
                <span className="headline">{item.platform.name}</span>
                <span className="caption secondary">
                  {formatLabel[item.format]}, édition {item.edition}
                </span>
              </div>
              <button className="icon-btn accent" onClick={() => setSheet({ kind: "edit", item })} aria-label={`Modifier l'exemplaire ${item.platform.name}`}>
                <Pencil size={18} color="var(--collection)" />
              </button>
            </div>
            <Segmented
              options={STATUSES.map((s) => [s, statusGameLabel[s]])}
              value={item.status}
              label={`Statut, ${item.platform.name}`}
              onChange={(status) => status !== item.status && save.mutate([{ ...item, status }])}
            />
          </div>
        ))}

        {copies.length > 0 &&
          (review ? (
            <button className="card review-card" onClick={() => setSheet({ kind: "review" })} aria-label="Modifier mon avis">
              <div className="row" style={{ width: "100%" }}>
                <span className="headline">Mon avis</span>
                {review.top_rank && <span className="caption" style={{ color: "var(--review)" }}>n° {review.top_rank} de mon Top</span>}
                <span className="spacer" />
                <ScoreBadge score={review.score} />
              </div>
              {review.text && <p className="secondary line-clamp" style={{ margin: 0 }}>{review.text}</p>}
            </button>
          ) : (
            <button className="add-review" onClick={() => setSheet({ kind: "review" })}>
              <Star size={18} aria-hidden /> Noter ce jeu
            </button>
          ))}

        {d ? (
          <>
            <div className="stack" style={{ gap: 16 }}>
              {d.franchise && (
                <div className="fact">
                  <span className="caption secondary">Licence</span>
                  <Link className="link" to={`/licence/${d.franchise.id}`} state={{ name: d.franchise.name }}>
                    {d.franchise.name}
                  </Link>
                </div>
              )}
              {d.release && <Fact label="Date de sortie" value={dayLabel(d.release.date, d.release.precision)} />}
              {d.hours && (
                <Fact
                  label="Durée de vie"
                  value={[
                    d.hours.main && `${d.hours.main} h pour l'histoire`,
                    d.hours.normal && `${d.hours.normal} h avec les quêtes annexes`,
                    d.hours.complete && `${d.hours.complete} h pour tout finir`,
                  ]
                    .filter(Boolean)
                    .join("\n")}
                />
              )}
              {d.platforms.length > 0 && <Fact label="Plateformes" value={d.platforms.map((p) => p.name).join(", ")} />}
            </div>
            {d.summary_en && (
              <section className="stack" style={{ gap: 8 }}>
                <div className="row" style={{ gap: 10 }}>
                  <h2 className="title2">Synopsis</h2>
                  <span className="caption secondary">Résumé en anglais</span>
                </div>
                <p className="summary" lang="en" style={{ margin: 0 }}>{d.summary_en}</p>
              </section>
            )}
          </>
        ) : detail.error ? (
          <LoadFailure message={detail.error.message} retry={() => detail.refetch()} />
        ) : (
          <Loading />
        )}
      </div>

      {sheet?.kind === "add" && <CopyForm game={game} editions={d?.editions ?? []} onClose={() => setSheet(null)} />}
      {sheet?.kind === "edit" && <CopyForm game={game} editions={d?.editions ?? []} existing={sheet.item} onClose={() => setSheet(null)} />}
      {sheet?.kind === "wish" && <WishForm game={game} wishes={wishes} copies={copies} onClose={() => setSheet(null)} />}
      {sheet?.kind === "review" && <ReviewForm game={game} existing={review} onClose={() => setSheet(null)} />}
      {question && <Confirm {...question} onClose={() => setQuestion(null)} />}
    </div>
  );
}

function Credit({ role, companies }: { role: string; companies: Company[] }) {
  if (!companies.length) return null;
  return (
    <div className="credits">
      <span className="secondary">{role} :</span>
      {companies.map((company) => (
        <Link key={company.id} className="link" to={`/studio/${company.id}`} state={{ name: company.name }}>
          {company.name}
        </Link>
      ))}
    </div>
  );
}

function Fact({ label, value }: { label: string; value: string }) {
  return (
    <div className="fact">
      <span className="caption secondary">{label}</span>
      <span style={{ whiteSpace: "pre-line" }}>{value}</span>
    </div>
  );
}
