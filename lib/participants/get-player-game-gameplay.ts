import "server-only";

import { createHash } from "node:crypto";
import { cookies } from "next/headers";
import { redirect } from "next/navigation";

import { createAdminClient } from "@/lib/supabase/admin";

export async function getPlayerGameGameplay(gameId: string) {
  const cookieStore = await cookies();
  const sessionToken = cookieStore.get(`guest_session_${gameId}`)?.value;

  if (!sessionToken) {
    redirect("/join");
  }

  const sessionTokenHash = createHash("sha256")
    .update(sessionToken)
    .digest("hex");

  const supabase = createAdminClient();

  const { data: participant, error: participantError } = await supabase
    .from("participants")
    .select("id, display_name")
    .eq("game_id", gameId)
    .eq("session_token_hash", sessionTokenHash)
    .is("removed_at", null)
    .maybeSingle();

  if (participantError) {
    console.error("Failed to verify gameplay player:", participantError);
    throw new Error("Unable to load gameplay.");
  }

  if (!participant) {
    redirect("/join");
  }

  const { data: game, error: gameError } = await supabase
    .from("games")
    .select(
      "id, status, phase, mode, current_round, current_team_id, current_participant_id, current_turn_id, turn_deadline, round_break_deadline",
    )
    .eq("id", gameId)
    .maybeSingle();

  if (gameError) {
    console.error("Failed to load player gameplay:", gameError);
    throw new Error("Unable to load gameplay.");
  }

  if (!game || game.status !== "active") {
    redirect("/join");
  }

  let isActivePlayer = false;
  let activePlayerName: string | null = null;

  if (game.phase === "ready" && game.current_round && game.current_team_id) {
    const { data: roundPlayer, error: playerError } = await supabase
      .from("game_round_players")
      .select("participant_id, hot_seat_team_member_id, team_id")
      .eq("game_id", gameId)
      .eq("round_number", game.current_round)
      .eq("team_id", game.current_team_id)
      .eq("position", 1)
      .maybeSingle();

    if (playerError) {
      console.error("Failed to load starting player:", playerError);
      throw new Error("Unable to load the starting player.");
    }

    if (roundPlayer && roundPlayer.team_id === game.current_team_id) {
      if (game.mode === "six_v_six") {
        isActivePlayer = roundPlayer.participant_id === participant.id;

        if (isActivePlayer) {
          activePlayerName = participant.display_name;
        }
      } else if (
        game.mode === "hot_seat" &&
        roundPlayer.hot_seat_team_member_id
      ) {
        const { data: device, error: deviceError } = await supabase
          .from("hot_seat_team_devices")
          .select("team_id")
          .eq("game_id", gameId)
          .eq("participant_id", participant.id)
          .maybeSingle();

        if (deviceError) {
          console.error("Failed to verify Hot Seat device:", deviceError);
          throw new Error("Unable to verify the team device.");
        }

        isActivePlayer = device?.team_id === game.current_team_id;

        if (isActivePlayer) {
          const { data: member, error: memberError } = await supabase
            .from("hot_seat_team_members")
            .select("display_name")
            .eq("id", roundPlayer.hot_seat_team_member_id)
            .eq("game_id", gameId)
            .eq("team_id", game.current_team_id)
            .maybeSingle();

          if (memberError) {
            console.error(
              "Failed to load starting Hot Seat player:",
              memberError,
            );
            throw new Error("Unable to load the starting player.");
          }

          activePlayerName = member?.display_name ?? null;

          if (!member) {
            isActivePlayer = false;
          }
        }
      }
    }
  } else if (
    game.phase === "in_progress" &&
    game.current_round &&
    game.current_turn_id &&
    game.current_team_id
  ) {
    const { data: turn, error: turnError } = await supabase
      .from("game_turns")
      .select("id, round_player_id, team_id")
      .eq("id", game.current_turn_id)
      .eq("game_id", gameId)
      .is("ended_at", null)
      .maybeSingle();

    if (turnError) {
      console.error("Failed to load active turn:", turnError);
      throw new Error("Unable to load the active turn.");
    }

    if (turn && turn.team_id === game.current_team_id) {
      const { data: roundPlayer, error: playerError } = await supabase
        .from("game_round_players")
        .select("team_id, participant_id, hot_seat_team_member_id")
        .eq("id", turn.round_player_id)
        .eq("game_id", gameId)
        .eq("round_number", game.current_round)
        .maybeSingle();

      if (playerError) {
        console.error("Failed to load active round player:", playerError);
        throw new Error("Unable to load the active player.");
      }

      if (roundPlayer && roundPlayer.team_id === game.current_team_id) {
        if (game.mode === "six_v_six") {
          isActivePlayer = roundPlayer.participant_id === participant.id;

          if (isActivePlayer) {
            activePlayerName = participant.display_name;
          }
        } else if (
          game.mode === "hot_seat" &&
          roundPlayer.hot_seat_team_member_id
        ) {
          const { data: device, error: deviceError } = await supabase
            .from("hot_seat_team_devices")
            .select("team_id")
            .eq("game_id", gameId)
            .eq("participant_id", participant.id)
            .maybeSingle();

          if (deviceError) {
            console.error("Failed to verify the team device:", deviceError);
            throw new Error("Unable to verify the team device.");
          }

          isActivePlayer = device?.team_id === game.current_team_id;

          if (isActivePlayer) {
            const { data: member, error: memberError } = await supabase
              .from("hot_seat_team_members")
              .select("display_name")
              .eq("id", roundPlayer.hot_seat_team_member_id)
              .eq("game_id", gameId)
              .eq("team_id", game.current_team_id)
              .maybeSingle();

            if (memberError) {
              console.error("Failed to load Hot Seat player:", memberError);
              throw new Error("Unable to load the active player.");
            }

            if (member) {
              activePlayerName = member.display_name;
            } else {
              isActivePlayer = false;
            }
          }
        }
      }
    }
  }

  let currentWord: string | null = null;

  // Never load the secret word during the ready screen.
  if (isActivePlayer && game.phase === "in_progress") {
    const { data: currentRoundWord, error: currentWordError } = await supabase
      .from("game_round_words")
      .select("word_id")
      .eq("game_id", gameId)
      .eq("round_number", game.current_round!)
      .eq("status", "current")
      .maybeSingle();

    if (currentWordError) {
      console.error("Failed to load current word:", currentWordError);
      throw new Error("Unable to load the current word.");
    }

    if (currentRoundWord) {
      const { data: word, error: wordError } = await supabase
        .from("game_words")
        .select("word")
        .eq("id", currentRoundWord.word_id)
        .eq("game_id", gameId)
        .maybeSingle();

      if (wordError) {
        console.error("Failed to load current word:", wordError);
        throw new Error("Unable to load the current word.");
      }

      currentWord = word?.word ?? null;
    }
  }

  return {
    participant,
    game,
    isActivePlayer,
    activePlayerName,
    currentWord,
  };
}
