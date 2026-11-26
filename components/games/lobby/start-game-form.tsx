"use client";

import { useActionState } from "react";

import { startGameAction } from "@/app/actions/games";
import { DrawnFormActions } from "@/components/drawably/drawn-form-actions";
import { DrawnFormMessage } from "@/components/drawably/drawn-form-message";
import { StartGameSubmit } from "@/components/games/lobby/start-game-submit";
import { initialStartGameState } from "@/lib/games/types";

type StartGameFormProps = {
  gameId: string;
  guestCount: number;
};

export function StartGameForm({ gameId, guestCount }: StartGameFormProps) {
  const [state, formAction] = useActionState(
    startGameAction,
    initialStartGameState,
  );

  const hasGuests = guestCount >= 1;

  return (
    <section className="rounded-xl border border-border bg-card p-6">
      <div className="flex flex-col gap-5 sm:flex-row sm:items-center sm:justify-between">
        <div className="space-y-1">
          <h2 className="text-lg font-bold text-foreground">Ready to play?</h2>

          <p className="text-sm text-muted">
            {hasGuests
              ? "Start the game when everyone is ready. New players won't be able to join afterward."
              : "At least one guest needs to join before you can start."}
          </p>
        </div>

        <form action={formAction}>
          <input type="hidden" name="gameId" value={gameId} />

          <DrawnFormActions alignment="start">
            <StartGameSubmit disabled={!hasGuests} />
          </DrawnFormActions>
        </form>
      </div>

      {state.status === "error" && (
        <div className="mt-5">
          <DrawnFormMessage
            stroke="var(--danger)"
            fill="var(--danger)"
            tone="error"
          >
            {state.message}
          </DrawnFormMessage>
        </div>
      )}
    </section>
  );
}
