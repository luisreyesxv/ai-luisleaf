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
  primary?: boolean;
};

export function EndGameForm({ gameId, primary = false }: EndGameFormProps) {
  const [state, formAction] = useActionState(
    endGameAction,
    initialEndGameState,
  );

  const [confirming, setConfirming] = useState(false);

  return (
    <section
      className={[
        "relative flex flex-col justify-center overflow-hidden rounded-2xl border-2 border-danger/50 bg-card p-6 shadow-sm sm:p-8",
        "transition-[min-height] duration-300 ease-in-out",
        confirming ? "min-h-64" : "min-h-52",
      ].join(" ")}
    >
      <div className="pointer-events-none absolute -right-8 -top-10 size-28 rounded-full bg-danger/5" />

      <div className="relative flex flex-col gap-6 sm:flex-row sm:items-center sm:justify-between">
        <div className="min-w-0 flex-1 space-y-2">
          <div className="flex items-center gap-2">
            <h2 className="text-3xl font-black text-foreground sm:text-4xl">
              <span className="text-primary">End</span> this game?
            </h2>
          </div>

          <div
            className={[
              "transition-all duration-300 ease-in-out",
              confirming
                ? "translate-y-0 opacity-100"
                : "translate-y-0 opacity-100",
            ].join(" ")}
          >
            {confirming ? (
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
            ) : (
              <p className="text-sm leading-6 text-muted">
                Permanently end this game. Its history and participants will be
                preserved.
              </p>
            )}
          </div>
        </div>

        <div className="relative shrink-0 sm:w-40">
          {!confirming ? (
            <DrawnButton
              variant="solid"
              type="button"
              paper={primary ? "white" : "currentColor"}
              fill={primary ? "var(--primary)" : "none"}
              stroke="black"
              onClick={() => setConfirming(true)}
              className="w-full text-base font-bold!"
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

      {state.status === "error" && (
        <div className="relative mt-4">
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
