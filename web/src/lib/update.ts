import { useEffect } from "react";
import { useLocation } from "react-router-dom";

/** Nom du fichier de l'app chargée : il change à chaque mise en ligne. */
const BUNDLE = /\/app\/assets\/index-[\w-]+\.js/;
const loaded = document.querySelector<HTMLScriptElement>('script[type="module"][src*="/assets/index-"]')?.src.match(BUNDLE)?.[0];
let outdated = false;

async function check() {
  if (!loaded || outdated) return;
  try {
    const page = await fetch("/app/", { cache: "no-store" }).then((r) => r.text());
    const latest = page.match(BUNDLE)?.[0];
    outdated = !!latest && latest !== loaded;
  } catch {
    // Hors ligne : on réessaiera plus tard.
  }
}

/**
 * Un onglet resté ouvert pendant une mise en ligne garde l'ancien code.
 * On regarde s'il y a du nouveau au retour sur l'onglet et toutes les 10 minutes ;
 * le rechargement attend le prochain changement de page, pour ne jamais effacer une saisie.
 */
export function useFreshVersion() {
  const { pathname } = useLocation();

  useEffect(() => {
    const onVisible = () => document.visibilityState === "visible" && void check();
    document.addEventListener("visibilitychange", onVisible);
    const timer = setInterval(check, 10 * 60_000);
    return () => {
      document.removeEventListener("visibilitychange", onVisible);
      clearInterval(timer);
    };
  }, []);

  useEffect(() => {
    if (outdated) window.location.reload();
  }, [pathname]);
}
