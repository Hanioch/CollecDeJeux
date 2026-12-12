import { CalendarDays, Gamepad2, LibraryBig, LogIn, Search, Settings, Star } from "lucide-react";
import { useEffect } from "react";
import { NavLink, Outlet, useLocation, useNavigationType } from "react-router-dom";
import { useAuth } from "../lib/auth";
import { useMe } from "../lib/profile";
import { HandleDialog } from "../screens/Settings";
import { AccountPrompt } from "./Account";

const TABS = [
  { to: "/nouveautes", label: "Nouveautés", icon: Gamepad2 },
  { to: "/planning", label: "Planning", icon: CalendarDays },
  { to: "/collection", label: "Collection", icon: LibraryBig, featured: true },
  { to: "/recherche", label: "Recherche", icon: Search },
  { to: "/avis", label: "Mes avis", icon: Star },
];

const navClass = (featured?: boolean) => ({ isActive }: { isActive: boolean }) =>
  ["nav-item", featured && "featured", isActive && "active"].filter(Boolean).join(" ");

export function Layout() {
  const { pathname } = useLocation();
  const navigation = useNavigationType();
  const guest = useAuth().state !== "signedIn";
  // Un nouvel écran s'ouvre en haut ; le retour arrière garde la position du navigateur.
  useEffect(() => {
    if (navigation !== "POP") window.scrollTo(0, 0);
  }, [pathname, navigation]);

  return (
    <div className="app">
      <nav className="sidebar" aria-label="Navigation principale">
        <div className="brand">Collessio</div>
        {TABS.map(({ to, label, icon: Icon, featured }) => (
          <NavLink key={to} to={to} className={navClass(featured)}>
            <Icon size={featured ? 24 : 20} aria-hidden />
            {label}
          </NavLink>
        ))}
        <div className="bottom">
          {guest && (
            <NavLink to="/connexion" state={{ from: pathname }} className={navClass()}>
              <LogIn size={20} aria-hidden />
              Se connecter
            </NavLink>
          )}
          <NavLink to="/reglages" className={navClass()}>
            <Settings size={20} aria-hidden />
            Réglages
          </NavLink>
        </div>
      </nav>

      <main className="main">
        <Outlet />
        <HandleGate />
        <AccountPrompt />
      </main>

      <nav className="tabbar" aria-label="Navigation principale">
        {TABS.map(({ to, label, icon: Icon, featured }) => (
          <NavLink key={to} to={to} className={({ isActive }) => `tab${isActive ? " active" : ""}`}>
            {featured ? (
              <span className="bump">
                <Icon size={26} aria-hidden />
              </span>
            ) : (
              <Icon size={22} aria-hidden />
            )}
            {label}
          </NavLink>
        ))}
      </nav>
    </div>
  );
}

/** En-tête d'écran : grand titre, et le bouton Réglages sur téléphone (la barre latérale l'a déjà). */
export function ScreenHeader({ title, children }: { title: string; children?: React.ReactNode }) {
  return (
    <header className="screen-header">
      <h1 className="large-title">{title}</h1>
      <div className="row">
        {children}
        <NavLink to="/reglages" className="icon-btn mobile-only" aria-label="Réglages">
          <Settings size={22} />
        </NavLink>
      </div>
    </header>
  );
}

/** Pseudo obligatoire : anciens comptes, connexion Apple, pseudo retiré par la modération. */
function HandleGate() {
  const me = useMe();
  if (!me.data || me.data.handle) return null;
  return <HandleDialog me={me.data} required onClose={() => {}} />;
}
