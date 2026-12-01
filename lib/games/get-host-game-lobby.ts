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
    .select("id, display_name, joined_at, disconnected_at")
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

  return {
    game,
    requiredWordCount,
    participants: (participants ?? []).map((participant) => ({
      ...participant,
      submittedCount: submittedCounts.get(participant.id) ?? 0,
    })),
  };
}
