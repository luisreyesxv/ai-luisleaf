"use server";

import { revalidatePath } from "next/cache";

import { createAdminClient } from "@/lib/supabase/admin";
import { getHostGame } from "@/lib/games/get-host-game";

type CleanupResult = {
  success: boolean;
  disconnectedCount: number;
  error?: string;
};

export async function cleanupInactiveParticipantsAction(
  gameId: string,
): Promise<CleanupResult> {
  if (!gameId) {
    return {
      success: false,
      disconnectedCount: 0,
      error: "Missing game ID.",
    };
  }

  // Keep this outside the try/catch so Next.js redirects and notFound()
  // from the ownership check are not swallowed.
  const game = await getHostGame(gameId);

  try {
    const supabase = createAdminClient();

    const { data, error } = await supabase.rpc("remove_inactive_participants", {
      p_game_id: game.id,
    });

    if (error) {
      console.error("Inactive participant cleanup failed:", error);

      return {
        success: false,
        disconnectedCount: 0,
        error: "Unable to check inactive players.",
      };
    }

    const disconnectedCount = typeof data === "number" ? data : 0;

    if (disconnectedCount > 0) {
      revalidatePath(`/games/${game.id}/lobby`);
    }

    return {
      success: true,
      disconnectedCount,
    };
  } catch (error) {
    console.error("Inactive participant cleanup failed:", error);

    return {
      success: false,
      disconnectedCount: 0,
      error: "Unable to check inactive players.",
    };
  }
}
