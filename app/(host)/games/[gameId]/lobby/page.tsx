import { connection } from "next/server";

import { GameDetailsCard } from "@/components/games/lobby/game-details-card";
import { GameJoinCodeCard } from "@/components/games/lobby/game-join-code-card";
import { LobbyRefresh } from "@/components/games/lobby/lobby-refresh";
import { LobbyHeader } from "@/components/games/lobby/lobby-header";
import { LobbyPlayerList } from "@/components/games/lobby/lobby-player-list";
import { HotSeatRosterEditor } from "@/components/games/lobby/hot-seat-roster-editor";
import { StartGameForm } from "@/components/games/lobby/start-game-form";
import { EndGameForm } from "@/components/games/lobby/end-game-form";

import { getHostGameLobby } from "@/lib/games/get-host-game-lobby";

export const instant = false;

type LobbyPageProps = {
  params: Promise<{
    gameId: string;
  }>;
};

export default async function LobbyPage({ params }: LobbyPageProps) {
  await connection();

  const { gameId } = await params;

  const {
    game,
    participants,
    requiredWordCount,
    hotSeatDevices,
    hotSeatRosters,
  } = await getHostGameLobby(gameId);

  const isLobby = game.phase === "lobby";

  return (
    <main className="space-y-2">
      <LobbyRefresh gameId={game.id} phase={game.phase} status={game.status} />
      <LobbyHeader />

      {/* Game controls */}
      <section className="">
        <div className="grid grid-cols-1 gap-4 lg:grid-cols-2">
          {game.status === "active" && (
            <EndGameForm gameId={game.id} primary={!isLobby} />
          )}

          {isLobby && (
            <StartGameForm
              gameId={game.id}
              mode={game.mode}
              guestCount={participants.length}
            />
          )}
        </div>
      </section>

      <div className="grid grid-rows-[1.25fr_0.20fr] grid-cols-1 gap-4 ">
        <GameJoinCodeCard joinCode={game.join_code} />

        <GameDetailsCard
          mode={game.mode}
          status={game.status}
          phase={game.phase}
        />
      </div>

      <LobbyPlayerList
        gameId={game.id}
        mode={game.mode}
        participants={participants}
        phase={game.phase}
        requiredWordCount={requiredWordCount}
        hotSeatDevices={hotSeatDevices}
      />

      {game.mode === "hot_seat" && (
        <HotSeatRosterEditor
          gameId={game.id}
          rosters={hotSeatRosters}
          readOnly={!isLobby}
        />
      )}
    </main>
  );
}
