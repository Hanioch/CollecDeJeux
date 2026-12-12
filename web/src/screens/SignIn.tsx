import { useEffect, useState, type FormEvent } from "react";
import { Link, useLocation } from "react-router-dom";
import { Field } from "../components/ui";
import { api, ApiError } from "../lib/api";
import { useAuth } from "../lib/auth";
import { handleProblem, normalizeHandle } from "../lib/handle";
import { useCooldown } from "../lib/cooldown";
import { ResendButton } from "./PasswordReset";
import { HandleField } from "./Settings";

export function SignIn({ mode }: { mode: "login" | "register" }) {
  const auth = useAuth();
  // La page d'où vient le visiteur : on y revient après la connexion.
  const state = useLocation().state as { from?: string; email?: string; notice?: string } | null;
  // Après un nouveau mot de passe : l'adresse est déjà remplie.
  const [email, setEmail] = useState(state?.email ?? "");
  const [password, setPassword] = useState("");
  const [handleText, setHandleText] = useState("");
  /** Adresse à confirmer : l'écran demande alors le code reçu par e-mail. */
  const [verifying, setVerifying] = useState<string | null>(null);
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
      if (isLogin) {
        const data = await api<{ access: string }>("auth/web/login", { method: "POST", body: { email, password }, auth: false });
        auth.signedIn(data.access);
      } else {
        const data = await api<{ email: string }>("auth/web/register", { method: "POST", body: { email, password, handle }, auth: false });
        setVerifying(data.email);
      }
    } catch (caught) {
      // Bon mot de passe, adresse jamais confirmée : un code vient de partir.
      // Le serveur renvoie l'adresse : la personne a pu taper son pseudo.
      if (caught instanceof ApiError && caught.code === "email_unverified") setVerifying(caught.fields.email || email.trim().toLowerCase());
      else setError(caught instanceof ApiError ? caught : new ApiError(0, "Action impossible."));
    } finally {
      setBusy(false);
    }
  }

  if (verifying) return <VerifyEmail email={verifying} onBack={() => setVerifying(null)} />;

  return (
    <div className="auth-page">
      <form className="auth-card" onSubmit={submit}>
        <div style={{ textAlign: "center", marginBottom: 12 }}>
          <h1 className="large-title">Collessio</h1>
          <p className="secondary">Tes jeux, tes envies et les sorties à venir, au même endroit.</p>
        </div>
        <h2 className="title2">{isLogin ? "Connexion" : "Inscription"}</h2>
        {isLogin && state?.notice && !error && <div className="notice-box">{state.notice}</div>}
        {error && !Object.keys(error.fields).length && <div className="error-box">{error.message}</div>}
        <Field label={isLogin ? "E-mail ou pseudo" : "E-mail"} error={error?.fields.email}>
          <input
            className="input"
            type={isLogin ? "text" : "email"}
            autoComplete={isLogin ? "username" : "email"}
            autoCapitalize="none"
            spellCheck={false}
            required
            value={email}
            onChange={(e) => setEmail(e.target.value)}
          />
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
          <Link className="link" to="/mot-de-passe-oublie" state={{ from: state?.from }} style={{ alignSelf: "center" }}>
            Mot de passe oublié
          </Link>
        )}
        <p className="secondary" style={{ textAlign: "center" }}>
          {isLogin ? "Pas encore de compte ? " : "Déjà un compte ? "}
          <Link className="link" to={isLogin ? "/inscription" : "/connexion"} state={{ from: state?.from }}>
            {isLogin ? "Inscription" : "Connexion"}
          </Link>
        </p>
        <Link className="link" to={state?.from ?? "/nouveautes"} style={{ alignSelf: "center" }}>
          Continuer sans compte
        </Link>
      </form>
    </div>
  );
}

/** Code reçu par e-mail à l'inscription : il confirme l'adresse et ouvre la session. */
function VerifyEmail({ email, onBack }: { email: string; onBack: () => void }) {
  const auth = useAuth();
  const [code, setCode] = useState("");
  const [error, setError] = useState<ApiError | null>(null);
  const [notice, setNotice] = useState("");
  const [busy, setBusy] = useState(false);
  // Un code vient de partir : pas de nouvel envoi avant une minute.
  const cooldown = useCooldown();
  useEffect(() => cooldown.start(), []); // eslint-disable-line react-hooks/exhaustive-deps

  async function submit(event: FormEvent) {
    event.preventDefault();
    setBusy(true);
    setError(null);
    try {
      const data = await api<{ access: string }>("auth/web/verify", { method: "POST", body: { email, code: code.trim() }, auth: false });
      auth.signedIn(data.access);
    } catch (caught) {
      setError(caught instanceof ApiError ? caught : new ApiError(0, "Action impossible."));
    } finally {
      setBusy(false);
    }
  }

  async function resend() {
    setError(null);
    try {
      await api("auth/verify/resend", { method: "POST", body: { email }, auth: false });
      cooldown.start();
      setCode("");
      setNotice("Un nouveau code vient de partir.");
    } catch (caught) {
      setError(caught instanceof ApiError ? caught : new ApiError(0, "Action impossible."));
    }
  }

  return (
    <div className="auth-page">
      <form className="auth-card" onSubmit={submit}>
        <h2 className="title2">Confirme ton adresse</h2>
        <p className="secondary">
          On t'a envoyé un code à 8 chiffres à <strong>{email}</strong>. Il est valable 15 minutes. Pense à regarder dans les indésirables.
        </p>
        {error && !error.fields.code && <div className="error-box">{error.message}</div>}
        {notice && <p className="caption secondary">{notice}</p>}
        <Field label="Code" error={error?.fields.code}>
          <input
            className="input"
            inputMode="numeric"
            autoComplete="one-time-code"
            maxLength={8}
            required
            autoFocus
            value={code}
            onChange={(e) => setCode(e.target.value.replace(/\D/g, ""))}
          />
        </Field>
        <button className="btn-filled btn-block" disabled={busy || code.length !== 8}>
          Confirmer
        </button>
        <ResendButton left={cooldown.left} onClick={resend} />
        <button type="button" className="link" onClick={onBack} style={{ alignSelf: "center" }}>
          Retour
        </button>
      </form>
    </div>
  );
}
