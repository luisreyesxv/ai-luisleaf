import "server-only";

import { createAdminClient } from "@/lib/supabase/admin";
import { getHostGame } from "@/lib/games/get-host-game";

function getRequiredWordCount(settings: unknown): number {
  if (
    typeof settings === "object" &&
    settings !== null &&
    !Array.isArray(settings) &&
    "words_per_player" in settings
  ) {
    const count = Number(settings.words_per_player);

    if (Number.isInteger(count) && count >= 1 && count <= 4) {
      return count;
    }
  }

  return 3;
}

export async function getHostGameLobby(gameId: string) {
  const game = await getHostGame(gameId);
  const supabase = createAdminClient();

  const { data: participants, error } = await supabase
    .from("participants")
    .select("id, display_name, joined_at, disconnected_at, team_id")
    .eq("game_id", game.id)
    .is("removed_at", null)
    .order("joined_at", { ascending: true });

  if (error) {
    console.error("Failed to load game participants:", error);
    throw new Error("Unable to load game participants.");
  }

  const requiredWordCount = getRequiredWordCount(game.settings);

  let submittedCounts = new Map<string, number>();

  if (game.phase === "word_submission") {
    const { data: submittedWords, error: wordsError } = await supabase
      .from("game_words")
      .select("participant_id")
      .eq("game_id", game.id);

    if (wordsError) {
      console.error("Failed to load word submissions:", wordsError);
      throw new Error("Unable to load word submission progress.");
    }

    submittedCounts = (submittedWords ?? []).reduce((counts, word) => {
      counts.set(
        word.participant_id,
        (counts.get(word.participant_id) ?? 0) + 1,
      );

      return counts;
    }, new Map<string, number>());
  }

  let sixVSixTeams: {
    id: string;
    name: string;
    participants: {
      id: string;
      display_name: string;
      disconnected_at: string | null;
    }[];
  }[] = [];

  if (game.mode === "six_v_six") {
    const { data: teams, error: teamsError } = await supabase
      .from("teams")
      .select("id, name")
      .eq("game_id", game.id)
      .in("name", ["Team 1", "Team 2"])
      .order("name", { ascending: true });

    if (teamsError) {
      console.error("Failed to load Six vs Six teams:", teamsError);
      throw new Error("Unable to load Six vs Six teams.");
    }

    sixVSixTeams = (teams ?? []).map((team) => ({
      id: team.id,
      name: team.name,
      participants: (participants ?? [])
        .filter((participant) => participant.team_id === team.id)
        .map((participant) => ({
          id: participant.id,
          display_name: participant.display_name,
          disconnected_at: participant.disconnected_at,
        })),
    }));
  }

  let hotSeatDevices: {
    teamId: string;
    teamName: string;
    participant: {
      id: string;
      display_name: string;
      disconnected_at: string | null;
    } | null;
  }[] = [];

  let hotSeatRosters: {
    teamId: string;
    teamName: string;
    members: {
      id: string;
      displayName: string;
      sortOrder: number;
    }[];
  }[] = [];

  if (game.mode === "hot_seat") {
    const [
      { data: teams, error: teamsError },
      { data: reservations, error: reservationsError },
      { data: rosterMembers, error: rosterError },
    ] = await Promise.all([
      supabase
        .from("teams")
        .select("id, name")
        .eq("game_id", game.id)
        .in("name", ["Team 1", "Team 2"])
        .order("name", { ascending: true }),

      supabase
        .from("hot_seat_team_devices")
        .select("team_id, participant_id")
        .eq("game_id", game.id),

      supabase
        .from("hot_seat_team_members")
        .select("id, team_id, display_name, sort_order")
        .eq("game_id", game.id)
        .order("sort_order", { ascending: true }),
    ]);

    if (teamsError) {
      console.error("Failed to load Hot Seat teams:", teamsError);
      throw new Error("Unable to load Hot Seat teams.");
    }

    if (reservationsError) {
      console.error(
        "Failed to load Hot Seat device reservations:",
        reservationsError,
      );
      throw new Error("Unable to load Hot Seat device reservations.");
    }

    if (rosterError) {
      console.error("Failed to load Hot Seat rosters:", rosterError);
      throw new Error("Unable to load Hot Seat rosters.");
    }

    const participantsById = new Map(
      (participants ?? []).map((participant) => [participant.id, participant]),
    );

    const reservationsByTeam = new Map(
      (reservations ?? []).map((reservation) => [
        reservation.team_id,
        reservation.participant_id,
      ]),
    );

    hotSeatDevices = (teams ?? []).map((team) => {
      const participantId = reservationsByTeam.get(team.id);
      const participant = participantId
        ? participantsById.get(participantId)
        : undefined;

      return {
        teamId: team.id,
        teamName: team.name,
        participant: participant
          ? {
              id: participant.id,
              display_name: participant.display_name,
              disconnected_at: participant.disconnected_at,
            }
          : null,
      };
    });

    const membersByTeam = new Map<
      string,
      {
        id: string;
        displayName: string;
        sortOrder: number;
      }[]
    >();

    for (const member of rosterMembers ?? []) {
      const members = membersByTeam.get(member.team_id) ?? [];

      members.push({
        id: member.id,
        displayName: member.display_name,
        sortOrder: member.sort_order,
      });

      membersByTeam.set(member.team_id, members);
    }

    hotSeatRosters = (teams ?? []).map((team) => ({
      teamId: team.id,
      teamName: team.name,
      members: membersByTeam.get(team.id) ?? [],
    }));
  }

  return {
    game,
    requiredWordCount,
    sixVSixTeams,
    hotSeatDevices,
    hotSeatRosters,
    participants: (participants ?? []).map((participant) => ({
      ...participant,
      submittedCount: submittedCounts.get(participant.id) ?? 0,
    })),
  };
}
