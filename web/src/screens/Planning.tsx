import { useQuery } from "@tanstack/react-query";
import { Bookmark, ChevronDown, ChevronUp, ListFilter } from "lucide-react";
import { useEffect, useRef, useState } from "react";
import { Link } from "react-router-dom";
import { EmptyState } from "../components/GameList";
import { ScreenHeader } from "../components/Layout";
import { Cover, Dialog, LoadFailure, Loading } from "../components/ui";
import { api } from "../lib/api";
import { dayLabel } from "../lib/dates";
import { useFollows } from "../lib/follows";
import { counted, shortName, type Game, type Platform, type Precision } from "../lib/types";

type Reason = { type: "company" | "platform"; id: number; name: string };
type Entry = { game: Game; date: string | null; precision: Precision; platforms: Platform[]; reasons: Reason[] };
type Planning = { dated: Entry[]; to_confirm: Entry[] };

const WEEKDAYS = ["Dimanche", "Lundi", "Mardi", "Mercredi", "Jeudi", "Vendredi", "Samedi"];
const sameReason = (a: Reason, b: Reason) => a.type === b.type && a.id === b.id;

/** « Jeudi 14 », sous un titre de mois. */
function weekdayLabel(date: string) {
  const [year, month, day] = date.split("-").map(Number);
  const weekday = new Date(Date.UTC(year, month - 1, day)).getUTCDay();
  return `${WEEKDAYS[weekday]} ${day === 1 ? "1er" : day}`;
}

/** « Studio suivi : FromSoftware », « Consoles suivies : PC, PS5 ». */
function reasonLabels(reasons: Reason[]) {
  const companies = reasons.filter((r) => r.type === "company").map((r) => r.name).sort();
  const consoles = reasons.filter((r) => r.type === "platform").map((r) => r.name).sort();
  return [
    companies.length && `${companies.length > 1 ? "Studios suivis" : "Studio suivi"} : ${companies.join(", ")}`,
    consoles.length && `${consoles.length > 1 ? "Consoles suivies" : "Console suivie"} : ${consoles.join(", ")}`,
  ].filter((x): x is string => Boolean(x));
}

export function PlanningScreen() {
  const planning = useQuery({ queryKey: ["planning"], queryFn: () => api<Planning>("planning") });
  const follows = useFollows();
  const [filter, setFilter] = useState<Reason | null>(null);
  const [showsFilter, setShowsFilter] = useState(false);
  const [showsUndated, setShowsUndated] = useState(false);
  const undatedRef = useRef<HTMLButtonElement>(null);

  const all = planning.data;
  // Studios puis consoles qui ont au moins une sortie.
  const reasons: Reason[] = [];
  for (const entry of [...(all?.dated ?? []), ...(all?.to_confirm ?? [])])
    for (const r of entry.reasons) if (!reasons.some((x) => sameReason(x, r))) reasons.push(r);
  reasons.sort((a, b) => (a.type === b.type ? a.name.localeCompare(b.name, "fr") : a.type === "company" ? -1 : 1));
  // Un studio qu'on ne suit plus emporte son filtre.
  const active = filter && reasons.some((r) => sameReason(r, filter)) ? filter : null;
  const keep = (e: Entry) => !active || e.reasons.some((r) => sameReason(r, active));
  const dated = (all?.dated ?? []).filter((e) => e.date && keep(e));
  const toConfirm = (all?.to_confirm ?? []).filter(keep);

  // Groupées par date ; titre du mois sur la première date du mois.
  const days: { date: string; month: string | null; entries: Entry[] }[] = [];
  let month = "";
  for (const entry of [...dated].sort((a, b) => (a.date! < b.date! ? -1 : a.date! > b.date! ? 1 : 0))) {
    const last = days[days.length - 1];
    if (last?.date === entry.date) last.entries.push(entry);
    else {
      const title = dayLabel(entry.date!, "month");
      days.push({ date: entry.date!, month: title === month ? null : title, entries: [entry] });
      month = title;
    }
  }

  // Après l'affichage de la section dépliée : la page a pris sa hauteur finale.
  const [jump, setJump] = useState(0);
  useEffect(() => {
    if (jump) undatedRef.current?.scrollIntoView({ block: "start" });
  }, [jump]);
  const showUndated = () => {
    setShowsUndated(true);
    setJump((n) => n + 1);
  };

  return (
    <div className="screen">
      <ScreenHeader title="Planning" />
      <div className="content-narrow">
        <div className="row" style={{ gap: 20, marginBottom: 16 }}>
          <Link className="link" to="/reglages/suivis">
            <Bookmark size={18} aria-hidden /> Suivis
          </Link>
          {reasons.length > 1 && (
            <button className="link" onClick={() => setShowsFilter(true)} aria-label={active ? `Filtrer : ${active.name}` : "Filtrer"}>
              <ListFilter size={18} aria-hidden /> {active?.name ?? "Filtrer"}
            </button>
          )}
          {dated.length > 0 && toConfirm.length > 0 && (
            <button className="link" onClick={showUndated}>
              À confirmer
            </button>
          )}
        </div>

        {planning.error && !all ? (
          <LoadFailure message={planning.error.message} retry={() => planning.refetch()} />
        ) : !all ? (
          <Loading />
        ) : days.length === 0 && toConfirm.length === 0 ? (
          follows.data && (follows.data.companies.length || follows.data.platforms.length) ? (
            <EmptyState title="Rien de prévu" message="Aucune sortie annoncée pour tes studios et consoles suivis." />
          ) : (
            <div className="stack" style={{ alignItems: "center" }}>
              <EmptyState title="Rien de prévu" message="Suis un studio ou une console pour voir ses sorties à venir." />
              <Link className="link" to="/reglages/suivis">
                Choisir des consoles
              </Link>
            </div>
          )
        ) : (
          <div className="stack" style={{ gap: 16 }}>
            {days.map((group, index) => (
              <div key={group.date} className="stack" style={{ gap: 12 }}>
                {group.month && (
                  <h2 className="title" style={{ marginTop: index ? 16 : 0 }}>
                    {group.month[0].toUpperCase() + group.month.slice(1)}
                  </h2>
                )}
                <h3 className="headline secondary" style={{ margin: 0 }}>{weekdayLabel(group.date)}</h3>
                {group.entries.map((entry) => (
                  <Row key={entry.game.id} entry={entry} showsDate={false} />
                ))}
              </div>
            ))}
            {toConfirm.length > 0 && (
              <>
                {/* Repliée : elle compte souvent des centaines de jeux. */}
                <button
                  ref={undatedRef}
                  className="row"
                  style={{ minHeight: 52, justifyContent: "space-between", flexWrap: "nowrap", scrollMarginTop: 16 }}
                  onClick={() => setShowsUndated(!showsUndated)}
                  aria-expanded={showsUndated}
                  aria-label={`Date à confirmer, ${counted(toConfirm.length, "jeu", "jeux")}`}
                >
                  <span className="row" style={{ gap: 10, alignItems: "baseline" }}>
                    <span className="title">Date à confirmer</span>
                    <span className="secondary">{toConfirm.length}</span>
                  </span>
                  {showsUndated ? <ChevronUp className="secondary" /> : <ChevronDown className="secondary" />}
                </button>
                {showsUndated && toConfirm.map((entry) => <Row key={`${entry.game.id}-tbd`} entry={entry} showsDate />)}
              </>
            )}
          </div>
        )}
      </div>
      {showsFilter && (
        <Dialog title="Filtrer" onClose={() => setShowsFilter(false)}>
          <div className="stack" style={{ gap: 20 }}>
            <div className="chips">
              <button className={`chip${!active ? " on" : ""}`} onClick={() => setFilter(null)}>
                Tout le planning
              </button>
            </div>
            {(["company", "platform"] as const).map((type) => {
              const options = reasons.filter((r) => r.type === type);
              if (!options.length) return null;
              return (
                <section key={type} className="stack" style={{ gap: 10 }}>
                  <h3 className="headline" style={{ margin: 0 }}>{type === "company" ? "Studios" : "Consoles"}</h3>
                  <div className="chips">
                    {options.map((r) => {
                      const on = active !== null && sameReason(active, r);
                      return (
                        <button key={`${r.type}${r.id}`} className={`chip${on ? " on" : ""}`} aria-pressed={on} onClick={() => setFilter(r)}>
                          {r.name}
                        </button>
                      );
                    })}
                  </div>
                </section>
              );
            })}
            <button className="btn-filled btn-block" onClick={() => setShowsFilter(false)}>
              Terminé
            </button>
          </div>
        </Dialog>
      )}
    </div>
  );
}

function Row({ entry, showsDate }: { entry: Entry; showsDate: boolean }) {
  return (
    <Link to={`/jeu/${entry.game.id}`} state={{ game: entry.game }} className="row" style={{ flexWrap: "nowrap", gap: 14 }}>
      <div style={{ width: 56, flex: "none" }}>
        <Cover game={entry.game} size="cover_small_2x" />
      </div>
      <div className="stack" style={{ gap: 4, minWidth: 0 }}>
        <span className="headline">{entry.game.name}</span>
        {showsDate && <span className="caption">{entry.date ? dayLabel(entry.date, entry.precision) : "Sans date"}</span>}
        <span className="caption secondary">{entry.platforms.map(shortName).join(", ")}</span>
        {reasonLabels(entry.reasons).map((label) => (
          <span key={label} className="caption accent">{label}</span>
        ))}
      </div>
    </Link>
  );
}
