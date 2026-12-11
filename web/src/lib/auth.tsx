import { useQueryClient } from "@tanstack/react-query";
import { createContext, useCallback, useContext, useEffect, useState, type ReactNode } from "react";
import { api, refresh, setAccess, setSignedOutHandler } from "./api";

type State = "loading" | "signedIn" | "signedOut";

type Auth = {
  state: State;
  /** Vrai après « Me déconnecter » ou une suppression de compte : pas de page à retrouver ensuite. */
  leftOnPurpose: boolean;
  /** Après une connexion, une inscription ou un nouveau mot de passe. */
  signedIn: (access: string) => void;
  signOut: () => Promise<void>;
};

const Context = createContext<Auth | null>(null);

export function AuthProvider({ children }: { children: ReactNode }) {
  const [state, setState] = useState<State>("loading");
  const [leftOnPurpose, setLeftOnPurpose] = useState(false);
  const queries = useQueryClient();

  const signedOut = useCallback(() => {
    setAccess(null);
    queries.clear();
    setState("signedOut");
  }, [queries]);

  useEffect(() => {
    setSignedOutHandler(signedOut);
    refresh().then((ok) => setState(ok ? "signedIn" : "signedOut"));
  }, [signedOut]);

  const value: Auth = {
    state,
    leftOnPurpose,
    signedIn: (access) => {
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
