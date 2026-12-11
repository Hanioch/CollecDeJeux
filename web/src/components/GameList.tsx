import { useEffect, useRef } from "react";
import { Link } from "react-router-dom";
import { dayLabel } from "../lib/dates";
import type { useGamePages } from "../lib/pager";
import { shortName, type Game } from "../lib/types";
import { Cover, LoadFailure, Loading } from "./ui";

export function releaseLabel(game: Game) {
  return game.first_release_date ? dayLabel(game.first_release_date, game.release_precision ?? "year") : null;
}

export function GameRow({ game, children }: { game: Game; children?: React.ReactNode }) {
  const release = releaseLabel(game);
  return (
    <div className="row" style={{ flexWrap: "nowrap", gap: 14, alignItems: "center" }}>
      <div style={{ width: 56, flex: "none" }}>
        <Cover game={game} size="cover_small_2x" />
      </div>
      <div className="stack" style={{ gap: 4, minWidth: 0 }}>
        <span className="headline">{game.name}</span>
        {release && <span className="caption secondary">{release}</span>}
        {game.platforms.length > 0 && <span className="caption secondary">{game.platforms.map(shortName).join(", ")}</span>}
        {children}
      </div>
    </div>
  );
}

export function GameLink({ game, children }: { game: Game; children?: React.ReactNode }) {
  return (
    <Link to={`/jeu/${game.id}`} state={{ game }} className="list-row">
      <GameRow game={game}>{children}</GameRow>
    </Link>
  );
}

/** Appelle `onVisible` quand l'élément approche de l'écran. */
export function useNearScreen(onVisible: () => void, enabled: boolean) {
  const ref = useRef<HTMLDivElement>(null);
  const callback = useRef(onVisible);
  callback.current = onVisible;
  useEffect(() => {
    const element = ref.current;
    if (!element || !enabled) return;
    const observer = new IntersectionObserver((entries) => entries[0].isIntersecting && callback.current(), {
      rootMargin: "600px",
    });
    observer.observe(element);
    return () => observer.disconnect();
  }, [enabled]);
  return ref;
}

/** Lignes d'une liste paginée, avec chargement, erreur et liste vide. */
export function GameList({
  pager,
  emptyTitle,
  emptyMessage,
}: {
  pager: ReturnType<typeof useGamePages>;
  emptyTitle: string;
  emptyMessage: string;
}) {
  const more = useNearScreen(() => pager.fetchNextPage(), pager.hasNextPage && !pager.isFetching && !pager.isError);
  return (
    <div>
      {pager.games.map((game) => (
        <GameLink key={game.id} game={game} />
      ))}
      <div ref={more} />
      {pager.isError ? (
        <LoadFailure message={pager.error.message} retry={() => (pager.games.length ? pager.fetchNextPage() : pager.refetch())} />
      ) : pager.isFetching ? (
        <Loading />
      ) : (
        pager.isSuccess && pager.games.length === 0 && <EmptyState title={emptyTitle} message={emptyMessage} />
      )}
    </div>
  );
}

export function EmptyState({ title, message }: { title: string; message: string }) {
  return (
    <div className="center stack" style={{ textAlign: "center", gap: 6 }}>
      <span className="headline">{title}</span>
      <span className="secondary">{message}</span>
    </div>
  );
}
