import { connection } from "next/server";
import { redirect } from "next/navigation";

import { JoinPageBrand } from "@/components/games/join-page-brand";
import { PlayerGameplayScreen } from "@/components/games/gameplay/player-gameplay-screen";
import { PlayerLobbyDecorations } from "@/components/games/player-lobby/player-lobby-decorations";
import { PlayerLobbyFunFact } from "@/components/games/player-lobby/player-lobby-fun-fact";
import { PlayerLobbyRefresh } from "@/components/games/player-lobby/player-lobby-refresh";
import { PlayerLobbyWelcome } from "@/components/games/player-lobby/player-lobby-welcome";
import { getPlayerGameGameplay } from "@/lib/participants/get-player-game-gameplay";

export const instant = false;

type PlayerLobbyPageProps = {
  params: Promise<{ gameId: string }>;
};

export default async function PlayerLobbyPage({
  params,
}: PlayerLobbyPageProps) {
  await connection();

  const { gameId } = await params;
  const gameplay = await getPlayerGameGameplay(gameId);
  const { participant, game } = gameplay;

  if (game.phase === "word_submission") {
    redirect(`/play/${gameId}/word-submission`);
  }

  const isGameplay = ["ready", "in_progress", "round_break"].includes(
    game.phase,
  );

  const isWaiting = game.phase === "lobby";

  return (
    <main className="relative isolate min-h-[100svh] overflow-hidden bg-[#FFF8E7] px-4 py-4 sm:px-6 sm:py-6">
      {isGameplay ? (
        <>
          <PlayerLobbyRefresh gameId={gameId} phase={game.phase} />

          <section className="relative z-10 mx-auto w-full max-w-2xl">
            <div className="mb-1">
              <JoinPageBrand />
            </div>

            <PlayerGameplayScreen gameplay={gameplay} />
          </section>
        </>
      ) : (
        <>
          <PlayerLobbyDecorations />

          <PlayerLobbyRefresh gameId={gameId} phase={game.phase} />

          <section className="relative z-10 mx-auto flex min-h-[80svh] w-full max-w-lg flex-col justify-center space-y-5">
            <JoinPageBrand />

            <PlayerLobbyWelcome
              displayName={participant.display_name}
              isWaiting={isWaiting}
            />

            <PlayerLobbyFunFact />
          </section>
        </>
      )}
    </main>
  );
}
