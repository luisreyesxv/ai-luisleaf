"use server";

import { revalidatePath } from "next/cache";
import { z } from "zod";

import { getHostGame } from "@/lib/games/get-host-game";
import { createClient } from "@/lib/supabase/server";

const teamActionSchema = z.object({
  gameId: z.string().uuid(),
  action: z.enum(["randomize", "assign"]),
  participantId: z.string().uuid().nullable().optional(),
  teamId: z.string().uuid().nullable().optional(),
});

export type SixVSixTeamAction = "randomize" | "assign";

type TeamActionResult = {
  success: boolean;
  error?: string;
};

function getTeamErrorMessage(message: string): string {
  if (message.includes("TEAM_EDITING_CLOSED")) {
    return "Teams can only be changed while the game is in the lobby.";
  }

  if (message.includes("TEAM_CAPACITY_EXCEEDED")) {
    return "There are more than 12 players. Remove some players before assigning teams.";
  }

  if (message.includes("TEAM_SIZE_EXCEEDED")) {
    return "Each team can have a maximum of six players.";
  }

  if (message.includes("INVALID_TEAM")) {
    return "That team does not belong to this game.";
  }

  if (message.includes("PARTICIPANT_NOT_FOUND")) {
    return "That player is no longer in the room. Refresh and try again.";
  }

  if (message.includes("TEAMS_NOT_CONFIGURED")) {
    return "The two game teams could not be found. Please refresh the room.";
  }

  if (message.includes("INVALID_GAME_MODE")) {
    return "Team assignment is only available in Six vs Six games.";
  }

  if (message.includes("INVALID_ASSIGNMENT")) {
    return "Choose a player and a team, then try again.";
  }

  return "Unable to update the teams. Please try again.";
}

export async function manageSixVSixTeamsAction(input: {
  gameId: string;
  action: SixVSixTeamAction;
  participantId?: string;
  teamId?: string;
}): Promise<TeamActionResult> {
  const parsed = teamActionSchema.safeParse(input);

  if (!parsed.success) {
    return {
      success: false,
      error: "Invalid team update. Please try again.",
    };
  }

  const game = await getHostGame(parsed.data.gameId);

  if (game.mode !== "six_v_six" || game.phase !== "lobby") {
    return {
      success: false,
      error: "Teams can only be changed before the game starts.",
    };
  }

  try {
    const supabase = await createClient();

    const {
      data: { user },
      error: authError,
    } = await supabase.auth.getUser();

    if (authError || !user) {
      return {
        success: false,
        error: "Please sign in again before changing teams.",
      };
    }

    const { data, error } = await supabase.rpc("manage_six_v_six_teams", {
      p_game_id: game.id,
      p_action: parsed.data.action,
      p_participant_id: parsed.data.participantId ?? null,
      p_team_id: parsed.data.teamId ?? null,
    });

    if (error) {
      console.error("Failed to update Six vs Six teams:", error);

      return {
        success: false,
        error: getTeamErrorMessage(error.message),
      };
    }

    if (data !== true) {
      return {
        success: false,
        error: "The team assignment could not be saved.",
      };
    }

    revalidatePath(`/games/${game.id}/lobby`);

    return { success: true };
  } catch (error) {
    console.error("Six vs Six team update failed:", error);

    return {
      success: false,
      error: "Something went wrong. Please try again.",
    };
  }
}
