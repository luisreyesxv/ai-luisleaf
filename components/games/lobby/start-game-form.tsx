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
  mode: string;
};

export function StartGameForm({
  gameId,
  guestCount,
  mode,
}: StartGameFormProps) {
  const [state, formAction] = useActionState(
    startGameAction,
    initialStartGameState,
  );

  const isHotSeat = mode === "hot_seat";
  const hasRequiredGuests = isHotSeat ? guestCount >= 2 : guestCount >= 1;

  return (
    <section className="relative flex min-h-52 flex-col justify-center overflow-hidden rounded-2xl border-2 border-primary/50 bg-card p-6 shadow-sm sm:p-8">
      <div className="pointer-events-none absolute -right-10 -top-12 size-40 rounded-full bg-primary/10" />

      <div className="relative flex flex-col gap-6 sm:flex-row sm:items-center sm:justify-between">
        <div className="min-w-0 flex-1 space-y-2">
          <h2 className="text-3xl font-black text-foreground sm:text-4xl">
            Ready to <span className="text-primary">play?</span>
          </h2>

          <p className="max-w-xl text-sm leading-6 text-muted">
            {hasRequiredGuests
              ? "Start the game when everyone is ready. New players won't be able to join afterward."
              : isHotSeat
                ? "Both team devices need to join before you can start."
                : "At least one guest needs to join before you can start."}
          </p>
        </div>

        <form action={formAction} className="relative shrink-0">
          <input type="hidden" name="gameId" value={gameId} />

          <DrawnFormActions alignment="start">
            <StartGameSubmit disabled={!hasRequiredGuests} />
          </DrawnFormActions>
        </form>
      </div>

      {state.status === "error" && (
        <div className="relative mt-5">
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
