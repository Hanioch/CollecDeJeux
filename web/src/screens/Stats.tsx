import { useQuery } from "@tanstack/react-query";
import { Back } from "../components/Back";
import { EmptyState } from "../components/GameList";
import { LoadFailure, Loading } from "../components/ui";
import { api } from "../lib/api";
import { useCollection } from "../lib/library";
import { STATUSES, statusLabel } from "../lib/types";

type Line = { id: number | string; name: string; count: number };

/** Statut et console viennent de la collection. Les genres sont comptés par le serveur. */
export function Stats() {
  const collection = useCollection();
  const genres = useQuery({ queryKey: ["stats"], queryFn: () => api<{ by_genre: Line[] }>("stats"), staleTime: 0 });
  const items = collection.data;

  let body;
  if (collection.error) body = <LoadFailure message={collection.error.message} retry={() => collection.refetch()} />;
  else if (!items) body = <Loading />;
  else if (!items.length) body = <EmptyState title="Pas encore de statistiques" message="Ajoute un jeu à ta collection." />;
  else {
    const byStatus = STATUSES.map((status) => ({ id: status, name: statusLabel[status], count: items.filter((i) => i.status === status).length }));
    const platforms = new Map<number, Line>();
    for (const item of items) {
      const line = platforms.get(item.platform.id) ?? { id: item.platform.id, name: item.platform.name, count: 0 };
      line.count += 1;
      platforms.set(item.platform.id, line);
    }
    const byPlatform = [...platforms.values()].sort((a, b) => b.count - a.count || a.name.localeCompare(b.name, "fr"));
    body = (
      <div className="stack" style={{ gap: 32 }}>
        <StatSection title="Par statut" lines={byStatus} />
        <StatSection title="Par console" lines={byPlatform} />
        {genres.data ? (
          <StatSection title="Par genre" note="Un jeu peut compter dans plusieurs genres." lines={genres.data.by_genre} />
        ) : genres.error ? (
          <LoadFailure message={genres.error.message} retry={() => genres.refetch()} />
        ) : (
          <Loading />
        )}
      </div>
    );
  }

  return (
    <div className="screen">
      <div className="content-narrow">
        <Back fallback="/collection" />
        <h1 className="large-title" style={{ marginBottom: 20 }}>Statistiques</h1>
        {body}
      </div>
    </div>
  );
}

function StatSection({ title, note, lines }: { title: string; note?: string; lines: Line[] }) {
  if (!lines.length) return null;
  const longest = Math.max(1, ...lines.map((l) => l.count));
  return (
    <section className="stack" style={{ gap: 14 }}>
      <div className="stack" style={{ gap: 4 }}>
        <h2 className="title">{title}</h2>
        {note && <span className="caption secondary">{note}</span>}
      </div>
      {lines.map((line) => (
        <div key={line.id} className="stack" style={{ gap: 6 }}>
          <div className="row" style={{ justifyContent: "space-between", flexWrap: "nowrap" }}>
            <span>{line.name}</span>
            <span className="headline" style={{ fontVariantNumeric: "tabular-nums" }}>{line.count}</span>
          </div>
          <div className="stat-bar" aria-hidden>
            <span style={{ width: `${(100 * line.count) / longest}%` }} />
          </div>
        </div>
      ))}
    </section>
  );
}
