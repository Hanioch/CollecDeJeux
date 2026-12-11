import { useState, type ReactNode } from "react";
import { useNavigate } from "react-router-dom";
import { LoadFailure, Loading } from "../components/ui";
import { useFollows } from "../lib/follows";
import { useMe, useUpdateMe } from "../lib/profile";
import { GenrePicker, HANDLE_MESSAGE, HandleForm, PlatformList, PlatformSearch } from "./Settings";

/** Après la création du compte : pseudo s'il manque, genres favoris, puis consoles à suivre. */
export function Welcome() {
  const me = useMe();
  const follows = useFollows();
  const update = useUpdateMe();
  const navigate = useNavigate();
  const [genres, setGenres] = useState<Set<number>>(new Set());
  const [showsConsoles, setShowsConsoles] = useState(false);
  const [text, setText] = useState("");
  const finish = () => navigate("/collection", { replace: true });

  if (me.error) return <Page><LoadFailure message={me.error.message} retry={() => me.refetch()} /></Page>;
  if (!me.data) return <Page><Loading /></Page>;

  if (!me.data.handle)
    return (
      <Page title="Choisis ton pseudo">
        <HandleForm me={me.data} message={HANDLE_MESSAGE} action="Continuer" onSaved={() => {}} />
      </Page>
    );

  if (showsConsoles)
    return (
      <Page
        title="Tes consoles"
        message="Suis-les pour voir leurs prochaines sorties dans le planning. C'est facultatif."
        action={follows.data?.platforms.length ? "Terminer" : "Passer"}
        onNext={finish}
      >
        <PlatformSearch text={text} onChange={setText} />
        <PlatformList text={text} />
      </Page>
    );

  return (
    <Page
      title="Tes genres favoris"
      message="Les Nouveautés montreront leurs sorties. Tu pourras changer d'avis dans les réglages."
      action={genres.size ? "Continuer" : "Passer"}
      busy={update.isPending}
      onNext={() =>
        genres.size
          ? update.mutate({ favorite_genre_ids: [...genres].sort((a, b) => a - b) }, { onSuccess: () => setShowsConsoles(true) })
          : setShowsConsoles(true)
      }
    >
      <GenrePicker selection={genres} onChange={setGenres} />
      {update.error && <p className="error-text" style={{ marginTop: 16 }}>{update.error.message}</p>}
    </Page>
  );
}

function Page({
  title,
  message,
  action,
  busy,
  onNext,
  children,
}: {
  title?: string;
  message?: string;
  action?: string;
  busy?: boolean;
  onNext?: () => void;
  children: ReactNode;
}) {
  return (
    <div className="welcome">
      <div className="welcome-content">
        <div className="brand" style={{ marginBottom: 24 }}>Collessio</div>
        {title && <h1 className="large-title">{title}</h1>}
        {message && <p className="secondary" style={{ margin: "8px 0 20px" }}>{message}</p>}
        {children}
      </div>
      {action && onNext && (
        <div className="welcome-bar">
          <button className="btn-filled btn-block" disabled={busy} onClick={onNext}>
            {action}
          </button>
        </div>
      )}
    </div>
  );
}
