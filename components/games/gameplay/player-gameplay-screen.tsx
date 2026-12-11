"use client";

import { useActionState, useState, useTransition } from "react";

import { startFirstTurnAction } from "@/app/actions/start-first-turn";
import { DrawnButton } from "@/components/drawably/drawn-button";
import { DrawnCard } from "@/components/drawably/drawn-card";
import { HecklePostIts } from "@/components/games/gameplay/heckle-post-its";
import { TurnCountdown } from "@/components/games/gameplay/turn-countdown";
import {
  recordCorrectGuessAction,
  type RecordCorrectGuessActionState,
} from "@/app/actions/record-correct-guess";

type PlayerGameplayScreenProps = {
  gameplay: Awaited<
    ReturnType<
      typeof import("@/lib/participants/get-player-game-gameplay").getPlayerGameGameplay
    >
  >;
};

const ROUND_NAMES: Record<number, string> = {
  1: "Describe",
  2: "Act it out",
  3: "One-word clue",
};

const INITIAL_STATE: RecordCorrectGuessActionState = {
  status: "idle",
};

export function PlayerGameplayScreen({ gameplay }: PlayerGameplayScreenProps) {
  const { game, isActivePlayer, activePlayerName, currentWord } = gameplay;

  const isReady = game.phase === "ready";
  const isRoundBreak = game.phase === "round_break";
  const round = game.current_round ?? 1;

  const [startError, setStartError] = useState<string | null>(null);
  const [isStarting, startTransition] = useTransition();

  const [state, formAction, isPending] = useActionState(
    recordCorrectGuessAction,
    INITIAL_STATE,
  );

  function handleStart() {
    setStartError(null);

    startTransition(async () => {
      const result = await startFirstTurnAction(game.id);

      if (!result.success) {
        setStartError(result.error);
      }
    });
  }

  return (
    <main className="mx-auto w-full max-w-2xl space-y-3 px-1 py-3 sm:px-2 sm:py-4">
      <header className="flex items-center justify-between gap-3">
        <div className="min-w-0">
          <h1 className="text-4xl leading-none font-black tracking-tight text-[#25221E] sm:text-5xl">
            {isRoundBreak ? "Nice round!" : (ROUND_NAMES[round] ?? "Game time")}
          </h1>

          <p className="mt-2 text-xs font-bold tracking-wide text-[#746E63]">
            Round {round} out of 3
          </p>
        </div>

        {(isReady || (game.phase === "in_progress" && isActivePlayer)) && (
          <div className="w-28 shrink-0">
            <HecklePostIts variant="mini" />
          </div>
        )}
      </header>

      {isReady ? (
        isActivePlayer ? (
          <DrawnCard
            stroke="#25221E"
            className="bg-[#FFF4CC] p-6 text-center sm:p-8"
          >
            <p className="text-xs font-black tracking-[0.18em] text-[#746E63] uppercase">
              You&apos;re up first!
            </p>

            <h2 className="mt-3 text-3xl font-black text-[#25221E] sm:text-4xl">
              Are you ready to start?
            </h2>

            <p className="mx-auto mt-3 max-w-sm text-sm font-medium text-[#746E63]">
              Get your team together. Your timer starts when you tap below.
            </p>

            <DrawnButton
              type="button"
              variant="solid"
              fill="#E85D3F"
              stroke="#25221E"
              paper="#FFFDF7"
              disabled={isStarting}
              onClick={handleStart}
              className="mt-7 w-full justify-center py-4 text-lg font-black"
            >
              {isStarting ? "Getting started..." : "Let's play!"}
            </DrawnButton>

            {startError && (
              <p role="alert" className="mt-4 text-sm font-bold text-[#C8463A]">
                {startError}
              </p>
            )}
          </DrawnCard>
        ) : (
          <DrawnCard
            stroke="#25221E"
            className="bg-[#FFFDF7] p-6 text-center sm:p-8"
          >
            <p className="text-xs font-black tracking-[0.18em] text-[#746E63] uppercase">
              Round 1 is ready
            </p>

            <h2 className="mt-3 text-2xl font-black text-[#E85D3F]">
              {activePlayerName
                ? `${activePlayerName} is up first!`
                : "Your team is getting ready!"}
            </h2>

            <p className="mt-3 text-sm font-medium text-[#746E63]">
              The first player will start the timer when they&apos;re ready.
            </p>
          </DrawnCard>
        )
      ) : isRoundBreak ? (
        <DrawnCard
          stroke="#25221E"
          className="bg-[#FFF4CC] p-6 text-center sm:p-8"
        >
          <p className="text-sm font-black uppercase text-[#746E63]">
            Round {round} complete
          </p>

          <h2 className="mt-3 text-2xl font-black text-[#25221E]">
            Get ready for the next round!
          </h2>

          <div className="mt-6">
            <TurnCountdown deadline={game.turn_deadline} label="" compact />
          </div>
        </DrawnCard>
      ) : isActivePlayer ? (
        <DrawnCard
          stroke="#25221E"
          className="bg-[#FFFDF7] p-4 text-center sm:p-7"
        >
          <div className="flex items-center justify-between gap-3">
            <p className="text-xs font-black tracking-[0.16em] text-[#E85D3F] uppercase">
              Your turn!
            </p>

            <div className="shrink-0 rounded-lg border-2 border-[#25221E] bg-[#FFF4CC] px-3 py-1.5">
              <p className="text-[9px] leading-none font-black tracking-wider text-[#746E63] uppercase">
                Time left
              </p>
              <div className="mt-1">
                <TurnCountdown deadline={game.turn_deadline} label="" />
              </div>
            </div>
          </div>

          <div className="my-5 rounded-xl border-2 border-dashed border-[#E8BD4A] bg-[#FFF4CC] px-4 py-7 sm:py-9">
            <p className="mb-2 text-[10px] font-bold tracking-wider text-[#746E63] uppercase">
              Your word
            </p>

            <p className="text-3xl font-black text-[#25221E] sm:text-5xl">
              {currentWord ?? "Getting your word..."}
            </p>
          </div>

          <p className="text-xs font-medium text-[#746E63]">
            Give clues. Tap when your team gets it!
          </p>

          <form action={formAction} className="mt-4 space-y-3">
            <input type="hidden" name="gameId" value={game.id} />
            <input
              type="hidden"
              name="expectedTurnId"
              value={game.current_turn_id ?? ""}
            />

            <DrawnButton
              type="submit"
              variant="solid"
              fill="#E85D3F"
              stroke="#25221E"
              paper="#FFFDF7"
              disabled={!currentWord || !game.current_turn_id || isPending}
              className="w-full justify-center py-4 text-lg font-black"
            >
              {isPending ? "Adding point..." : "They got it! +1"}
            </DrawnButton>
          </form>

          <p className="mt-3 text-[11px] font-medium text-[#746E63]">
            Honor system: only tap when your team guesses correctly!
          </p>

          {state.status === "error" && (
            <p role="alert" className="mt-4 text-sm font-bold text-[#C8463A]">
              {state.message}
            </p>
          )}

          {state.status === "success" && (
            <p className="mt-4 text-sm font-bold text-[#54865B]">
              Point added! Keep going!
            </p>
          )}
        </DrawnCard>
      ) : (
        <DrawnCard
          stroke="#25221E"
          className="bg-[#FFFDF7] p-6 text-center sm:p-8"
        >
          <p className="text-xs font-black tracking-[0.18em] text-[#746E63] uppercase">
            Hang tight!
          </p>

          <h2 className="mt-3 text-2xl font-black text-[#E85D3F]">
            Watch the clues!
          </h2>

          <p className="mt-3 text-sm font-medium text-[#746E63]">
            {activePlayerName
              ? `${activePlayerName} is giving clues. Cheer them on!`
              : "Another player is giving clues. Cheer your team on!"}
          </p>

          <p className="mt-6 text-sm font-bold text-[#25221E]">
            The active player has the secret word on their device.
          </p>
        </DrawnCard>
      )}
    </main>
  );
}
