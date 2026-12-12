import { LogIn, type LucideIcon } from "lucide-react";
import type { ReactNode } from "react";
import { Link, useLocation } from "react-router-dom";
import { useAuth } from "../lib/auth";
import { Dialog } from "./ui";

/** Les liens de connexion gardent la page en cours, pour y revenir ensuite. */
function useFrom() {
  const location = useLocation();
  return { from: location.pathname + location.search };
}

function SignInButtons({ onClick }: { onClick?: () => void }) {
  const from = useFrom();
  return (
    <div className="stack" style={{ gap: 10, width: "100%" }}>
      <Link className="btn-filled btn-block" to="/connexion" state={from} onClick={onClick}>
        Se connecter
      </Link>
      <Link className="btn-outline btn-block" to="/inscription" state={from} onClick={onClick}>
        Créer un compte
      </Link>
    </div>
  );
}

/** Écran réservé aux comptes : un visiteur voit une invitation à se connecter à la place. */
export function AccountOnly({
  title,
  icon: Icon,
  message,
  children,
}: {
  title: string;
  icon: LucideIcon;
  message: string;
  children: ReactNode;
}) {
  const { state } = useAuth();
  if (state === "signedIn") return children;
  return (
    <div className="screen">
      <h1 className="large-title">{title}</h1>
      <div className="account-only">
        <span className="account-icon">
          <Icon size={30} aria-hidden />
        </span>
        <h2 className="title2">Connecte-toi pour continuer</h2>
        <p className="secondary">{message}</p>
        <SignInButtons />
      </div>
    </div>
  );
}

/** Fenêtre ouverte quand un visiteur touche une action réservée aux comptes. */
export function AccountPrompt() {
  const { prompt, closePrompt } = useAuth();
  if (!prompt) return null;
  return (
    <Dialog title="Connecte-toi" onClose={closePrompt}>
      <div className="stack" style={{ alignItems: "center", textAlign: "center" }}>
        <span className="account-icon">
          <LogIn size={26} aria-hidden />
        </span>
        <p className="secondary">{prompt}</p>
        <SignInButtons onClick={closePrompt} />
      </div>
    </Dialog>
  );
}
