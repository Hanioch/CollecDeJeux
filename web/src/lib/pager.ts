import { useInfiniteQuery } from "@tanstack/react-query";
import { api } from "./api";
import type { Game, Page } from "./types";

/** Liste de jeux paginée par le serveur (`?page=`). */
export function useGamePages(path: string | null, params: Record<string, string> = {}) {
  const query = useInfiniteQuery({
    queryKey: ["pages", path, params],
    enabled: path !== null,
    initialPageParam: 1,
    queryFn: ({ pageParam }) => {
      const search = new URLSearchParams({ ...params, page: String(pageParam) });
      return api<Page<Game>>(`${path}?${search}`);
    },
    getNextPageParam: (last) => last.next_page ?? undefined,
  });
  // IGDB peut renvoyer un même jeu sur deux pages.
  const seen = new Set<number>();
  const games = (query.data?.pages ?? []).flatMap((page) => page.results).filter((g) => !seen.has(g.id) && seen.add(g.id));
  return { ...query, games };
}
