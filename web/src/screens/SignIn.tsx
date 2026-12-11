import { useState, type FormEvent } from "react";
import { Link } from "react-router-dom";
import { Field } from "../components/ui";
import { api, ApiError } from "../lib/api";
import { useAuth } from "../lib/auth";
import { handleProblem, normalizeHandle } from "../lib/handle";
import { HandleField } from "./Settings";

export function SignIn({ mode }: { mode: "login" | "register" }) {
  const auth = useAuth();
  const [email, setEmail] = useState("");
  const [password, setPassword] = useState("");
  const [handleText, setHandleText] = useState("");
  const [error, setError] = useState<ApiError | null>(null);
  const [busy, setBusy] = useState(false);
  const isLogin = mode === "login";
  const handle = normalizeHandle(handleText);
  const canSend = !busy && (isLogin || (!!handle && !handleProblem(handle)));

  async function submit(event: FormEvent) {
    event.preventDefault();
    setBusy(true);
    setError(null);
    try {
      const data = await api<{ access: string }>(`auth/web/${isLogin ? "login" : "register"}`, {
        method: "POST",
        body: isLogin ? { email, password } : { email, password, handle },
        auth: false,
      });
      auth.signedIn(data.access);
    } catch (caught) {
      setError(caught instanceof ApiError ? caught : new ApiError(0, "Action impossible."));
    } finally {
      setBusy(false);
    }
  }

  return (
    <div className="auth-page">
      <form className="auth-card" onSubmit={submit}>
        <div style={{ textAlign: "center", marginBottom: 12 }}>
          <h1 className="large-title">Collessio</h1>
          <p className="secondary">Tes jeux, tes envies et les sorties à venir, au même endroit.</p>
        </div>
        <h2 className="title2">{isLogin ? "Connexion" : "Inscription"}</h2>
        {error && !Object.keys(error.fields).length && <div className="error-box">{error.message}</div>}
        <Field label="E-mail" error={error?.fields.email}>
          <input className="input" type="email" autoComplete="email" required value={email} onChange={(e) => setEmail(e.target.value)} />
        </Field>
        <Field label="Mot de passe" error={error?.fields.password}>
          <input
            className="input"
            type="password"
            autoComplete={isLogin ? "current-password" : "new-password"}
            required
            value={password}
            onChange={(e) => setPassword(e.target.value)}
          />
        </Field>
        {!isLogin && (
          <>
            <p className="caption secondary">8 caractères au minimum, pas seulement des chiffres.</p>
            <HandleField text={handleText} onChange={setHandleText} error={error?.fields.handle} />
          </>
        )}
        <button className="btn-filled btn-block" disabled={!canSend}>
          {isLogin ? "Me connecter" : "Créer mon compte"}
        </button>
        {isLogin && (
          <Link className="link" to="/mot-de-passe-oublie" style={{ alignSelf: "center" }}>
            Mot de passe oublié
          </Link>
        )}
        <p className="secondary" style={{ textAlign: "center" }}>
          {isLogin ? "Pas encore de compte ? " : "Déjà un compte ? "}
          <Link className="link" to={isLogin ? "/inscription" : "/connexion"}>
            {isLogin ? "Inscription" : "Connexion"}
          </Link>
        </p>
      </form>
    </div>
  );
}
