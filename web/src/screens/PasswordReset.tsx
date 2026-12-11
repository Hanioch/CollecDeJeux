import { useState, type FormEvent } from "react";
import { Link, useNavigate } from "react-router-dom";
import { Field } from "../components/ui";
import { api, ApiError } from "../lib/api";
import { useAuth } from "../lib/auth";

export function PasswordReset() {
  const auth = useAuth();
  const navigate = useNavigate();
  const [step, setStep] = useState<"email" | "code">("email");
  const [email, setEmail] = useState("");
  const [code, setCode] = useState("");
  const [password, setPassword] = useState("");
  const [error, setError] = useState<ApiError | null>(null);
  const [busy, setBusy] = useState(false);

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

  const sendCode = (event: FormEvent) => {
    event.preventDefault();
    run(async () => {
      await api("auth/password-reset", { method: "POST", body: { email }, auth: false });
      setStep("code");
    });
  };

  const confirm = (event: FormEvent) => {
    event.preventDefault();
    run(async () => {
      const data = await api<{ access: string }>("auth/web/password-reset/confirm", {
        method: "POST",
        body: { email, code: code.trim(), password },
        auth: false,
      });
      auth.signedIn(data.access);
      navigate("/", { replace: true });
    });
  };

  return (
    <div className="auth-page">
      {step === "email" ? (
        <form className="auth-card" onSubmit={sendCode}>
          <h1 className="title">Mot de passe oublié</h1>
          <p className="secondary">Indique l'adresse de ton compte pour recevoir un code.</p>
          {error && <div className="error-box">{error.message}</div>}
          <Field label="Adresse du compte">
            <input className="input" type="email" autoComplete="email" required value={email} onChange={(e) => setEmail(e.target.value)} />
          </Field>
          <button className="btn-filled btn-block" disabled={busy}>
            Envoyer le code
          </button>
          <Link className="link" to="/connexion" style={{ alignSelf: "center" }}>
            Retour à la connexion
          </Link>
        </form>
      ) : (
        <form className="auth-card" onSubmit={confirm}>
          <h1 className="title">Nouveau mot de passe</h1>
          <p className="secondary">
            Si un compte existe pour {email}, un code à 8 chiffres vient d'y être envoyé. Il est valable 15 minutes.
          </p>
          {error && !Object.keys(error.fields).length && <div className="error-box">{error.message}</div>}
          <Field label="Code reçu" error={error?.fields.code}>
            <input className="input" inputMode="numeric" autoComplete="one-time-code" required value={code} onChange={(e) => setCode(e.target.value)} />
          </Field>
          <Field label="Nouveau mot de passe" error={error?.fields.password}>
            <input className="input" type="password" autoComplete="new-password" required value={password} onChange={(e) => setPassword(e.target.value)} />
          </Field>
          <p className="caption secondary">8 caractères au minimum, pas seulement des chiffres.</p>
          <button className="btn-filled btn-block" disabled={busy}>
            Changer le mot de passe
          </button>
          <button type="button" className="link" style={{ alignSelf: "center" }} onClick={() => setStep("email")}>
            Utiliser une autre adresse
          </button>
        </form>
      )}
    </div>
  );
}
