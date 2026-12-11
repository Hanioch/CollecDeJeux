import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { api } from "./api";
import type { CollectionItem, Format, Game, Platform, Review, Status, WishlistItem } from "./types";

/** Collection, envies et avis : chargés une fois, partagés par tous les écrans. */
export function useCollection() {
  return useQuery({ queryKey: ["collection"], queryFn: () => api<CollectionItem[]>("collection") });
}

export function useWishlist() {
  return useQuery({ queryKey: ["wishlist"], queryFn: () => api<WishlistItem[]>("wishlist") });
}

export function useReviews() {
  return useQuery({ queryKey: ["reviews"], queryFn: () => api<Review[]>("reviews") });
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
    mutationFn: (items: CollectionItem[]) =>
      api<CollectionItem[]>("collection", { method: "POST", body: { items: items.map(itemUpload) } }),
    onMutate: (items) => {
      // L'écran change tout de suite ; le serveur confirme ensuite.
      queries.setQueryData<CollectionItem[]>(["collection"], (old = []) => {
        const byId = new Map(old.map((item) => [item.id, item]));
        for (const item of items) byId.set(item.id, item);
        return [...byId.values()];
      });
    },
    onSettled: () => queries.invalidateQueries({ queryKey: ["collection"] }),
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
