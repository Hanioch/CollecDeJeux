import { Navigate, Route, Routes } from "react-router-dom";
import { Layout } from "./components/Layout";
import { Loading } from "./components/ui";
import { useAuth } from "./lib/auth";
import { Collection } from "./screens/Collection";
import { Game } from "./screens/Game";
import { PasswordReset } from "./screens/PasswordReset";
import { SignIn } from "./screens/SignIn";
import { Soon } from "./screens/Soon";

export function App() {
  const { state } = useAuth();
  if (state === "loading") return <Loading />;

  if (state === "signedOut") {
    return (
      <Routes>
        <Route path="/connexion" element={<SignIn mode="login" />} />
        <Route path="/inscription" element={<SignIn mode="register" />} />
        <Route path="/mot-de-passe-oublie" element={<PasswordReset />} />
        <Route path="*" element={<Navigate to="/connexion" replace />} />
      </Routes>
    );
  }

  return (
    <Routes>
      <Route element={<Layout />}>
        <Route path="/nouveautes" element={<Soon title="Nouveautés" />} />
        <Route path="/planning" element={<Soon title="Planning" />} />
        <Route path="/collection" element={<Collection />} />
        <Route path="/collection/statistiques" element={<Soon title="Statistiques" />} />
        <Route path="/recherche" element={<Soon title="Recherche" />} />
        <Route path="/avis" element={<Soon title="Mes avis" />} />
        <Route path="/reglages" element={<Soon title="Réglages" />} />
        <Route path="/jeu/:id" element={<Game />} />
        <Route path="/studio/:id" element={<Soon title="Studio" />} />
        <Route path="/licence/:id" element={<Soon title="Licence" />} />
        <Route path="/genre/:id" element={<Soon title="Genre" />} />
        <Route path="/bienvenue" element={<Navigate to="/collection" replace />} />
        <Route path="*" element={<Navigate to="/collection" replace />} />
      </Route>
    </Routes>
  );
}
