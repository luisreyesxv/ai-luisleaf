"use server";

import { revalidatePath } from "next/cache";

import { getGuestParticipant } from "@/lib/participants/get-guest-participants";
import { createAdminClient } from "@/lib/supabase/admin";

export type StartFirstTurnResult =
  | { success: true }
  | { success: false; error: string };

export async function startFirstTurnAction(
  gameId: string,
): Promise<StartFirstTurnResult> {
  const participant = await getGuestParticipant(gameId);

  if (!participant) {
    return {
      success: false,
      error: "Your player session has expired. Please rejoin the game.",
    };
  }

  try {
    const supabase = createAdminClient();

    const { data, error } = await supabase.rpc("start_first_turn", {
      p_game_id: gameId,
      p_participant_id: participant.id,
    });

    if (error) {
      console.error("Failed to start the first turn:", error);

      if (error.message.includes("NOT_SELECTED_PLAYER")) {
        return {
          success: false,
          error: "Only the selected starting player can begin the round.",
        };
      }

      if (error.message.includes("GAME_NOT_READY")) {
        return {
          success: false,
          error: "The game has already moved on. Please wait for the update.",
        };
      }

      if (error.message.includes("PARTICIPANT_NOT_FOUND")) {
        return {
          success: false,
          error: "Your player session is no longer active. Please rejoin.",
        };
      }

      return {
        success: false,
        error: "The round couldn't be started. Please try again.",
      };
    }

    if (data !== true) {
      return {
        success: false,
        error: "The round couldn't be started. Please try again.",
      };
    }

    revalidatePath(`/play/${gameId}/lobby`);
    revalidatePath(`/games/${gameId}/lobby`);

    return { success: true };
  } catch (error) {
    console.error("Starting the first turn failed:", error);

    return {
      success: false,
      error: "Something went wrong. Please try again.",
    };
  }
}
