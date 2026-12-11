import { connection } from "next/server";

import { GameDetailsCard } from "@/components/games/lobby/game-details-card";
import { GameJoinCodeCard } from "@/components/games/lobby/game-join-code-card";
import { LobbyRefresh } from "@/components/games/lobby/lobby-refresh";
import { LobbyHeader } from "@/components/games/lobby/lobby-header";
import { LobbyPlayerList } from "@/components/games/lobby/lobby-player-list";
import { HotSeatRosterEditor } from "@/components/games/lobby/hot-seat-roster-editor";
import { SixVSixTeamEditor } from "@/components/games/lobby/six-v-six-team-editor";
import { StartGameForm } from "@/components/games/lobby/start-game-form";
import { EndGameForm } from "@/components/games/lobby/end-game-form";
import { SharedGameplayScreen } from "@/components/games/gameplay/shared-gameplay-screen";

import { getHostGame } from "@/lib/games/get-host-game";
import { getHostGameGameplay } from "@/lib/games/get-host-game-gameplay";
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
  const game = await getHostGame(gameId);

  const isLobbyPhase =
    game.phase === "lobby" || game.phase === "word_submission";

  if (!isLobbyPhase) {
    const gameplay = await getHostGameGameplay(gameId);

    return (
      <main className="space-y-4">
        <LobbyRefresh
          gameId={game.id}
          phase={game.phase}
          status={game.status}
        />

        {game.status === "active" && (
          <section className="mx-auto w-full max-w-5xl px-4 pt-2 sm:px-6">
            <EndGameForm gameId={game.id} primary />
          </section>
        )}

        <SharedGameplayScreen gameplay={gameplay} />
      </main>
    );
  }

  const {
    game: lobbyGame,
    participants,
    requiredWordCount,
    sixVSixTeams,
    hotSeatDevices,
    hotSeatRosters,
  } = await getHostGameLobby(gameId);

  const isLobby = lobbyGame.phase === "lobby";

  const unassignedParticipants = participants
    .filter((participant) => participant.team_id === null)
    .map((participant) => ({
      id: participant.id,
      display_name: participant.display_name,
      disconnected_at: participant.disconnected_at,
    }));

  const teamAssignmentReady =
    sixVSixTeams.length === 2 &&
    unassignedParticipants.length === 0 &&
    sixVSixTeams.every(
      (team) => team.participants.length >= 1 && team.participants.length <= 6,
    );

  return (
    <main className="space-y-2">
      <LobbyRefresh
        gameId={lobbyGame.id}
        phase={lobbyGame.phase}
        status={lobbyGame.status}
      />

      <LobbyHeader />

      <section>
        <div className="grid grid-cols-1 gap-4 lg:grid-cols-2">
          {lobbyGame.status === "active" && (
            <EndGameForm gameId={lobbyGame.id} primary={!isLobby} />
          )}

          {isLobby && (
            <StartGameForm
              gameId={lobbyGame.id}
              mode={lobbyGame.mode}
              guestCount={participants.length}
              teamAssignmentReady={
                lobbyGame.mode === "six_v_six" ? teamAssignmentReady : true
              }
            />
          )}
        </div>
      </section>

      <div className="grid grid-rows-[1.25fr_0.20fr] grid-cols-1 gap-4">
        <GameJoinCodeCard joinCode={lobbyGame.join_code} />

        <GameDetailsCard
          mode={lobbyGame.mode}
          status={lobbyGame.status}
          phase={lobbyGame.phase}
        />
      </div>

      {lobbyGame.mode === "six_v_six" && (
        <SixVSixTeamEditor
          gameId={lobbyGame.id}
          teams={sixVSixTeams}
          unassignedParticipants={unassignedParticipants}
          readOnly={!isLobby}
        />
      )}

      <LobbyPlayerList
        gameId={lobbyGame.id}
        mode={lobbyGame.mode}
        participants={participants}
        phase={lobbyGame.phase}
        requiredWordCount={requiredWordCount}
        hotSeatDevices={hotSeatDevices}
      />

      {lobbyGame.mode === "hot_seat" && (
        <HotSeatRosterEditor
          gameId={lobbyGame.id}
          rosters={hotSeatRosters}
          readOnly={!isLobby}
        />
      )}
    </main>
  );
}
