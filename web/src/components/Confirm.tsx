import { Dialog } from "./ui";

export type ConfirmChoice = { label: string; danger?: boolean; action: () => void };

/** Question avec plusieurs réponses, comme les alertes de l'iPhone. « Annuler » ferme. */
export function Confirm({
  title,
  message,
  choices,
  onClose,
}: {
  title: string;
  message?: string;
  choices: ConfirmChoice[];
  onClose: () => void;
}) {
  return (
    <Dialog title={title} onClose={onClose}>
      <div className="stack">
        {message && <p className="secondary" style={{ margin: 0 }}>{message}</p>}
        {choices.map((choice) => (
          <button
            key={choice.label}
            className={`btn-filled btn-block${choice.danger ? " danger" : ""}`}
            onClick={() => {
              onClose();
              choice.action();
            }}
          >
            {choice.label}
          </button>
        ))}
        <button className="btn-outline btn-block neutral" onClick={onClose}>
          Annuler
        </button>
      </div>
    </Dialog>
  );
}
