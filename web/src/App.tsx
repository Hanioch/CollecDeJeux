import { Navigate, Route, Routes, useLocation } from "react-router-dom";
import { Layout } from "./components/Layout";
import { Loading } from "./components/ui";
import { useAuth } from "./lib/auth";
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
  if (state === "loading") return <Loading />;

  if (state === "signedOut") {
    return (
      <Routes>
        <Route path="/connexion" element={<SignIn mode="login" />} />
        <Route path="/inscription" element={<SignIn mode="register" />} />
        <Route path="/mot-de-passe-oublie" element={<PasswordReset />} />
        <Route path="*" element={<ToSignIn />} />
      </Routes>
    );
  }

  return (
    <Routes>
      <Route path="/bienvenue" element={<Welcome />} />
      <Route element={<Layout />}>
        <Route path="/nouveautes" element={<News />} />
        <Route path="/planning" element={<PlanningScreen />} />
        <Route path="/collection" element={<Collection />} />
        <Route path="/collection/statistiques" element={<Stats />} />
        <Route path="/recherche" element={<Search />} />
        <Route path="/avis" element={<Reviews />} />
        <Route path="/avis/tier/:id" element={<TierListScreen />} />
        <Route path="/reglages" element={<Settings />} />
        <Route path="/reglages/genres" element={<GenresSettings />} />
        <Route path="/reglages/suivis" element={<FollowsSettings />} />
        <Route path="/reglages/profil" element={<ProfileSettings />} />
        <Route path="/reglages/bloques" element={<BlockedAccounts />} />
        <Route path="/reglages/a-propos" element={<About />} />
        <Route path="/jeu/:id" element={<Game />} />
        <Route path="/studio/:id" element={<Catalog kind="studio" />} />
        <Route path="/licence/:id" element={<Catalog kind="licence" />} />
        <Route path="/genre/:id" element={<GameListScreen kind="genre" />} />
        <Route path="/theme/:id" element={<GameListScreen kind="theme" />} />
        <Route path="/console/:id" element={<GameListScreen kind="console" />} />
        <Route path="/u/:handle" element={<PublicProfile />} />
        <Route path="/connexion" element={<AfterSignIn />} />
        <Route path="/inscription" element={<Navigate to="/bienvenue" replace />} />
        <Route path="*" element={<Navigate to="/nouveautes" replace />} />
      </Route>
    </Routes>
  );
}

/** Garde la page demandée pour y revenir après la connexion. */
function ToSignIn() {
  const location = useLocation();
  const { leftOnPurpose } = useAuth();
  return <Navigate to="/connexion" replace state={leftOnPurpose ? null : { from: location.pathname + location.search }} />;
}

/** Juste après la connexion : retour à la page demandée avant, sinon les Nouveautés. */
function AfterSignIn() {
  const from = (useLocation().state as { from?: string } | null)?.from;
  return <Navigate to={from && from !== "/connexion" ? from : "/nouveautes"} replace />;
}
