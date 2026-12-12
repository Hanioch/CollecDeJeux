import { useQuery } from "@tanstack/react-query";
import { AtSign, CircleCheck, Circle, CircleEllipsis, Ellipsis, Flag, Hand, Share } from "lucide-react";
import { useState } from "react";
import { Link, useNavigate, useParams } from "react-router-dom";
import { Back } from "../components/Back";
import { Confirm } from "../components/Confirm";
import { EmptyState } from "../components/GameList";
import { Cover, Dialog, Field, LoadFailure, Loading, Segmented } from "../components/ui";
import { api, ApiError } from "../lib/api";
import { useAuth } from "../lib/auth";
import { useMe } from "../lib/profile";
import { shortName, TIER_COLORS, type Game, type Platform } from "../lib/types";
import { ScoreBadge } from "./GameForms";

type PublicReview = { id: string; game: Game; score: number; text: string; top_rank: number | null };
type PublicTierList = { id: string; title: string; tiers: { name: string; games: Game[] }[]; unranked: Game[] };
/** Une rubrique absente est une rubrique que son propriétaire ne montre pas. */
type PublicProfileData = {
  handle: string;
  member_since: string;
  reviews?: PublicReview[];
  top?: PublicReview[];
  tier_lists?: PublicTierList[];
  collection?: { game: Game; platform: Platform }[];
};

type Section = "avis" | "tier" | "collection";
type ReportKind = "profile" | "handle" | "review" | "tierlist";
type ReportTarget = { kind: ReportKind; objectId?: string; title: string };

const REASONS: [string, string][] = [
  ["offensive", "Propos choquants ou haineux"],
  ["harassment", "Harcèlement"],
  ["sexual", "Contenu sexuel"],
  ["spam", "Spam ou publicité"],
  ["impersonation", "Usurpation d'identité"],
  ["other", "Autre"],
];

/** Profil public d'un utilisateur, en lecture seule : avis, tier lists, collection selon ses choix. */
export function PublicProfile() {
  const handle = (useParams().handle ?? "").toLowerCase();
  const me = useMe();
  const navigate = useNavigate();
  const profile = useQuery({
    queryKey: ["user", handle],
    queryFn: () => api<PublicProfileData>(`users/${encodeURIComponent(handle)}`),
    retry: (count, error) => !(error instanceof ApiError && error.status === 404) && count < 1,
  });
  const [section, setSection] = useState<Section>("avis");
  const [showsMenu, setShowsMenu] = useState(false);
  const [reporting, setReporting] = useState<ReportTarget | null>(null);
  const { requireAccount } = useAuth();
  // Signaler et bloquer passent par un compte : on sait qui signale.
  const report = (target: ReportTarget) => requireAccount("Connecte-toi pour signaler un contenu.") && setReporting(target);
  const [confirmsBlock, setConfirmsBlock] = useState(false);
  const [notice, setNotice] = useState("");
  const isMine = me.data?.handle === handle;
  const url = `${location.origin}/u/${handle}`;

  const data = profile.data;
  const sections: [Section, string][] = data
    ? ([data.reviews && ["avis", "Avis"], data.tier_lists && ["tier", "Tier lists"], data.collection && ["collection", "Collection"]].filter(
        Boolean,
      ) as [Section, string][])
    : [];
  const current = sections.some(([s]) => s === section) ? section : sections[0]?.[0];

  const block = async () => {
    try {
      await api("blocks", { method: "POST", body: { handle } });
      navigate(-1);
    } catch (e) {
      setNotice((e as Error).message);
    }
  };
  const share = async () => {
    setShowsMenu(false);
    if (navigator.share) await navigator.share({ url }).catch(() => {});
    else {
      await navigator.clipboard.writeText(url);
      setNotice("Lien du profil copié.");
    }
  };

  let body;
  if (profile.error) {
    body =
      profile.error instanceof ApiError && profile.error.status === 404 ? (
        <EmptyState title="Profil introuvable" message="Ce profil n'existe pas, n'est pas public, ou n'est plus visible pour toi." />
      ) : (
        <LoadFailure message={profile.error.message} retry={() => profile.refetch()} />
      );
  } else if (!data) body = <Loading />;
  else if (!current) body = <EmptyState title="Rien à montrer" message={`@${handle} ne partage rien pour l'instant.`} />;
  else if (current === "avis") body = <Reviews data={data} isMine={isMine} report={report} />;
  else if (current === "tier") body = <TierLists lists={data.tier_lists ?? []} handle={handle} isMine={isMine} report={report} />;
  else body = <CollectionGrid items={data.collection ?? []} handle={handle} />;

  return (
    <div className="screen">
      <div className="content-narrow">
        <Back fallback="/recherche?mode=profil" />
        <h1 className="large-title" style={{ wordBreak: "break-all" }}>@{handle}</h1>
        {data && (
          <div className="stack" style={{ gap: 12, marginBottom: 8 }}>
            <div className="row" style={{ justifyContent: "space-between", flexWrap: "nowrap" }}>
              <span className="caption secondary">
                Sur Collessio depuis {new Date(data.member_since).toLocaleDateString("fr-FR", { month: "long", year: "numeric" })}
              </span>
              <button className="icon-btn" onClick={() => setShowsMenu(true)} aria-label="Actions sur le profil">
                <CircleEllipsis size={22} color="var(--collection)" />
              </button>
            </div>
            {sections.length > 1 && <Segmented options={sections} value={current!} onChange={setSection} label="Rubrique" />}
          </div>
        )}
        {body}
      </div>

      {showsMenu && (
        <Dialog title={`@${handle}`} onClose={() => setShowsMenu(false)}>
          <div className="stack">
            <button className="btn-outline btn-block" onClick={share}>
              <Share size={18} aria-hidden /> Partager le profil
            </button>
            {!isMine && (
              <>
                <button
                  className="btn-outline btn-block"
                  onClick={() => (setShowsMenu(false), report({ kind: "profile", title: `le profil de @${handle}` }))}
                >
                  <Flag size={18} aria-hidden /> Signaler le profil
                </button>
                <button
                  className="btn-outline btn-block"
                  onClick={() => (setShowsMenu(false), report({ kind: "handle", title: `le pseudo @${handle}` }))}
                >
                  <AtSign size={18} aria-hidden /> Signaler le pseudo
                </button>
                <button className="btn-outline btn-block" style={{ color: "var(--wish)" }} onClick={() => (setShowsMenu(false), requireAccount(`Connecte-toi pour bloquer @${handle}.`) && setConfirmsBlock(true))}>
                  <Hand size={18} aria-hidden /> Bloquer @{handle}
                </button>
              </>
            )}
          </div>
        </Dialog>
      )}

      {reporting && (
        <ReportDialog
          handle={handle}
          target={reporting}
          onClose={() => setReporting(null)}
          onSent={() => setNotice("Merci. La modération examine ce signalement sous 24 heures.")}
        />
      )}

      {confirmsBlock && (
        <Confirm
          title={`Bloquer @${handle} ?`}
          message="Vous ne verrez plus vos profils l'un l'autre dans l'app. Tu peux débloquer dans Réglages → Profil et confidentialité."
          choices={[{ label: "Bloquer", danger: true, action: () => void block() }]}
          onClose={() => setConfirmsBlock(false)}
        />
      )}

      {notice && (
        <Dialog title={notice} onClose={() => setNotice("")}>
          <button className="btn-filled btn-block" onClick={() => setNotice("")}>
            OK
          </button>
        </Dialog>
      )}
    </div>
  );
}

function Reviews({ data, isMine, report }: { data: PublicProfileData; isMine: boolean; report: (t: ReportTarget) => void }) {
  const reviews = data.reviews ?? [];
  if (!reviews.length) return <EmptyState title="Aucun avis" message={`@${data.handle} n'a encore noté aucun jeu.`} />;
  const row = (review: PublicReview, leading: number | null, showsText: boolean) => (
    <div key={review.id} className="review-row">
      <Link to={`/jeu/${review.game.id}`} state={{ game: review.game }} className="row spacer" style={{ gap: 14, flexWrap: "nowrap", minWidth: 0 }}>
        {leading !== null && <span className="position podium">{leading}</span>}
        <span style={{ width: 48, flex: "none" }}>
          <Cover game={review.game} size="cover_small_2x" />
        </span>
        <span className="stack spacer" style={{ gap: 4, minWidth: 0 }}>
          <span className="headline clamp2">{review.game.name}</span>
          {showsText && review.text && <span className="caption secondary" style={{ whiteSpace: "pre-line" }}>{review.text}</span>}
        </span>
        <ScoreBadge score={review.score} />
      </Link>
      {showsText && !isMine && (
        <button
          className="icon-btn"
          aria-label={`Signaler l'avis sur ${review.game.name}`}
          onClick={() => report({ kind: "review", objectId: review.id, title: `l'avis sur ${review.game.name}` })}
        >
          <Ellipsis size={18} />
        </button>
      )}
    </div>
  );
  return (
    <div className="stack" style={{ gap: 0 }}>
      {data.top && data.top.length > 0 && (
        <>
          <h2 className="title list-title">Son Top</h2>
          {data.top.map((r) => row(r, r.top_rank ?? 0, false))}
        </>
      )}
      <h2 className="title list-title">Ses avis</h2>
      {reviews.map((r) => row(r, null, true))}
    </div>
  );
}

function TierLists({ lists, handle, isMine, report }: { lists: PublicTierList[]; handle: string; isMine: boolean; report: (t: ReportTarget) => void }) {
  if (!lists.length) return <EmptyState title="Aucune tier list" message={`@${handle} n'en a pas encore créé.`} />;
  return (
    <div className="stack" style={{ gap: 16, marginTop: 12 }}>
      {lists.map((list) => (
        <section key={list.id} className="card stack" style={{ gap: 6 }}>
          <div className="row" style={{ justifyContent: "space-between", flexWrap: "nowrap" }}>
            <h3 className="headline" style={{ margin: 0 }}>{list.title}</h3>
            {!isMine && (
              <button
                className="icon-btn"
                aria-label={`Signaler la tier list « ${list.title} »`}
                onClick={() => report({ kind: "tierlist", objectId: list.id, title: `la tier list « ${list.title} »` })}
              >
                <Ellipsis size={18} />
              </button>
            )}
          </div>
          {list.tiers.map((tier, index) => (
            <div key={index} className="tier-row" aria-label={`Rang ${tier.name}`}>
              <span className="tier-label small" style={{ background: TIER_COLORS[index % TIER_COLORS.length] }}>
                {tier.name}
              </span>
              <div className="tier-zone public">
                {tier.games.map((game) => (
                  <Link key={game.id} to={`/jeu/${game.id}`} state={{ game }} className="tier-cover" aria-label={game.name}>
                    <Cover game={game} size="cover_small_2x" />
                  </Link>
                ))}
              </div>
            </div>
          ))}
        </section>
      ))}
    </div>
  );
}

function CollectionGrid({ items, handle }: { items: { game: Game; platform: Platform }[]; handle: string }) {
  if (!items.length) return <EmptyState title="Collection vide" message={`@${handle} n'a pas encore ajouté de jeu.`} />;
  return (
    <div className="pick-grid" style={{ marginTop: 12 }}>
      {items.map((item) => (
        <Link key={`${item.game.id}-${item.platform.id}`} to={`/jeu/${item.game.id}`} state={{ game: item.game }} className="stack" style={{ gap: 4 }}>
          <Cover game={item.game} />
          <span className="caption clamp2">{item.game.name}</span>
          <span className="caption secondary">{shortName(item.platform)}</span>
        </Link>
      ))}
    </div>
  );
}

/** Motif du signalement, puis envoi. */
function ReportDialog({ handle, target, onClose, onSent }: { handle: string; target: ReportTarget; onClose: () => void; onSent: () => void }) {
  const [reason, setReason] = useState<string | null>(null);
  const [details, setDetails] = useState("");
  const [error, setError] = useState("");
  const [sending, setSending] = useState(false);
  const send = async () => {
    if (!reason) return;
    setSending(true);
    setError("");
    try {
      await api("reports", {
        method: "POST",
        body: { handle, kind: target.kind, object_id: target.objectId ?? null, reason, details: details.trim() },
      });
      onClose();
      onSent();
    } catch (e) {
      setError((e as Error).message);
      setSending(false);
    }
  };
  return (
    <Dialog title="Signaler" onClose={onClose}>
      <div className="stack" style={{ gap: 16 }}>
        <p className="secondary" style={{ margin: 0 }}>Tu signales {target.title}. La personne ne saura pas que c'est toi.</p>
        <div role="radiogroup" aria-label="Motif">
          {REASONS.map(([value, label]) => (
            <button key={value} className="settings-row" role="radio" aria-checked={reason === value} onClick={() => setReason(value)}>
              <span className="headline">{label}</span>
              {reason === value ? <CircleCheck size={22} color="var(--collection)" /> : <Circle size={22} className="secondary" />}
            </button>
          ))}
        </div>
        <Field label="Précisions (facultatif)">
          <textarea className="input" maxLength={500} rows={3} value={details} onChange={(e) => setDetails(e.target.value)} />
        </Field>
        {error && <p className="error-text">{error}</p>}
        <button className="btn-filled btn-block" disabled={!reason || sending} onClick={send}>
          Envoyer le signalement
        </button>
      </div>
    </Dialog>
  );
}
