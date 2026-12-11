import { ChevronLeft } from "lucide-react";
import { useNavigate } from "react-router-dom";

/** Retour à l'écran précédent ; sans historique (lien ouvert directement), vers `fallback`. */
export function Back({ fallback = "/collection" }: { fallback?: string }) {
  const navigate = useNavigate();
  return (
    <button className="back" onClick={() => (window.history.state?.idx > 0 ? navigate(-1) : navigate(fallback))}>
      <ChevronLeft size={20} aria-hidden /> Retour
    </button>
  );
}
