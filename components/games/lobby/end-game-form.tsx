"use client";

import { useState, useActionState } from "react";

import { endGameAction } from "@/app/actions/games";
import { DrawnAlert } from "@/components/drawably/drawn-alert";
import { DrawnButton } from "@/components/drawably/drawn-button";
import { DrawnFormMessage } from "@/components/drawably/drawn-form-message";
import { EndGameSubmit } from "@/components/games/lobby/end-game-submit";
import { initialEndGameState } from "@/lib/games/types";

type EndGameFormProps = {
  gameId: string;
};

export function EndGameForm({ gameId }: EndGameFormProps) {
  const [state, formAction] = useActionState(
    endGameAction,
    initialEndGameState,
  );

  const [confirming, setConfirming] = useState(false);

  return (
    <section className="relative overflow-hidden rounded-2xl border-2 border-dashed border-danger/40 bg-card p-5 sm:p-6">
      <div className="pointer-events-none absolute -right-8 -top-10 size-28 rounded-full bg-danger/5" />

      <div className="relative flex flex-col gap-5 sm:flex-row sm:items-center sm:justify-between">
        {/* Text content */}
        <div className="min-w-0 flex-1 space-y-2">
          <h2 className="text-4xl font-black text-foreground">
            <span className="text-primary">End</span> this game?
          </h2>

          {/* Description and confirmation alert share the same space */}
          <div className="grid">
            <div
              className={[
                "col-start-1 row-start-1 min-w-0 transition-all duration-300 ease-in-out",
                confirming
                  ? "pointer-events-none translate-y-2 opacity-0"
                  : "translate-y-0 opacity-100",
              ].join(" ")}
              aria-hidden={confirming}
            >
              <p className="text-sm leading-6 text-muted">
                Ready to call it quits? You can permanently end this game. Its
                history and participants will be preserved.
              </p>
            </div>

            <div
              className={[
                "col-start-1 row-start-1 min-w-0 transition-all duration-300 ease-in-out",
                confirming
                  ? "translate-y-0 opacity-100"
                  : "pointer-events-none -translate-y-2 opacity-0",
              ].join(" ")}
              aria-hidden={!confirming}
            >
              <DrawnAlert
                stroke="var(--danger)"
                fill="var(--danger)"
                className="!p-4 items-start"
                role="alert"
              >
                <div className="space-y-1">
                  <p className="font-black text-danger">
                    Are you sure you want to end this game?
                  </p>

                  <p className="text-sm font-medium leading-6 text-danger">
                    This cannot be undone. All players will lose access to the
                    active game, but its history and participants will remain
                    saved.
                  </p>
                </div>
              </DrawnAlert>
            </div>
          </div>
        </div>

        {/* Compact vertical button group */}
        <div className="flex w-full shrink-0 flex-col gap-2 sm:w-44">
          {!confirming ? (
            <DrawnButton
              type="button"
              variant="solid"
              tone="danger"
              paper="white"
              fill="var(--danger)"
              stroke="black"
              onClick={() => setConfirming(true)}
              className="w-full text-sm font-black!"
            >
              End game
            </DrawnButton>
          ) : (
            <form action={formAction} className="flex flex-col gap-2">
              <input type="hidden" name="gameId" value={gameId} />

              <EndGameSubmit />

              <DrawnButton
                type="button"
                variant="outline"
                fill="var(--surface)"
                stroke="var(--border-strong)"
                onClick={() => setConfirming(false)}
                className="w-full text-sm font-bold!"
              >
                Go back
              </DrawnButton>
            </form>
          )}
        </div>
      </div>

      {/* Action error */}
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
