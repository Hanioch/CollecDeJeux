import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { useSignedIn } from "./auth";
import { api } from "./api";
import { TOP_SIZE, type CollectionItem, type Format, type Game, type Platform, type Review, type Status, type TierList, type WishlistItem } from "./types";

/** Collection, envies et avis : chargés une fois, partagés par tous les écrans. */
export function useCollection() {
  return useQuery({ queryKey: ["collection"], queryFn: () => api<CollectionItem[]>("collection"), enabled: useSignedIn() });
}

export function useWishlist() {
  return useQuery({ queryKey: ["wishlist"], queryFn: () => api<WishlistItem[]>("wishlist"), enabled: useSignedIn() });
}

export function useReviews() {
  return useQuery({ queryKey: ["reviews"], queryFn: () => api<Review[]>("reviews"), enabled: useSignedIn() });
}

const now = () => new Date().toISOString();

export function itemUpload(item: CollectionItem) {
  return {
    id: item.id,
    game_id: item.game.id,
    platform_id: item.platform.id,
    added_at: item.added_at,
    modified_at: now(),
    format: item.format,
    edition: item.edition,
    status: item.status,
  };
}

export function newItem(game: Game, platform: Platform, format: Format, edition: string, status: Status): CollectionItem {
  const date = now();
  return { id: crypto.randomUUID(), game, platform, format, edition, status, added_at: date, modified_at: date };
}

/** Enregistre des exemplaires (création ou modification). */
export function useSaveItems() {
  const queries = useQueryClient();
  return useMutation({
    mutationFn: async (items: CollectionItem[]) => {
      const saved = await api<CollectionItem[]>("collection", { method: "POST", body: { items: items.map(itemUpload) } });
      // Posséder un jeu retire l'envie sur la même plateforme, comme sur l'iPhone.
      const wishes = queries.getQueryData<WishlistItem[]>(["wishlist"]) ?? [];
      const owned = wishes.filter((w) => items.some((i) => i.game.id === w.game.id && i.platform.id === w.platform.id));
      await Promise.all(owned.map((w) => api(`wishlist/${w.id}`, { method: "DELETE" })));
      return saved;
    },
    onMutate: (items) => {
      // L'écran change tout de suite ; le serveur confirme ensuite.
      queries.setQueryData<CollectionItem[]>(["collection"], (old = []) => {
        const byId = new Map(old.map((item) => [item.id, item]));
        for (const item of items) byId.set(item.id, item);
        return [...byId.values()];
      });
    },
    onSettled: () => {
      queries.invalidateQueries({ queryKey: ["collection"] });
      queries.invalidateQueries({ queryKey: ["wishlist"] });
    },
  });
}

export function useDeleteItem() {
  const queries = useQueryClient();
  return useMutation({
    mutationFn: (id: string) => api(`collection/${id}`, { method: "DELETE" }),
    onMutate: (id) =>
      queries.setQueryData<CollectionItem[]>(["collection"], (old = []) => old.filter((item) => item.id !== id)),
    onSettled: () => queries.invalidateQueries({ queryKey: ["collection"] }),
  });
}

/** Ajoute ou retire l'envie d'un jeu sur une console. */
export function useToggleWish() {
  const queries = useQueryClient();
  return useMutation({
    mutationFn: async ({ game, platform }: { game: Game; platform: Platform }) => {
      const wishes = queries.getQueryData<WishlistItem[]>(["wishlist"]) ?? [];
      const existing = wishes.find((wish) => wish.game.id === game.id && wish.platform.id === platform.id);
      if (existing) return api(`wishlist/${existing.id}`, { method: "DELETE" });
      const date = now();
      const item = { id: crypto.randomUUID(), game_id: game.id, platform_id: platform.id, added_at: date, modified_at: date };
      return api("wishlist", { method: "POST", body: { items: [item] } });
    },
    onSettled: () => queries.invalidateQueries({ queryKey: ["wishlist"] }),
  });
}

/** Retire plusieurs envies d'un coup, depuis la sélection de la Collection. */
export function useDeleteWishes() {
  const queries = useQueryClient();
  return useMutation({
    mutationFn: (ids: string[]) => Promise.all(ids.map((id) => api(`wishlist/${id}`, { method: "DELETE" }))),
    onMutate: (ids) =>
      queries.setQueryData<WishlistItem[]>(["wishlist"], (old = []) => old.filter((wish) => !ids.includes(wish.id))),
    onSettled: () => queries.invalidateQueries({ queryKey: ["wishlist"] }),
  });
}

export function useSaveReview() {
  const queries = useQueryClient();
  return useMutation({
    mutationFn: (review: Review) =>
      api("reviews", {
        method: "POST",
        body: {
          items: [
            {
              id: review.id,
              game_id: review.game.id,
              score: review.score,
              text: review.text,
              top_rank: review.top_rank,
              added_at: review.added_at,
              modified_at: new Date().toISOString(),
            },
          ],
        },
      }),
    onMutate: (review) =>
      queries.setQueryData<Review[]>(["reviews"], (old = []) => [...old.filter((r) => r.id !== review.id), review]),
    onSettled: () => queries.invalidateQueries({ queryKey: ["reviews"] }),
  });
}

export function useDeleteReview() {
  const queries = useQueryClient();
  return useMutation({
    mutationFn: (id: string) => api(`reviews/${id}`, { method: "DELETE" }),
    onMutate: (id) => queries.setQueryData<Review[]>(["reviews"], (old = []) => old.filter((r) => r.id !== id)),
    onSettled: () => queries.invalidateQueries({ queryKey: ["reviews"] }),
  });
}

const reviewUpload = (review: Review) => ({
  id: review.id,
  game_id: review.game.id,
  score: review.score,
  text: review.text,
  top_rank: review.top_rank,
  added_at: review.added_at,
  modified_at: review.modified_at,
});

/** Range le Top dans cet ordre. Les avis absents de la liste en sortent. */
export function useSetTop() {
  const queries = useQueryClient();
  return useMutation({
    mutationFn: async (ordered: Review[]) => {
      const reviews = queries.getQueryData<Review[]>(["reviews"]) ?? [];
      const ranks = new Map(ordered.slice(0, TOP_SIZE).map((r, i) => [r.id, i + 1]));
      const date = new Date().toISOString();
      const changed = reviews
        .filter((r) => r.top_rank !== (ranks.get(r.id) ?? null))
        .map((r) => ({ ...r, top_rank: ranks.get(r.id) ?? null, modified_at: date }));
      if (!changed.length) return;
      queries.setQueryData<Review[]>(["reviews"], (old = []) => old.map((r) => changed.find((c) => c.id === r.id) ?? r));
      await api("reviews", { method: "POST", body: { items: changed.map(reviewUpload) } });
    },
    onSettled: () => queries.invalidateQueries({ queryKey: ["reviews"] }),
  });
}

export function useTierLists() {
  return useQuery({ queryKey: ["tierlists"], queryFn: () => api<TierList[]>("tierlists"), enabled: useSignedIn() });
}

export function useSaveTierList() {
  const queries = useQueryClient();
  return useMutation({
    mutationFn: (list: TierList) =>
      api("tierlists", {
        method: "POST",
        body: {
          items: [
            {
              id: list.id,
              title: list.title,
              tiers: list.tiers.map((t) => ({ name: t.name, game_ids: t.games.map((g) => g.id) })),
              unranked_ids: list.unranked.map((g) => g.id),
              added_at: list.added_at,
              modified_at: list.modified_at,
            },
          ],
        },
      }),
    onMutate: (list) =>
      queries.setQueryData<TierList[]>(["tierlists"], (old = []) =>
        old.some((l) => l.id === list.id) ? old.map((l) => (l.id === list.id ? list : l)) : [list, ...old],
      ),
    onSettled: () => queries.invalidateQueries({ queryKey: ["tierlists"] }),
  });
}

export function useDeleteTierList() {
  const queries = useQueryClient();
  return useMutation({
    mutationFn: (id: string) => api(`tierlists/${id}`, { method: "DELETE" }),
    onMutate: (id) => queries.setQueryData<TierList[]>(["tierlists"], (old = []) => old.filter((l) => l.id !== id)),
    onSettled: () => queries.invalidateQueries({ queryKey: ["tierlists"] }),
  });
}

/** Jeux de la collection, un par jeu, dans l'ordre d'ajout. */
export function ownedGames(items: CollectionItem[]): Game[] {
  const seen = new Set<number>();
  return [...items]
    .sort((a, b) => (a.added_at < b.added_at ? -1 : a.added_at > b.added_at ? 1 : 0))
    .map((i) => i.game)
    .filter((g) => !seen.has(g.id) && seen.add(g.id));
}
