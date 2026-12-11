import { Heart, Minus, Plus } from "lucide-react";
import { useState } from "react";
import { Confirm } from "../components/Confirm";
import { Dialog, Segmented } from "../components/ui";
import { newItem, useDeleteItem, useDeleteReview, useSaveItems, useSaveReview, useToggleWish } from "../lib/library";
import {
  formatLabel,
  MAX_SCORE,
  shortName,
  STANDARD_EDITION,
  STATUSES,
  statusGameLabel,
  type CollectionItem,
  type Format,
  type Game,
  type Platform,
  type Review,
  type Status,
  type WishlistItem,
} from "../lib/types";

const NO_PLATFORM = "IGDB n'indique encore aucune plateforme pour ce jeu. Tu pourras l'ajouter plus tard.";
const OTHER = "\u0000autre";

/** Ajout ou modification d'un exemplaire. */
export function CopyForm({
  game,
  editions,
  existing,
  onClose,
}: {
  game: Game;
  editions: string[];
  existing?: CollectionItem;
  onClose: () => void;
}) {
  const save = useSaveItems();
  const remove = useDeleteItem();
  const listed = editions.filter((e) => e !== STANDARD_EDITION);
  // IGDB peut retirer une plateforme : celle de l'exemplaire reste proposée.
  const platforms =
    existing && !game.platforms.some((p) => p.id === existing.platform.id) ? [...game.platforms, existing.platform] : game.platforms;
  const initialEdition = existing?.edition ?? STANDARD_EDITION;
  const isListed = initialEdition === STANDARD_EDITION || listed.includes(initialEdition);

  const [platform, setPlatform] = useState<Platform | null>(existing?.platform ?? (game.platforms.length === 1 ? game.platforms[0] : null));
  const [format, setFormat] = useState<Format>(existing?.format ?? "physique");
  const [edition, setEdition] = useState(isListed ? initialEdition : OTHER);
  const [custom, setCustom] = useState(isListed ? "" : initialEdition);
  const [status, setStatus] = useState<Status>(existing?.status ?? "a_faire");
  const [confirms, setConfirms] = useState(false);
  const editionName = edition === OTHER ? custom.trim() : edition;

  function submit() {
    if (!platform || !editionName) return;
    const item = existing
      ? { ...existing, platform, format, edition: editionName, status }
      : newItem(game, platform, format, editionName, status);
    save.mutate([item]);
    onClose();
  }

  return (
    <Dialog title={existing ? "Modifier l'exemplaire" : "Ajouter à ma collection"} onClose={onClose}>
      <div className="stack" style={{ gap: 22 }}>
        <p className="secondary" style={{ margin: 0 }}>{game.name}</p>
        <section className="stack" style={{ gap: 10 }}>
          <h3 className="headline" style={{ margin: 0 }}>Plateforme</h3>
          {platforms.length === 0 ? (
            <p className="secondary" style={{ margin: 0 }}>{NO_PLATFORM}</p>
          ) : (
            <div className="chips">
              {platforms.map((p) => (
                <button key={p.id} className={`chip${platform?.id === p.id ? " on" : ""}`} onClick={() => setPlatform(p)} aria-pressed={platform?.id === p.id}>
                  {shortName(p)}
                </button>
              ))}
            </div>
          )}
        </section>
        <section className="stack" style={{ gap: 10 }}>
          <h3 className="headline" style={{ margin: 0 }}>Format</h3>
          <Segmented options={(["physique", "digital"] as Format[]).map((f) => [f, formatLabel[f]])} value={format} onChange={setFormat} label="Format" />
        </section>
        <section className="stack" style={{ gap: 10 }}>
          <h3 className="headline" style={{ margin: 0 }}>Édition</h3>
          <div className="chips">
            {[STANDARD_EDITION, ...listed, OTHER].map((e) => (
              <button key={e} className={`chip${edition === e ? " on" : ""}`} onClick={() => setEdition(e)} aria-pressed={edition === e}>
                {e === OTHER ? "Autre" : e}
              </button>
            ))}
          </div>
          {edition === OTHER && (
            <input
              className="input"
              aria-label="Nom de l'édition"
              placeholder="Collector, Steelbook…"
              maxLength={255}
              value={custom}
              onChange={(e) => setCustom(e.target.value)}
              autoFocus
            />
          )}
        </section>
        <section className="stack" style={{ gap: 10 }}>
          <h3 className="headline" style={{ margin: 0 }}>Statut</h3>
          <Segmented options={STATUSES.map((s) => [s, statusGameLabel[s]])} value={status} onChange={setStatus} label="Statut" />
        </section>
        <button className="btn-filled btn-block" disabled={!platform || !editionName} onClick={submit}>
          {existing ? "Enregistrer" : "Ajouter"}
        </button>
        {existing && (
          <button className="link danger" style={{ alignSelf: "center" }} onClick={() => setConfirms(true)}>
            Retirer de ma collection
          </button>
        )}
      </div>
      {confirms && existing && (
        <Confirm
          title="Retirer cet exemplaire ?"
          message="Son statut et son édition seront perdus."
          choices={[{ label: "Retirer", danger: true, action: () => (remove.mutate(existing.id), onClose()) }]}
          onClose={() => setConfirms(false)}
        />
      )}
    </Dialog>
  );
}

/** Plateformes sur lesquelles on veut le jeu. */
export function WishForm({
  game,
  wishes,
  copies,
  onClose,
}: {
  game: Game;
  wishes: WishlistItem[];
  copies: CollectionItem[];
  onClose: () => void;
}) {
  const toggle = useToggleWish();
  const wished = new Set(wishes.map((w) => w.platform.id));
  const owned = new Set(copies.map((c) => c.platform.id));
  return (
    <Dialog title="Sur quelle plateforme ?" onClose={onClose}>
      <div className="stack">
        {game.platforms.length === 0 && <p className="secondary">{NO_PLATFORM}</p>}
        <div>
          {game.platforms.map((platform) => {
            const isWished = wished.has(platform.id);
            const isOwned = owned.has(platform.id) && !isWished;
            return (
              <button
                key={platform.id}
                className="wish-row"
                disabled={isOwned || toggle.isPending}
                aria-pressed={isWished}
                onClick={() => toggle.mutate({ game, platform })}
              >
                <span className="stack" style={{ gap: 2, alignItems: "flex-start" }}>
                  <span className={`headline${isOwned ? " secondary" : ""}`}>{platform.name}</span>
                  {isOwned && <span className="caption secondary">Déjà dans ta collection</span>}
                </span>
                <Heart size={22} color={isOwned ? "var(--text-secondary)" : "var(--wish)"} fill={isWished ? "var(--wish)" : "none"} aria-hidden />
              </button>
            );
          })}
        </div>
        <button className="btn-filled wish btn-block" onClick={onClose}>
          Terminé
        </button>
      </div>
    </Dialog>
  );
}

/** Note sur 20 et avis libre d'un jeu de la collection. */
export function ReviewForm({ game, existing, onClose }: { game: Game; existing?: Review; onClose: () => void }) {
  const save = useSaveReview();
  const remove = useDeleteReview();
  const [score, setScore] = useState(existing?.score ?? 10);
  const [text, setText] = useState(existing?.text ?? "");
  const [confirms, setConfirms] = useState(false);

  function submit() {
    const date = new Date().toISOString();
    save.mutate({
      id: existing?.id ?? crypto.randomUUID(),
      game,
      score,
      text: text.trim(),
      top_rank: existing?.top_rank ?? null,
      added_at: existing?.added_at ?? date,
      modified_at: date,
    });
    onClose();
  }

  return (
    <Dialog title={existing ? "Modifier mon avis" : "Noter ce jeu"} onClose={onClose}>
      <div className="stack" style={{ gap: 22 }}>
        <p className="secondary" style={{ margin: 0 }}>{game.name}</p>
        <div className="card stack" style={{ gap: 12 }}>
          <div className="row" style={{ justifyContent: "space-between", flexWrap: "nowrap" }}>
            <button className="round-btn" disabled={score <= 0} onClick={() => setScore(score - 1)} aria-label="Retirer un point">
              <Minus size={18} />
            </button>
            <span aria-hidden>
              <span className="score-big">{score}</span>
              <span className="title secondary">/{MAX_SCORE}</span>
            </span>
            <button className="round-btn" disabled={score >= MAX_SCORE} onClick={() => setScore(score + 1)} aria-label="Ajouter un point">
              <Plus size={18} />
            </button>
          </div>
          <input
            type="range"
            className="score-slider"
            min={0}
            max={MAX_SCORE}
            step={1}
            value={score}
            onChange={(e) => setScore(Number(e.target.value))}
            aria-label="Note"
            aria-valuetext={`${score} sur ${MAX_SCORE}`}
          />
        </div>
        <label className="stack" style={{ gap: 10 }}>
          <span className="headline">Mon avis</span>
          <textarea
            className="input"
            placeholder="Ce que tu as aimé, ou pas… (facultatif)"
            maxLength={5000}
            value={text}
            onChange={(e) => setText(e.target.value)}
          />
        </label>
        <button className="btn-filled btn-block review" onClick={submit}>
          {existing ? "Enregistrer" : "Enregistrer ma note"}
        </button>
        {existing && (
          <button className="link danger" style={{ alignSelf: "center" }} onClick={() => setConfirms(true)}>
            Supprimer mon avis
          </button>
        )}
      </div>
      {confirms && existing && (
        <Confirm
          title="Supprimer cet avis ?"
          message="Ta note et ton texte seront perdus, et le jeu sortira de ton Top."
          choices={[{ label: "Supprimer", danger: true, action: () => (remove.mutate(existing.id), onClose()) }]}
          onClose={() => setConfirms(false)}
        />
      )}
    </Dialog>
  );
}

export function ScoreBadge({ score }: { score: number }) {
  return (
    <span className="score-badge" aria-label={`${score} sur ${MAX_SCORE}`}>
      <strong>{score}</strong>
      <small>/{MAX_SCORE}</small>
    </span>
  );
}
