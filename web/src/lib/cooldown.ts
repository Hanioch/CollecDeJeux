import { useEffect, useState } from "react";

/** Le serveur n'envoie pas plus d'un code par minute : le bouton « Renvoyer » attend autant. */
export const RESEND_DELAY = 60;

/** Secondes restantes avant de pouvoir recommencer. `start()` relance le décompte. */
export function useCooldown(seconds = RESEND_DELAY) {
  const [until, setUntil] = useState(0);
  const [now, setNow] = useState(() => Date.now());
  useEffect(() => {
    if (until <= now) return;
    const timer = setTimeout(() => setNow(Date.now()), 1000);
    return () => clearTimeout(timer);
  }, [until, now]);
  const left = Math.max(0, Math.ceil((until - now) / 1000));
  return {
    left,
    start: () => {
      const time = Date.now();
      setNow(time);
      setUntil(time + seconds * 1000);
    },
  };
}
