"use client";

import { useState, useTransition } from "react";

import { removeParticipantAction } from "@/app/actions/remove-participant";
import { DrawnButton } from "@/components/drawably/drawn-button";

type RemoveParticipantButtonProps = {
  gameId: string;
  participantId: string;
  playerName: string;
};

export function RemoveParticipantButton({
  gameId,
  participantId,
  playerName,
}: RemoveParticipantButtonProps) {
  const [isPending, startTransition] = useTransition();
  const [error, setError] = useState<string | null>(null);

  function handleRemove() {
    const confirmed = window.confirm(
      `Permanently remove ${playerName} from this game? Their submitted words will also be deleted.`,
    );

    if (!confirmed) {
      return;
    }

    setError(null);

    startTransition(async () => {
      const result = await removeParticipantAction(gameId, participantId);

      if (!result.success) {
        setError(result.error ?? "Unable to remove this player.");
      }
    });
  }

  return (
    <div className="flex flex-col items-end gap-1">
      <DrawnButton
        variant="solid"
        tone="neutral"
        paper="black"
        stroke="black"
        fill="var(--secondary)"
        onClick={handleRemove}
        disabled={isPending}
        className="min-h-9 px-3 text-xs! font-bold!"
      >
        {isPending ? "Removing..." : "Remove"}
      </DrawnButton>

      {error && (
        <p
          role="alert"
          className="max-w-40 text-right text-xs text-destructive"
        >
          {error}
        </p>
      )}
    </div>
  );
}
