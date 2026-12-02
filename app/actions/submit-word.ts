"use server";

import { revalidatePath } from "next/cache";

import { getGuestParticipant } from "@/lib/participants/get-guest-participants";
import type { SubmitWordActionState } from "@/lib/participants/types";
import { createAdminClient } from "@/lib/supabase/admin";
import { submitWordSchema } from "@/lib/validations/word";

function getSubmitWordErrorMessage(error: string): string {
  switch (error) {
    case "INVALID_INPUT":
    case "INVALID_WORD":
      return "Please enter a valid word.";

    case "DUPLICATE_WORD":
      return "That word has already been used. Try another one.";

    case "SUBMISSION_LIMIT_REACHED":
      return "You've already submitted all your words.";

    case "CONFLICT":
      return "Word submissions are no longer open.";

    case "UNAUTHORIZED":
      return "Your player session could not be verified. Please rejoin the game.";

    default:
      return "Unable to submit your word. Please try again.";
  }
}

export async function submitWordAction(
  _previousState: SubmitWordActionState,
  formData: FormData,
): Promise<SubmitWordActionState> {
  const parsed = submitWordSchema.safeParse({
    gameId: formData.get("gameId"),
    word: formData.get("word"),
  });

  if (!parsed.success) {
    return {
      status: "error",
      message:
        parsed.error.issues[0]?.message ??
        "Please check your word and try again.",
    };
  }

  const { gameId, word } = parsed.data;

  try {
    const participant = await getGuestParticipant(gameId);

    if (!participant) {
      return {
        status: "error",
        message:
          "Your player session could not be verified. Please rejoin the game.",
      };
    }

    const supabase = createAdminClient();

    const { data, error } = await supabase.rpc("submit_word", {
      p_game_id: gameId,
      p_participant_id: participant.id,
      p_word: word,
    });

    if (error) {
      console.error("Failed to submit word:", error);

      return {
        status: "error",
        message: getSubmitWordErrorMessage(error.message),
      };
    }

    const result = data?.[0];

    if (!result) {
      return {
        status: "error",
        message: "Unable to confirm your submission. Please try again.",
      };
    }

    const isHotSeat = result.game_mode === "hot_seat";

    // In Hot Seat, progress switches to the next roster member
    // after the current member finishes their required words.
    const submittedCount = isHotSeat
      ? result.member_complete
        ? result.next_display_name
          ? (result.next_submitted_count ?? 0)
          : result.required_count
        : result.submitted_count
      : result.submitted_count;

    revalidatePath(`/play/${gameId}/lobby`);
    revalidatePath(`/play/${gameId}/word-submission`);

    return {
      status: "success",
      submittedCount,
      requiredCount: result.required_count,
      phase: result.phase,
      submittedDisplayName: result.submitted_display_name,
      nextDisplayName: result.next_display_name,
      memberComplete: result.member_complete,
      teamComplete: isHotSeat ? result.team_complete : result.member_complete,
    };
  } catch (error) {
    console.error("Unexpected word submission error:", error);

    return {
      status: "error",
      message: "Something went wrong. Please try again.",
    };
  }
}
