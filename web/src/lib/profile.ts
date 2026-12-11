import { useQuery } from "@tanstack/react-query";
import { api } from "./api";

export type Me = {
  email: string;
  handle: string | null;
  favorite_genre_ids: number[];
  [key: string]: unknown;
};

export function useMe() {
  return useQuery({ queryKey: ["me"], queryFn: () => api<Me>("me") });
}
