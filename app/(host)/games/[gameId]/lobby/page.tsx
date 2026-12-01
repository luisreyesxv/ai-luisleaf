import { connection } from "next/server";

import { GameDetailsCard } from "@/components/games/lobby/game-details-card";
import { GameJoinCodeCard } from "@/components/games/lobby/game-join-code-card";
import { LobbyRefresh } from "@/components/games/lobby/lobby-refresh";
import { LobbyHeader } from "@/components/games/lobby/lobby-header";
import { LobbyPlayerList } from "@/components/games/lobby/lobby-player-list";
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
  const { game, participants, requiredWordCount } =
    await getHostGameLobby(gameId);

  return (
    <main className="space-y-8">
      <LobbyRefresh gameId={game.id} phase={game.phase} status={game.status} />
      <LobbyHeader />

      {game.status === "active" && <EndGameForm gameId={game.id} />}

      <div className="grid grid-cols-1 gap-6 md:grid-cols-2">
        <GameJoinCodeCard joinCode={game.join_code} />

        <GameDetailsCard
          mode={game.mode}
          status={game.status}
          phase={game.phase}
        />
      </div>

      <LobbyPlayerList
        gameId={game.id}
        participants={participants}
        phase={game.phase}
        requiredWordCount={requiredWordCount}
      />
      {game.phase === "lobby" ? (
        <StartGameForm gameId={game.id} guestCount={participants.length} />
      ) : (
        <section className="rounded-xl border border-border bg-card p-6">
          <h2 className="text-lg font-bold text-foreground">Game started</h2>

          <p className="mt-2 text-sm text-muted">
            The lobby is closed. The next step is collecting words from your
            players.
          </p>
        </section>
      )}
    </main>
  );
}
