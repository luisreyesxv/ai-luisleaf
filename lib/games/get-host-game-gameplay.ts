import "server-only";

import { createAdminClient } from "@/lib/supabase/admin";
import { getHostGame } from "@/lib/games/get-host-game";

export async function getHostGameGameplay(gameId: string) {
  const game = await getHostGame(gameId);
  const supabase = createAdminClient();

  const { data: state, error: stateError } = await supabase
    .from("games")
    .select(
      "current_round, current_team_id, current_participant_id, current_turn_id, turn_deadline, round_break_deadline",
    )
    .eq("id", game.id)
    .single();

  if (stateError) {
    console.error("Failed to load gameplay state:", stateError);
    throw new Error("Unable to load gameplay state.");
  }

  const roundNumber = state.current_round;

  const [
    { data: teams, error: teamsError },
    { data: scores, error: scoresError },
    { data: roundWords, error: wordsError },
  ] = await Promise.all([
    supabase
      .from("teams")
      .select("id, name")
      .eq("game_id", game.id)
      .order("name", { ascending: true }),

    supabase
      .from("game_round_scores")
      .select("round_number, team_id, score")
      .eq("game_id", game.id),

    roundNumber
      ? supabase
          .from("game_round_words")
          .select("status")
          .eq("game_id", game.id)
          .eq("round_number", roundNumber)
      : Promise.resolve({ data: [], error: null }),
  ]);

  if (teamsError) {
    console.error("Failed to load gameplay teams:", teamsError);
    throw new Error("Unable to load gameplay teams.");
  }

  if (scoresError) {
    console.error("Failed to load gameplay scores:", scoresError);
    throw new Error("Unable to load gameplay scores.");
  }

  if (wordsError) {
    console.error("Failed to load round progress:", wordsError);
    throw new Error("Unable to load round progress.");
  }

  const teamList = teams ?? [];
  const teamById = new Map(teamList.map((team) => [team.id, team]));

  let activePlayer: {
    name: string;
    participantId: string | null;
    hotSeatMemberId: string | null;
    position: number;
  } | null = null;

  let roundPlayerId: string | null = null;
  let activeTurnNumber: number | null = null;

  if (game.phase === "ready" && roundNumber && state.current_team_id) {
    const { data: roundPlayer, error: playerError } = await supabase
      .from("game_round_players")
      .select("id, participant_id, hot_seat_team_member_id, position")
      .eq("game_id", game.id)
      .eq("round_number", roundNumber)
      .eq("team_id", state.current_team_id)
      .eq("position", 1)
      .maybeSingle();

    if (playerError) {
      console.error("Failed to load starting player:", playerError);
      throw new Error("Unable to load the starting player.");
    }

    if (roundPlayer) {
      roundPlayerId = roundPlayer.id;

      if (roundPlayer.participant_id) {
        const { data: participant, error: participantError } = await supabase
          .from("participants")
          .select("id, display_name")
          .eq("id", roundPlayer.participant_id)
          .eq("game_id", game.id)
          .maybeSingle();

        if (participantError) {
          console.error(
            "Failed to load starting participant:",
            participantError,
          );
          throw new Error("Unable to load the starting player.");
        }

        if (participant) {
          activePlayer = {
            name: participant.display_name,
            participantId: participant.id,
            hotSeatMemberId: null,
            position: roundPlayer.position,
          };
        }
      } else if (roundPlayer.hot_seat_team_member_id) {
        const { data: member, error: memberError } = await supabase
          .from("hot_seat_team_members")
          .select("id, display_name")
          .eq("id", roundPlayer.hot_seat_team_member_id)
          .eq("game_id", game.id)
          .maybeSingle();

        if (memberError) {
          console.error(
            "Failed to load starting Hot Seat player:",
            memberError,
          );
          throw new Error("Unable to load the starting player.");
        }

        if (member) {
          activePlayer = {
            name: member.display_name,
            participantId: null,
            hotSeatMemberId: member.id,
            position: roundPlayer.position,
          };
        }
      }
    }
  } else if (state.current_turn_id && roundNumber) {
    const { data: turn, error: turnError } = await supabase
      .from("game_turns")
      .select("id, round_player_id, turn_number, started_at, deadline")
      .eq("id", state.current_turn_id)
      .eq("game_id", game.id)
      .maybeSingle();

    if (turnError) {
      console.error("Failed to load active turn:", turnError);
      throw new Error("Unable to load the active turn.");
    }

    if (turn) {
      roundPlayerId = turn.round_player_id;
      activeTurnNumber = turn.turn_number;

      const { data: roundPlayer, error: playerError } = await supabase
        .from("game_round_players")
        .select("participant_id, hot_seat_team_member_id, position")
        .eq("id", turn.round_player_id)
        .eq("game_id", game.id)
        .eq("round_number", roundNumber)
        .maybeSingle();

      if (playerError) {
        console.error("Failed to load active round player:", playerError);
        throw new Error("Unable to load the active player.");
      }

      if (roundPlayer?.participant_id) {
        const { data: participant, error: participantError } = await supabase
          .from("participants")
          .select("id, display_name")
          .eq("id", roundPlayer.participant_id)
          .eq("game_id", game.id)
          .maybeSingle();

        if (participantError) {
          console.error("Failed to load active participant:", participantError);
          throw new Error("Unable to load the active player.");
        }

        if (participant) {
          activePlayer = {
            name: participant.display_name,
            participantId: participant.id,
            hotSeatMemberId: null,
            position: roundPlayer.position,
          };
        }
      } else if (roundPlayer?.hot_seat_team_member_id) {
        const { data: member, error: memberError } = await supabase
          .from("hot_seat_team_members")
          .select("id, display_name")
          .eq("id", roundPlayer.hot_seat_team_member_id)
          .eq("game_id", game.id)
          .maybeSingle();

        if (memberError) {
          console.error("Failed to load active Hot Seat player:", memberError);
          throw new Error("Unable to load the active player.");
        }

        if (member) {
          activePlayer = {
            name: member.display_name,
            participantId: null,
            hotSeatMemberId: member.id,
            position: roundPlayer.position,
          };
        }
      }
    }
  }

  const roundScores = teamList.map((team) => ({
    teamId: team.id,
    teamName: team.name,
    score:
      (scores ?? []).find(
        (score) =>
          score.team_id === team.id && score.round_number === roundNumber,
      )?.score ?? 0,
  }));

  const totalScores = teamList.map((team) => ({
    teamId: team.id,
    teamName: team.name,
    score: (scores ?? [])
      .filter((score) => score.team_id === team.id)
      .reduce((total, score) => total + score.score, 0),
  }));

  const wordStatuses = roundWords ?? [];

  return {
    game,
    round: roundNumber,
    phase: game.phase,
    currentTeam: state.current_team_id
      ? (teamById.get(state.current_team_id) ?? null)
      : null,
    activePlayer,
    roundPlayerId,
    activeTurnNumber,
    turn: {
      id: state.current_turn_id,
      deadline: state.turn_deadline,
    },
    roundBreakDeadline: state.round_break_deadline,
    roundScores,
    totalScores,
    wordProgress: {
      total: wordStatuses.length,
      guessed: wordStatuses.filter((word) => word.status === "guessed").length,
      remaining: wordStatuses.filter((word) => word.status !== "guessed")
        .length,
    },
  };
}
