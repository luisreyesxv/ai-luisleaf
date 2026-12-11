"use server";

import { revalidatePath } from "next/cache";
import { z } from "zod";

import { getGuestParticipant } from "@/lib/participants/get-guest-participants";
import { createAdminClient } from "@/lib/supabase/admin";

const recordCorrectGuessSchema = z.object({
  gameId: z.string().uuid(),
  expectedTurnId: z.string().uuid(),
});

export type RecordCorrectGuessActionState =
  | { status: "idle" }
  | { status: "error"; message: string }
  | {
      status: "success";
      score: number;
      remainingWords: number;
      phase: string;
      roundBreakDeadline: string | null;
    };

export async function recordCorrectGuessAction(
  _previousState: RecordCorrectGuessActionState,
  formData: FormData,
): Promise<RecordCorrectGuessActionState> {
  const parsed = recordCorrectGuessSchema.safeParse({
    gameId: formData.get("gameId"),
    expectedTurnId: formData.get("expectedTurnId"),
  });

  if (!parsed.success) {
    return { status: "error", message: "Invalid game or turn." };
  }

  const { gameId, expectedTurnId } = parsed.data;
  const participant = await getGuestParticipant(gameId);

  if (!participant) {
    return { status: "error", message: "Your player session has expired." };
  }

  const supabase = createAdminClient();

  const { data: game, error: gameError } = await supabase
    .from("games")
    .select(
      "status, phase, mode, current_round, current_team_id, current_turn_id",
    )
    .eq("id", gameId)
    .maybeSingle();

  if (gameError) {
    console.error("Failed to verify scoring game:", gameError);
    return { status: "error", message: "Unable to verify the current turn." };
  }

  if (
    !game ||
    game.status !== "active" ||
    game.phase !== "in_progress" ||
    game.current_turn_id !== expectedTurnId ||
    !game.current_round ||
    !game.current_team_id
  ) {
    return {
      status: "error",
      message: "This turn has already changed. Please wait for the next turn.",
    };
  }

  const { data: turn, error: turnError } = await supabase
    .from("game_turns")
    .select("id, round_player_id, team_id")
    .eq("id", expectedTurnId)
    .eq("game_id", gameId)
    .is("ended_at", null)
    .maybeSingle();

  if (turnError) {
    console.error("Failed to verify scoring turn:", turnError);
    return { status: "error", message: "Unable to verify the current turn." };
  }

  if (!turn || turn.team_id !== game.current_team_id) {
    return {
      status: "error",
      message: "This turn is no longer active.",
    };
  }

  const { data: roundPlayer, error: playerError } = await supabase
    .from("game_round_players")
    .select("team_id, participant_id, hot_seat_team_member_id")
    .eq("id", turn.round_player_id)
    .eq("game_id", gameId)
    .eq("round_number", game.current_round)
    .maybeSingle();

  if (playerError) {
    console.error("Failed to verify active round player:", playerError);
    return { status: "error", message: "Unable to verify the active player." };
  }

  if (!roundPlayer || roundPlayer.team_id !== game.current_team_id) {
    return {
      status: "error",
      message: "The active player could not be verified.",
    };
  }

  let isAuthorized = false;

  if (game.mode === "six_v_six") {
    isAuthorized = roundPlayer.participant_id === participant.id;
  } else if (game.mode === "hot_seat" && roundPlayer.hot_seat_team_member_id) {
    const { data: device, error: deviceError } = await supabase
      .from("hot_seat_team_devices")
      .select("team_id")
      .eq("game_id", gameId)
      .eq("participant_id", participant.id)
      .maybeSingle();

    if (deviceError) {
      console.error("Failed to verify Hot Seat scoring device:", deviceError);
      return { status: "error", message: "Unable to verify your team device." };
    }

    isAuthorized = device?.team_id === game.current_team_id;
  }

  if (!isAuthorized) {
    return {
      status: "error",
      message: "Only the active player's device can award points.",
    };
  }

  const { data, error } = await supabase.rpc("record_correct_guess", {
    p_game_id: gameId,
    p_expected_turn_id: expectedTurnId,
  });

  if (error) {
    console.error("Failed to record correct guess:", error);

    return {
      status: "error",
      message: "That point could not be recorded. Please try again.",
    };
  }

  const result = data?.[0];

  if (!result) {
    return {
      status: "error",
      message: "The scoring result could not be loaded.",
    };
  }

  revalidatePath(`/play/${gameId}/lobby`);
  revalidatePath(`/games/${gameId}/lobby`);

  return {
    status: "success",
    score: result.score,
    remainingWords: result.remaining_words,
    phase: result.phase,
    roundBreakDeadline: result.round_break_deadline,
  };
}
