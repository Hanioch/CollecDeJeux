import { useQuery } from "@tanstack/react-query";
import { ListFilter, Tag } from "lucide-react";
import { useState } from "react";
import { Link } from "react-router-dom";
import { GameList } from "../components/GameList";
import { ScreenHeader } from "../components/Layout";
import { Dialog, LoadFailure, Loading, Segmented } from "../components/ui";
import { api } from "../lib/api";
import { useFollows } from "../lib/follows";
import { useGamePages } from "../lib/pager";
import { useSignedIn } from "../lib/auth";
import { useMe } from "../lib/profile";
import { useStored } from "../lib/stored";
import { counted, shortName, type Platform } from "../lib/types";

type Period = "recent" | "upcoming";
/** Switch 2, Switch, PS5, PS4, Xbox Series, Xbox One, PC, puis Mac, Linux, iOS, Android. */
const CURRENT = [508, 130, 167, 48, 169, 49, 6, 14, 3, 39, 34];

export function News() {
  const me = useMe();
  const [period, setPeriod] = useState<Period>("recent");
  // "" : toutes les plateformes.
  const [platformId, setPlatformId] = useStored<string>("newsPlatform", "");
  const [platformName, setPlatformName] = useStored<string>("newsPlatformName", "");
  const [showsFilter, setShowsFilter] = useState(false);
  // Les genres favoris sont lus par le serveur : la liste attend le profil pour se recharger avec lui.
  const genres = me.data?.favorite_genre_ids ?? [];
  // Un visiteur n'a pas de profil : toutes les sorties, tout de suite.
  const ready = !useSignedIn() || me.isSuccess || me.isError;
  const params: Record<string, string> = { period, genres: genres.join(",") };
  if (platformId) params.platform = platformId;
  const pager = useGamePages(ready ? "news" : null, params);

  return (
    <div className="screen">
      <ScreenHeader title="Nouveautés" />
      <div className="stack content-narrow" style={{ gap: 12 }}>
        <Segmented
          options={[
            ["recent", "Récentes"],
            ["upcoming", "À venir"],
          ]}
          value={period}
          onChange={setPeriod}
          label="Période"
        />
        <div className="row" style={{ gap: 20 }}>
          <Link className="link" to="/reglages/genres">
            <Tag size={18} aria-hidden /> {genres.length ? counted(genres.length, "genre", "genres") : "Tous les genres"}
          </Link>
          <button className="link" onClick={() => setShowsFilter(true)}>
            <ListFilter size={18} aria-hidden /> {platformId ? platformName : "Toutes les plateformes"}
          </button>
        </div>
        {ready ? (
          <GameList pager={pager} emptyTitle="Aucune sortie à afficher" emptyMessage="Ajoute des genres ou choisis une autre plateforme." />
        ) : (
          <Loading />
        )}
      </div>
      {showsFilter && (
        <PlatformFilter
          selected={platformId}
          onSelect={(p) => {
            setPlatformId(p ? String(p.id) : "");
            setPlatformName(p ? shortName(p) : "");
          }}
          onClose={() => setShowsFilter(false)}
        />
      )}
    </div>
  );
}

/** Plateformes qui reçoivent encore des jeux, plus celles qu'on suit. */
function PlatformFilter({ selected, onSelect, onClose }: { selected: string; onSelect: (p: Platform | null) => void; onClose: () => void }) {
  const platforms = useQuery({ queryKey: ["platforms"], queryFn: () => api<Platform[]>("platforms"), staleTime: Infinity });
  const follows = useFollows();
  const current = CURRENT.flatMap((id) => platforms.data?.find((p) => p.id === id) ?? []);
  const choices = [...current, ...(follows.data?.platforms ?? []).filter((p) => !CURRENT.includes(p.id))];
  return (
    <Dialog title="Plateforme" onClose={onClose}>
      <div className="stack" style={{ gap: 20 }}>
        {platforms.error ? (
          <LoadFailure message={platforms.error.message} retry={() => platforms.refetch()} />
        ) : !platforms.data ? (
          <Loading />
        ) : (
          <div className="chips">
            <button className={`chip${!selected ? " on" : ""}`} onClick={() => onSelect(null)} aria-pressed={!selected}>
              Toutes
            </button>
            {choices.map((p) => (
              <button key={p.id} className={`chip${selected === String(p.id) ? " on" : ""}`} onClick={() => onSelect(p)} aria-pressed={selected === String(p.id)}>
                {shortName(p)}
              </button>
            ))}
          </div>
        )}
        <button className="btn-filled btn-block" onClick={onClose}>
          Terminé
        </button>
      </div>
    </Dialog>
  );
}
