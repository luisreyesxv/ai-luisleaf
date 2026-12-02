"use server";

import { revalidatePath } from "next/cache";
import { z } from "zod";

import { createAdminClient } from "@/lib/supabase/admin";
import { getHostGame } from "@/lib/games/get-host-game";

const rosterActionSchema = z.object({
  gameId: z.string().uuid(),
  teamId: z.string().uuid(),
  action: z.enum(["add", "rename", "remove", "move_up", "move_down"]),
  memberId: z.string().uuid().nullable().optional(),
  displayName: z.string().max(100).nullable().optional(),
});

export type HotSeatRosterAction =
  | "add"
  | "rename"
  | "remove"
  | "move_up"
  | "move_down";

type RosterActionResult = {
  success: boolean;
  error?: string;
};

function getRosterErrorMessage(message: string): string {
  if (message.includes("ROSTER_EDITING_CLOSED")) {
    return "Team rosters can only be edited while the game is in the lobby.";
  }

  if (message.includes("INVALID_TEAM")) {
    return "That team does not belong to this game.";
  }

  if (message.includes("INVALID_MEMBER_NAME")) {
    return "Names must contain between 1 and 16 characters.";
  }

  if (message.includes("MEMBER_NOT_FOUND")) {
    return "That roster member could not be found. Refresh and try again.";
  }

  return "Unable to update the team roster. Please try again.";
}

export async function manageHotSeatRosterAction(input: {
  gameId: string;
  teamId: string;
  action: HotSeatRosterAction;
  memberId?: string;
  displayName?: string;
}): Promise<RosterActionResult> {
  const parsed = rosterActionSchema.safeParse(input);

  if (!parsed.success) {
    return {
      success: false,
      error: "Invalid roster update. Please try again.",
    };
  }

  try {
    const game = await getHostGame(parsed.data.gameId);

    if (game.mode !== "hot_seat" || game.phase !== "lobby") {
      return {
        success: false,
        error: "Team rosters can only be edited before the game starts.",
      };
    }

    const supabase = createAdminClient();

    const { data, error } = await supabase.rpc("manage_hot_seat_roster", {
      p_game_id: game.id,
      p_team_id: parsed.data.teamId,
      p_action: parsed.data.action,
      p_member_id: parsed.data.memberId ?? null,
      p_display_name: parsed.data.displayName ?? null,
    });

    if (error) {
      console.error("Failed to update Hot Seat roster:", error);

      return {
        success: false,
        error: getRosterErrorMessage(error.message),
      };
    }

    if (data !== true) {
      return {
        success: false,
        error: "The roster could not be updated.",
      };
    }

    revalidatePath(`/games/${game.id}/lobby`);

    return { success: true };
  } catch (error) {
    console.error("Hot Seat roster update failed:", error);

    return {
      success: false,
      error: "Something went wrong. Please try again.",
    };
  }
}
