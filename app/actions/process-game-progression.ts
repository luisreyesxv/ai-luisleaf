"use server";

import { z } from "zod";

import { getGuestParticipant } from "@/lib/participants/get-guest-participants";
import { createClient } from "@/lib/supabase/server";
import { createAdminClient } from "@/lib/supabase/admin";

const schema = z.object({
  gameId: z.string().uuid(),
});

export async function processGameProgressionAction(
  gameIdInput: string,
): Promise<boolean> {
  const parsed = schema.safeParse({ gameId: gameIdInput });

  if (!parsed.success) {
    return false;
  }

  const { gameId } = parsed.data;
  const authClient = await createClient();
  const { data: claimsData } = await authClient.auth.getClaims();
  const userId = claimsData?.claims?.sub;

  const participant = await getGuestParticipant(gameId);
  const supabase = createAdminClient();

  const { data: game, error: gameError } = await supabase
    .from("games")
    .select(
      "host_id, status, phase, current_turn_id, turn_deadline, round_break_deadline",
    )
    .eq("id", gameId)
    .maybeSingle();

  if (gameError) {
    console.error("Failed to load game progression state:", gameError);
    return false;
  }

  if (!game || game.status !== "active") {
    return false;
  }

  const isHost = typeof userId === "string" && game.host_id === userId;

  if (!isHost && !participant) {
    return false;
  }

  const now = Date.now();

  if (
    game.phase === "in_progress" &&
    game.current_turn_id &&
    game.turn_deadline &&
    new Date(game.turn_deadline).getTime() <= now
  ) {
    const { data, error } = await supabase.rpc("process_turn_timeout", {
      p_game_id: gameId,
      p_expected_turn_id: game.current_turn_id,
    });

    if (error) {
      if (
        !error.message.includes("TURN_NOT_EXPIRED") &&
        !error.message.includes("CONFLICT")
      ) {
        console.error("Failed to process turn timeout:", error);
      }

      return false;
    }

    return Boolean(data?.length);
  }

  if (
    game.phase === "round_break" &&
    game.round_break_deadline &&
    new Date(game.round_break_deadline).getTime() <= now
  ) {
    const { data, error } = await supabase.rpc("process_round_break", {
      p_game_id: gameId,
    });

    if (error) {
      if (
        !error.message.includes("ROUND_BREAK_NOT_EXPIRED") &&
        !error.message.includes("CONFLICT")
      ) {
        console.error("Failed to process round break:", error);
      }

      return false;
    }

    return Boolean(data?.length);
  }

  return false;
}
