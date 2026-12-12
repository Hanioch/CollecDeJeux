import { BarChart3, CalendarDays, Gamepad2, LibraryBig, Star, UserRound } from "lucide-react";
import { Navigate, Route, Routes, useLocation } from "react-router-dom";
import { AccountOnly } from "./components/Account";
import { Layout } from "./components/Layout";
import { Loading } from "./components/ui";
import { useAuth } from "./lib/auth";
import { useFreshVersion } from "./lib/update";
import { Collection } from "./screens/Collection";
import { Catalog } from "./screens/Catalog";
import { Game } from "./screens/Game";
import { News } from "./screens/News";
import { PlanningScreen } from "./screens/Planning";
import { GameListScreen } from "./screens/GameListScreen";
import { Reviews } from "./screens/Reviews";
import { PublicProfile } from "./screens/PublicProfile";
import { Search } from "./screens/Search";
import { Welcome } from "./screens/Welcome";
import { Stats } from "./screens/Stats";
import { TierListScreen } from "./screens/TierLists";
import { PasswordReset } from "./screens/PasswordReset";
import { SignIn } from "./screens/SignIn";
import { About, BlockedAccounts, FollowsSettings, GenresSettings, ProfileSettings, Settings } from "./screens/Settings";

export function App() {
  const { state } = useAuth();
  useFreshVersion();
  if (state === "loading") return <Loading />;
  const guest = state === "signedOut";

  return (
    <Routes>
      {guest ? (
        <>
          <Route path="/connexion" element={<SignIn mode="login" />} />
          <Route path="/inscription" element={<SignIn mode="register" />} />
          <Route path="/mot-de-passe-oublie" element={<PasswordReset />} />
          <Route path="/bienvenue" element={<Navigate to="/inscription" replace />} />
        </>
      ) : (
        <Route path="/bienvenue" element={<Welcome />} />
      )}
      {/* Le catalogue s'ouvre sans compte ; les écrans du compte invitent à se connecter. */}
      <Route element={<Layout />}>
        <Route path="/nouveautes" element={<News />} />
        <Route path="/planning" element={<AccountOnly title="Planning" icon={CalendarDays} message="Suis tes consoles et tes studios préférés pour voir leurs prochaines sorties ici."><PlanningScreen /></AccountOnly>} />
        <Route path="/collection" element={<AccountOnly title="Collection" icon={LibraryBig} message="Range tes jeux comme sur une étagère, avec tes envies et tes statistiques."><Collection /></AccountOnly>} />
        <Route path="/collection/statistiques" element={<AccountOnly title="Statistiques" icon={BarChart3} message="Tes statistiques se calculent à partir de ta collection."><Stats /></AccountOnly>} />
        <Route path="/recherche" element={<Search />} />
        <Route path="/avis" element={<AccountOnly title="Mes avis" icon={Star} message="Note tes jeux, range ton Top 10 et crée tes tier lists."><Reviews /></AccountOnly>} />
        <Route path="/avis/tier/:id" element={<AccountOnly title="Tier list" icon={Star} message="Les tier lists sont liées à ton compte."><TierListScreen /></AccountOnly>} />
        <Route path="/reglages" element={<Settings />} />
        <Route path="/reglages/genres" element={<AccountOnly title="Genres préférés" icon={Gamepad2} message="Tes genres préférés filtrent les Nouveautés."><GenresSettings /></AccountOnly>} />
        <Route path="/reglages/suivis" element={<AccountOnly title="Suivis" icon={CalendarDays} message="Tes suivis remplissent ton Planning."><FollowsSettings /></AccountOnly>} />
        <Route path="/reglages/profil" element={<AccountOnly title="Profil public" icon={UserRound} message="Ton profil public montre tes avis et ta collection à qui a le lien."><ProfileSettings /></AccountOnly>} />
        <Route path="/reglages/bloques" element={<AccountOnly title="Comptes bloqués" icon={UserRound} message="Les blocages sont liés à ton compte."><BlockedAccounts /></AccountOnly>} />
        <Route path="/reglages/a-propos" element={<About />} />
        <Route path="/jeu/:id" element={<Game />} />
        <Route path="/studio/:id" element={<Catalog kind="studio" />} />
        <Route path="/licence/:id" element={<Catalog kind="licence" />} />
        <Route path="/genre/:id" element={<GameListScreen kind="genre" />} />
        <Route path="/theme/:id" element={<GameListScreen kind="theme" />} />
        <Route path="/console/:id" element={<GameListScreen kind="console" />} />
        <Route path="/u/:handle" element={<PublicProfile />} />
        {!guest && <Route path="/connexion" element={<AfterSignIn />} />}
        {!guest && <Route path="/inscription" element={<Navigate to="/bienvenue" replace />} />}
        <Route path="*" element={<Navigate to="/nouveautes" replace />} />
      </Route>
    </Routes>
  );
}

/** Juste après la connexion : retour à la page demandée avant, sinon les Nouveautés. */
function AfterSignIn() {
  const from = (useLocation().state as { from?: string } | null)?.from;
  return <Navigate to={from && from !== "/connexion" ? from : "/nouveautes"} replace />;
}
