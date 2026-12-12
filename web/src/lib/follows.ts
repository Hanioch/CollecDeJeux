import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { useSignedIn } from "./auth";
import { api } from "./api";
import type { Company, Platform } from "./types";

type Follows = { companies: Company[]; platforms: Platform[] };

/** Studios et consoles suivis : ils alimentent le planning. */
export function useFollows() {
  return useQuery({ queryKey: ["follows"], queryFn: () => api<Follows>("follows"), enabled: useSignedIn() });
}

export function useToggleFollow() {
  const queries = useQueryClient();
  return useMutation({
    mutationFn: ({ kind, item, on }: { kind: "companies" | "platforms"; item: Company | Platform; on: boolean }) =>
      api(`follows/${kind}/${item.id}`, { method: on ? "PUT" : "DELETE" }),
    onMutate: ({ kind, item, on }) =>
      queries.setQueryData<Follows>(["follows"], (old) => {
        if (!old) return old;
        const list = old[kind].filter((x) => x.id !== item.id);
        return { ...old, [kind]: on ? [...list, item] : list };
      }),
    onSettled: () => {
      queries.invalidateQueries({ queryKey: ["follows"] });
      queries.invalidateQueries({ queryKey: ["planning"] });
    },
  });
}
