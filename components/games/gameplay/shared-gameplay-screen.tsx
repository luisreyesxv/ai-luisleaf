import { DrawnCard } from "@/components/drawably/drawn-card";
import { GameplayScoreboard } from "@/components/games/gameplay/gameplay-scoreboard";
import { HecklePostIts } from "@/components/games/gameplay/heckle-post-its";
import { TurnCountdown } from "@/components/games/gameplay/turn-countdown";
import { getHostGameGameplay } from "@/lib/games/get-host-game-gameplay";

type SharedGameplayScreenProps = {
  gameplay: Awaited<ReturnType<typeof getHostGameGameplay>>;
};

const ROUND_NAMES: Record<number, string> = {
  1: "Describe",
  2: "Act it out",
  3: "One-word clue",
};

export function SharedGameplayScreen({ gameplay }: SharedGameplayScreenProps) {
  const {
    game,
    round,
    phase,
    currentTeam,
    activePlayer,
    turn,
    roundBreakDeadline,
    roundScores,
    totalScores,
    wordProgress,
  } = gameplay;

  const isReady = phase === "ready";
  const isRoundBreak = phase === "round_break";
  const isComplete = game.status === "completed" || phase === "completed";

  const displayedScores = isComplete ? totalScores : roundScores;
  const highestScore = Math.max(0, ...totalScores.map((team) => team.score));
  const winners = totalScores.filter((team) => team.score === highestScore);
  const hasWinner = winners.length === 1;

  return (
    <main className="mx-auto w-full max-w-5xl space-y-5 px-4 py-5 sm:px-6 sm:py-7">
      <header className="space-y-2 text-center">
        <h1 className="text-4xl font-black tracking-tight text-[#25221E] sm:text-5xl">
          {isComplete
            ? "That's a wrap!"
            : isRoundBreak
              ? "Round complete!"
              : (ROUND_NAMES[round ?? 1] ?? "Game time")}
        </h1>

        <p className="text-xs font-bold tracking-wide text-[#746E63]">
          {isComplete ? "Final results" : `Round ${round ?? 1} out of 3`}
        </p>
      </header>

      {isReady && (
        <DrawnCard
          stroke="#25221E"
          className="bg-[#FFF4CC] p-5 text-center sm:p-7"
        >
          <p className="text-xs font-black tracking-[0.18em] text-[#746E63] uppercase">
            Starting team
          </p>

          <h2 className="mt-2 text-3xl font-black text-[#E85D3F] sm:text-4xl">
            {currentTeam?.name ?? "Get ready!"}
          </h2>

          <p className="mt-3 text-lg font-bold text-[#25221E]">
            {activePlayer?.name
              ? `${activePlayer.name} is up first!`
              : "Getting the first player ready…"}
          </p>

          <p className="mt-2 text-sm font-medium text-[#746E63]">
            The round starts when the first player is ready.
          </p>
        </DrawnCard>
      )}

      {!isComplete && !isRoundBreak && !isReady && (
        <DrawnCard
          stroke="#25221E"
          className="bg-[#FFFDF7] p-5 text-center sm:p-7"
        >
          <p className="text-xs font-black tracking-[0.18em] text-[#746E63] uppercase">
            Now playing
          </p>

          <h2 className="mt-2 text-3xl font-black text-[#E85D3F] sm:text-4xl">
            {currentTeam?.name ?? "Get ready!"}
          </h2>

          <p className="mt-2 text-lg font-bold text-[#25221E]">
            {activePlayer?.name
              ? `${activePlayer.name} is up!`
              : "Getting the next player ready…"}
          </p>

          <div className="mt-5">
            <TurnCountdown deadline={turn.deadline} label="Time left" />
          </div>
        </DrawnCard>
      )}

      {!isComplete && <HecklePostIts variant="shared" />}

      {isRoundBreak && (
        <DrawnCard
          stroke="#25221E"
          className="bg-[#FFF4CC] p-6 text-center sm:p-8"
        >
          <p className="text-sm font-black text-[#746E63]">
            ROUND {round ?? ""} FINISHED
          </p>

          <div className="mt-5">
            <TurnCountdown
              deadline={roundBreakDeadline}
              label="Next round starts in"
            />
          </div>
        </DrawnCard>
      )}

      {isComplete && (
        <DrawnCard
          stroke="#25221E"
          className="bg-[#FFF4CC] p-6 text-center sm:p-8"
        >
          <p className="text-xs font-black tracking-[0.2em] text-[#746E63] uppercase">
            {hasWinner ? "The winners" : "It's a tie!"}
          </p>

          <h2 className="mt-2 text-3xl font-black text-[#E85D3F] sm:text-4xl">
            {hasWinner
              ? winners[0]?.teamName
              : winners.map((team) => team.teamName).join(" & ")}
          </h2>

          <p className="mt-2 text-sm font-medium text-[#746E63]">
            {highestScore} {highestScore === 1 ? "point" : "points"}
          </p>
        </DrawnCard>
      )}

      <GameplayScoreboard
        scores={displayedScores}
        title={isComplete ? "Final scores" : "Scoreboard"}
        wordProgress={
          isComplete
            ? undefined
            : {
                guessed: wordProgress.guessed,
                total: wordProgress.total,
              }
        }
      />

      {!isComplete && (
        <p className="text-center text-xs font-medium text-[#746E63]">
          Keep cheering! The shared screen never reveals the secret word.
        </p>
      )}
    </main>
  );
}
