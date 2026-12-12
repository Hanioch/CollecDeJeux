import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { useSignedIn } from "./auth";
import { api } from "./api";

export type Visibility = { is_public: boolean; show_reviews: boolean; show_tier_lists: boolean; show_collection: boolean };

export type Me = Partial<Visibility> & {
  email: string;
  /** Null tant qu'aucun pseudo n'est choisi, ou après un retrait par la modération. */
  handle: string | null;
  /** Prochain changement de pseudo possible (un tous les 30 jours). */
  handle_change_available_at: string | null;
  favorite_genre_ids: number[];
  rules_accepted?: boolean;
  public_suspended?: boolean;
};

export function useMe() {
  return useQuery({ queryKey: ["me"], queryFn: () => api<Me>("me"), enabled: useSignedIn() });
}

/** Ce que le profil public montre, avec les valeurs par défaut de l'iPhone. */
export function visibilityOf(me: Me): Visibility {
  return {
    is_public: me.is_public ?? false,
    show_reviews: me.show_reviews ?? true,
    show_tier_lists: me.show_tier_lists ?? true,
    show_collection: me.show_collection ?? false,
  };
}

/** Date tant que le pseudo ne peut pas encore changer, sinon null. */
export function handleLockedUntil(me: Me) {
  const date = me.handle_change_available_at ? new Date(me.handle_change_available_at) : null;
  return date && date > new Date() ? date : null;
}

type Change =
  | { favorite_genre_ids: number[] }
  | { handle: string }
  | (Visibility & { accept_rules?: boolean });

export function useUpdateMe() {
  const queries = useQueryClient();
  return useMutation({
    mutationFn: (change: Change) => api<Me>("me", { method: "PATCH", body: change }),
    onSuccess: (me) => {
      queries.setQueryData(["me"], me);
      queries.invalidateQueries({ queryKey: ["news"] });
    },
  });
}
