import { useState, type FormEvent } from "react";
import { Link, useLocation, useNavigate } from "react-router-dom";
import { Field } from "../components/ui";
import { api, ApiError } from "../lib/api";
import { useCooldown } from "../lib/cooldown";

type Step = "email" | "code" | "password";

/** Mot de passe oublié, en trois étapes : adresse, code reçu, nouveau mot de passe. Puis connexion. */
export function PasswordReset() {
  const navigate = useNavigate();
  const from = (useLocation().state as { from?: string } | null)?.from;
  const [step, setStep] = useState<Step>("email");
  const [email, setEmail] = useState("");
  const [code, setCode] = useState("");
  const [password, setPassword] = useState("");
  const [error, setError] = useState<ApiError | null>(null);
  const [notice, setNotice] = useState("");
  const [busy, setBusy] = useState(false);
  const cooldown = useCooldown();

  async function run(action: () => Promise<void>) {
    setBusy(true);
    setError(null);
    try {
      await action();
    } catch (caught) {
      setError(caught instanceof ApiError ? caught : new ApiError(0, "Action impossible."));
    } finally {
      setBusy(false);
    }
  }

  const requestCode = () => api("auth/password-reset", { method: "POST", body: { email }, auth: false });

  const sendEmail = (event: FormEvent) => {
    event.preventDefault();
    run(async () => {
      await requestCode();
      cooldown.start();
      setNotice("");
      setStep("code");
    });
  };

  const resend = () =>
    run(async () => {
      await requestCode();
      cooldown.start();
      setCode("");
      setNotice("Un nouveau code vient de partir.");
    });

  const checkCode = (event: FormEvent) => {
    event.preventDefault();
    run(async () => {
      await api("auth/password-reset/check", { method: "POST", body: { email, code }, auth: false });
      setStep("password");
    });
  };

  const savePassword = (event: FormEvent) => {
    event.preventDefault();
    run(async () => {
      await api("auth/password-reset/confirm", { method: "POST", body: { email, code, password }, auth: false });
      // Pas de connexion automatique : l'écran de connexion s'ouvre avec l'adresse déjà remplie.
      navigate("/connexion", {
        replace: true,
        state: { from, email: email.trim(), notice: "Mot de passe changé. Connecte-toi avec le nouveau." },
      });
    });
  };

  return (
    <div className="auth-page">
      {step === "email" && (
        <form className="auth-card" onSubmit={sendEmail}>
          <h1 className="title">Mot de passe oublié</h1>
          <p className="secondary">Indique l'adresse de ton compte pour recevoir un code.</p>
          {error && <div className="error-box">{error.message}</div>}
          <Field label="Adresse du compte" error={error?.fields.email}>
            <input className="input" type="email" autoComplete="email" required autoFocus value={email} onChange={(e) => setEmail(e.target.value)} />
          </Field>
          <button className="btn-filled btn-block" disabled={busy}>
            Envoyer le code
          </button>
          <Link className="link" to="/connexion" state={{ from }} style={{ alignSelf: "center" }}>
            Retour à la connexion
          </Link>
        </form>
      )}

      {step === "code" && (
        <form className="auth-card" onSubmit={checkCode}>
          <h1 className="title">Code reçu</h1>
          <p className="secondary">
            Si un compte existe pour <strong>{email}</strong>, un code à 8 chiffres vient d'y être envoyé. Il est valable 15 minutes.
            Pense à regarder dans les indésirables.
          </p>
          {error && !error.fields.code && <div className="error-box">{error.message}</div>}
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
          {notice && !error && <p className="caption secondary">{notice}</p>}
          <button className="btn-filled btn-block" disabled={busy || code.length !== 8}>
            Suivant
          </button>
          <ResendButton left={cooldown.left} disabled={busy} onClick={resend} />
          <button type="button" className="link" style={{ alignSelf: "center" }} onClick={() => (setStep("email"), setError(null), setCode(""))}>
            Utiliser une autre adresse
          </button>
        </form>
      )}

      {step === "password" && (
        <form className="auth-card" onSubmit={savePassword}>
          <h1 className="title">Nouveau mot de passe</h1>
          <p className="secondary">Code accepté. Choisis le nouveau mot de passe de {email}.</p>
          {error && !error.fields.password && <div className="error-box">{error.message}</div>}
          <Field label="Nouveau mot de passe" error={error?.fields.password}>
            <input
              className="input"
              type="password"
              autoComplete="new-password"
              required
              autoFocus
              value={password}
              onChange={(e) => setPassword(e.target.value)}
            />
          </Field>
          <p className="caption secondary">8 caractères au minimum, pas seulement des chiffres.</p>
          <button className="btn-filled btn-block" disabled={busy || !password}>
            Changer le mot de passe
          </button>
        </form>
      )}
    </div>
  );
}

/** « Renvoyer le code », bloqué une minute après chaque envoi. */
export function ResendButton({ left, disabled, onClick }: { left: number; disabled?: boolean; onClick: () => void }) {
  return (
    <button type="button" className="link" style={{ alignSelf: "center" }} disabled={disabled || left > 0} onClick={onClick}>
      {left > 0 ? `Renvoyer le code (dans ${left} s)` : "Renvoyer le code"}
    </button>
  );
}
