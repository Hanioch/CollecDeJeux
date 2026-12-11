import { useQuery } from "@tanstack/react-query";
import { useLocation, useParams } from "react-router-dom";
import { Back } from "../components/Back";
import { GameList } from "../components/GameList";
import { api } from "../lib/api";
import { apiPath, knownTitle, type Kind } from "../lib/discover";
import { useGamePages } from "../lib/pager";
import type { Named, Platform } from "../lib/types";

/** Jeux les mieux notés d'un genre, d'un thème ou d'une console. */
export function GameListScreen({ kind }: { kind: Kind }) {
  const id = Number(useParams().id);
  const given = (useLocation().state as { name?: string } | null)?.name;
  const pager = useGamePages(apiPath(kind, id));
  // Adresse ouverte directement : le nom vient du serveur.
  const genres = useQuery({ queryKey: ["genres"], queryFn: () => api<Named[]>("genres"), staleTime: Infinity, enabled: !given && kind === "genre" });
  const platforms = useQuery({ queryKey: ["platforms"], queryFn: () => api<Platform[]>("platforms"), staleTime: Infinity, enabled: !given && kind === "console" });
  const title =
    given ??
    knownTitle(kind, id) ??
    (kind === "genre" ? genres.data?.find((g) => g.id === id)?.name : platforms.data?.find((p) => p.id === id)?.name) ??
    "";

  return (
    <div className="screen">
      <div className="content-narrow">
        <Back fallback="/recherche" />
        <h1 className="large-title" style={{ marginBottom: 12 }}>{title}</h1>
        <GameList
          pager={pager}
          emptyTitle="Aucun jeu"
          emptyMessage={kind === "genre" ? "IGDB n'a pas de jeu noté dans ce genre." : "IGDB n'a pas de jeu noté ici."}
        />
      </div>
    </div>
  );
}
