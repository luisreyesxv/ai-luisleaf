"use server";

import { revalidatePath } from "next/cache";

import { createAdminClient } from "@/lib/supabase/admin";
import { getHostGame } from "@/lib/games/get-host-game";

type RemoveParticipantResult = {
  success: boolean;
  error?: string;
};

export async function removeParticipantAction(
  gameId: string,
  participantId: string,
): Promise<RemoveParticipantResult> {
  if (!gameId || !participantId) {
    return {
      success: false,
      error: "Missing game or participant.",
    };
  }

  try {
    // Verify the signed-in user owns this game.
    const game = await getHostGame(gameId);

    // Use the admin client for the protected database operation.
    const supabase = createAdminClient();

    const { data, error } = await supabase.rpc("remove_participant", {
      p_game_id: game.id,
      p_participant_id: participantId,
    });

    if (error) {
      console.error("Failed to remove participant:", error);

      return {
        success: false,
        error: "Unable to remove this player.",
      };
    }

    if (data !== true) {
      return {
        success: false,
        error: "This player could not be removed.",
      };
    }

    revalidatePath(`/games/${game.id}/lobby`);

    return { success: true };
  } catch (error) {
    console.error("Participant removal failed:", error);

    return {
      success: false,
      error: "Something went wrong. Please try again.",
    };
  }
}
