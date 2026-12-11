"use server";

import { redirect } from "next/navigation";
import { z } from "zod";

import {
  getGameCreationErrorMessage,
  getGameEndErrorMessage,
  getGameStartErrorMessage,
} from "@/lib/games/errors";
import type {
  CreateGameActionState,
  EndGameActionState,
  StartGameActionState,
} from "@/lib/games/types";
import { createClient } from "@/lib/supabase/server";
import { createGameSchema } from "@/lib/validations/game";

export async function createGameAction(
  _previousState: CreateGameActionState,
  formData: FormData,
): Promise<CreateGameActionState> {
  const parsed = createGameSchema.safeParse({
    creationRequestId: formData.get("creationRequestId"),
    mode: formData.get("mode"),
    turnDurationSeconds: formData.get("turnDurationSeconds"),
    wordsPerPlayer: formData.get("wordsPerPlayer"),
  });

  if (!parsed.success) {
    return {
      status: "error",
      message: "Please review your game settings and try again.",
    };
  }

  const supabase = await createClient();

  const {
    data: { user },
    error: authError,
  } = await supabase.auth.getUser();

  if (authError || !user) {
    return {
      status: "error",
      message: "Please sign in before creating a game.",
    };
  }

  const { data, error } = await supabase.rpc("create_game", {
    p_creation_request_id: parsed.data.creationRequestId,
    p_mode: parsed.data.mode,
    p_turn_duration_seconds: parsed.data.turnDurationSeconds,
    p_words_per_player: parsed.data.wordsPerPlayer,
  });

  if (error) {
    return {
      status: "error",
      message: getGameCreationErrorMessage(error),
    };
  }

  const game = data?.[0];

  if (!game?.game_id || !game.join_code) {
    return {
      status: "error",
      message: "The game could not be created. Please try again.",
    };
  }

  redirect(`/games/${game.game_id}/lobby`);
}

export async function startGameAction(
  _previousState: StartGameActionState,
  formData: FormData,
): Promise<StartGameActionState> {
  const parsed = z.string().uuid().safeParse(formData.get("gameId"));

  if (!parsed.success) {
    return {
      status: "error",
      message: "Invalid game. Please refresh and try again.",
    };
  }

  const gameId = parsed.data;
  const supabase = await createClient();

  const {
    data: { user },
    error: authError,
  } = await supabase.auth.getUser();

  if (authError || !user) {
    return {
      status: "error",
      message: "Please sign in before starting your game.",
    };
  }

  const { error } = await supabase.rpc("start_game", {
    p_game_id: gameId,
  });

  if (error) {
    console.error("[startGameAction] Database error:", error);

    return {
      status: "error",
      message: getGameStartErrorMessage(error),
    };
  }

  redirect(`/games/${gameId}/lobby`);
}

export async function endGameAction(
  _previousState: EndGameActionState,
  formData: FormData,
): Promise<EndGameActionState> {
  const parsed = z.string().uuid().safeParse(formData.get("gameId"));

  if (!parsed.success) {
    return {
      status: "error",
      message: "Invalid game. Please refresh and try again.",
    };
  }

  const gameId = parsed.data;
  const supabase = await createClient();

  const {
    data: { user },
    error: authError,
  } = await supabase.auth.getUser();

  if (authError || !user) {
    return {
      status: "error",
      message: "Please sign in before ending your game.",
    };
  }

  const { error } = await supabase.rpc("end_game", {
    p_game_id: gameId,
  });

  if (error) {
    return {
      status: "error",
      message: getGameEndErrorMessage(error),
    };
  }

  redirect("/dashboard");
}
