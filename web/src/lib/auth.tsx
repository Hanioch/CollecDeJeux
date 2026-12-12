import { useQueryClient } from "@tanstack/react-query";
import { createContext, useCallback, useContext, useEffect, useRef, useState, type ReactNode } from "react";
import { api, refresh, setAccess, setSignedOutHandler } from "./api";

type State = "loading" | "signedIn" | "signedOut";

type Auth = {
  state: State;
  /** Vrai après « Me déconnecter » ou une suppression de compte : pas de page à retrouver ensuite. */
  leftOnPurpose: boolean;
  /** Après une connexion, une inscription ou un nouveau mot de passe. */
  signedIn: (access: string) => void;
  signOut: () => Promise<void>;
  /** Raison affichée dans la fenêtre « Connecte-toi », ou null quand elle est fermée. */
  prompt: string | null;
  /** Visiteur sans compte : ouvre la fenêtre et renvoie faux. Connecté : renvoie vrai. */
  requireAccount: (reason: string) => boolean;
  closePrompt: () => void;
};

const Context = createContext<Auth | null>(null);

export function AuthProvider({ children }: { children: ReactNode }) {
  const [state, setState] = useState<State>("loading");
  const [leftOnPurpose, setLeftOnPurpose] = useState(false);
  const [prompt, setPrompt] = useState<string | null>(null);
  const queries = useQueryClient();
  const current = useRef<State>("loading");
  current.current = state;

  const signedOut = useCallback(() => {
    setAccess(null);
    // Les données du compte partent ; un visiteur n'en avait pas, le catalogue reste en cache.
    if (current.current === "signedIn") queries.clear();
    setState("signedOut");
  }, [queries]);

  useEffect(() => {
    setSignedOutHandler(signedOut);
    refresh().then((ok) => setState(ok ? "signedIn" : "signedOut"));
  }, [signedOut]);

  const value: Auth = {
    state,
    leftOnPurpose,
    prompt,
    requireAccount: (reason) => {
      if (current.current === "signedIn") return true;
      setPrompt(reason);
      return false;
    },
    closePrompt: () => setPrompt(null),
    signedIn: (access) => {
      setPrompt(null);
      setLeftOnPurpose(false);
      setAccess(access);
      setState("signedIn");
    },
    signOut: async () => {
      setLeftOnPurpose(true);
      await api("auth/web/logout", { method: "POST", auth: false }).catch(() => {});
      signedOut();
    },
  };
  return <Context.Provider value={value}>{children}</Context.Provider>;
}

export function useAuth() {
  const auth = useContext(Context);
  if (!auth) throw new Error("useAuth hors de AuthProvider");
  return auth;
}

/** Vrai une fois connecté : les requêtes du compte n'ont pas lieu pour un visiteur. */
export function useSignedIn() {
  return useAuth().state === "signedIn";
}
