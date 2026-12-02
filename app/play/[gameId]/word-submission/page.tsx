import { connection } from "next/server";
import { redirect } from "next/navigation";

import { JoinPageBrand } from "@/components/games/join-page-brand";
import { PlayerLobbyDecorations } from "@/components/games/player-lobby/player-lobby-decorations";
import { PlayerLobbyRefresh } from "@/components/games/player-lobby/player-lobby-refresh";
import { WordSubmissionFlow } from "@/components/games/word-submission/word-submission-flow";
import { WordSubmissionInstructions } from "@/components/games/word-submission/word-submission-instructions";
import { getPlayerGame } from "@/lib/participants/get-player-game";

export const instant = false;

type WordSubmissionPageProps = {
  params: Promise<{ gameId: string }>;
};

export default async function WordSubmissionPage({
  params,
}: WordSubmissionPageProps) {
  await connection();

  const { gameId } = await params;
  const { participant, game, submittedWords, hotSeatSubmission } =
    await getPlayerGame(gameId);

  if (game.phase !== "word_submission") {
    redirect(`/play/${gameId}/lobby`);
  }

  const configuredWordCount =
    typeof game.settings === "object" &&
    game.settings !== null &&
    !Array.isArray(game.settings) &&
    "words_per_player" in game.settings
      ? Number(game.settings.words_per_player)
      : 3;

  const requiredCount =
    Number.isInteger(configuredWordCount) &&
    configuredWordCount >= 1 &&
    configuredWordCount <= 4
      ? configuredWordCount
      : 3;

  const isHotSeat = game.mode === "hot_seat";

  const displayName = isHotSeat
    ? (hotSeatSubmission?.currentMemberName ?? participant.display_name)
    : participant.display_name;

  const initialSubmittedCount = isHotSeat
    ? (hotSeatSubmission?.submittedCount ?? 0)
    : submittedWords.length;

  return (
    <main className="relative isolate flex min-h-[100svh] items-center justify-center overflow-hidden bg-[#FFF8E7] px-4 py-8 sm:px-6">
      <PlayerLobbyDecorations />

      <PlayerLobbyRefresh gameId={gameId} phase={game.phase} />

      <section className="relative z-10 w-full max-w-lg space-y-5">
        <JoinPageBrand />

        <div className="space-y-2 text-center">
          <p className="text-sm font-semibold uppercase tracking-wide">
            It&apos;s your turn
          </p>

          <h1 className="text-3xl font-bold">
            {isHotSeat ? "Submit your words" : "Add your words"}
          </h1>

          <p className="text-sm text-muted-foreground">
            {isHotSeat
              ? "Take turns submitting words for each person on your team."
              : "Think of your words, then confirm each one before submitting."}
          </p>
        </div>

        <WordSubmissionInstructions />

        <WordSubmissionFlow
          gameId={gameId}
          displayName={displayName}
          requiredCount={requiredCount}
          initialSubmittedCount={initialSubmittedCount}
          isHotSeat={isHotSeat}
          initialTeamComplete={hotSeatSubmission?.teamComplete ?? false}
        />
      </section>
    </main>
  );
}
