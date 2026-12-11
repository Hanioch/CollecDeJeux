import { X } from "lucide-react";
import { useEffect, useRef, useState, type ReactNode } from "react";
import { bandOf } from "../lib/caseStyle";
import { coverUrl, type Game, type Platform } from "../lib/types";

export function Cover({ game, size }: { game: Pick<Game, "name" | "cover_image_id">; size?: string }) {
  const [failed, setFailed] = useState(false);
  const url = coverUrl(game.cover_image_id, size);
  return (
    <div className="cover">
      {url && !failed ? (
        <img src={url} alt={game.name} loading="lazy" onError={() => setFailed(true)} />
      ) : (
        <span className="fallback">{game.name}</span>
      )}
    </div>
  );
}

/** Jaquette de la collection, avec le bandeau de sa console. */
export function BoxCover({ game, platform }: { game: Game; platform: Platform }) {
  const style = bandOf(platform);
  return (
    <div className="box-cover">
      <div className="band" style={{ background: style.band, color: style.text }}>
        {style.label}
      </div>
      <Cover game={game} />
    </div>
  );
}

export function Loading() {
  return (
    <div className="center" role="status" aria-label="Chargement">
      <div className="spinner" />
    </div>
  );
}

export function LoadFailure({ message, retry }: { message: string; retry: () => void }) {
  return (
    <div className="center stack" style={{ textAlign: "center" }}>
      <p className="secondary">{message}</p>
      <button className="btn-outline" onClick={retry}>
        Réessayer
      </button>
    </div>
  );
}

export function Segmented<T extends string>({
  options,
  value,
  onChange,
  label,
}: {
  options: [T, string][];
  value: T;
  onChange: (value: T) => void;
  label?: string;
}) {
  return (
    <div className="segmented" role="radiogroup" aria-label={label}>
      {options.map(([key, text]) => (
        <button
          key={key}
          type="button"
          role="radio"
          aria-checked={key === value}
          className={key === value ? "on" : ""}
          onClick={() => onChange(key)}
        >
          {text}
        </button>
      ))}
    </div>
  );
}

export function Dialog({
  title,
  onClose,
  children,
  dismissible = true,
}: {
  title: string;
  onClose: () => void;
  children: ReactNode;
  /** Faux : ni croix, ni Échap, ni clic à côté. */
  dismissible?: boolean;
}) {
  const ref = useRef<HTMLDivElement>(null);
  useEffect(() => {
    const previous = document.activeElement as HTMLElement | null;
    ref.current?.focus();
    const onKey = (event: KeyboardEvent) => dismissible && event.key === "Escape" && onClose();
    document.addEventListener("keydown", onKey);
    document.body.style.overflow = "hidden";
    return () => {
      document.removeEventListener("keydown", onKey);
      document.body.style.overflow = "";
      previous?.focus();
    };
  }, [onClose, dismissible]);
  return (
    <div className="overlay" onMouseDown={(event) => dismissible && event.target === event.currentTarget && onClose()}>
      <div className="dialog" role="dialog" aria-modal="true" aria-label={title} tabIndex={-1} ref={ref}>
        <div className="dialog-header">
          <h2 className="title2">{title}</h2>
          {dismissible && (
            <button className="icon-btn" onClick={onClose} aria-label="Fermer">
              <X size={20} />
            </button>
          )}
        </div>
        {children}
      </div>
    </div>
  );
}

export function Field({ label, error, children }: { label: string; error?: string; children: ReactNode }) {
  return (
    <label className="field">
      <span className="caption secondary">{label}</span>
      {children}
      {error && <span className="field-error">{error}</span>}
    </label>
  );
}
