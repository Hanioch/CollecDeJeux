import { ScreenHeader } from "../components/Layout";

/** Écran pas encore porté sur le web. */
export function Soon({ title }: { title: string }) {
  return (
    <div className="screen">
      <ScreenHeader title={title} />
      <p className="secondary">Bientôt disponible sur le web.</p>
    </div>
  );
}
