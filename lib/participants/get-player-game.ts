import "server-only";

import { createHash } from "node:crypto";
import { cookies } from "next/headers";
import { redirect } from "next/navigation";

import { createAdminClient } from "@/lib/supabase/admin";

export async function getPlayerGame(gameId: string) {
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
    console.error("Failed to verify player session:", participantError);
    throw new Error("Unable to load the player room.");
  }

  if (!participant) {
    redirect("/join");
  }

  const { data: game, error: gameError } = await supabase
    .from("games")
    .select("id, status, phase, mode, settings")
    .eq("id", gameId)
    .maybeSingle();

  if (gameError) {
    console.error("Failed to load player game:", gameError);
    throw new Error("Unable to load the player room.");
  }

  if (!game || game.status !== "active") {
    redirect("/join");
  }

  const { data: submittedWords, error: wordsError } = await supabase
    .from("game_words")
    .select("word, submitted_at")
    .eq("game_id", gameId)
    .eq("participant_id", participant.id)
    .order("submitted_at", { ascending: true });

  if (wordsError) {
    console.error("Failed to load submitted words:", wordsError);
    throw new Error("Unable to load your submitted words.");
  }

  const configuredWordCount =
    typeof game.settings === "object" &&
    game.settings !== null &&
    !Array.isArray(game.settings) &&
    "words_per_player" in game.settings
      ? Number(game.settings.words_per_player)
      : 3;

  const requiredCount =
    Number.isInteger(configuredWordCount) &&
    configuredWordCount >= 1 &&
    configuredWordCount <= 4
      ? configuredWordCount
      : 3;

  let hotSeatSubmission: {
    currentMemberId: string | null;
    currentMemberName: string | null;
    submittedCount: number;
    requiredCount: number;
    teamComplete: boolean;
  } | null = null;

  if (game.mode === "hot_seat") {
    const { data: device, error: deviceError } = await supabase
      .from("hot_seat_team_devices")
      .select("team_id")
      .eq("game_id", gameId)
      .eq("participant_id", participant.id)
      .maybeSingle();

    if (deviceError) {
      console.error("Failed to load Hot Seat device:", deviceError);
      throw new Error("Unable to load the team device.");
    }

    if (!device) {
      redirect("/join");
    }

    const { data: members, error: membersError } = await supabase
      .from("hot_seat_team_members")
      .select("id, display_name, sort_order, created_at")
      .eq("game_id", gameId)
      .eq("team_id", device.team_id)
      .order("sort_order", { ascending: true })
      .order("created_at", { ascending: true });

    if (membersError) {
      console.error("Failed to load Hot Seat roster:", membersError);
      throw new Error("Unable to load the team roster.");
    }

    const roster = members ?? [];
    const memberIds = roster.map((member) => member.id);

    const { data: memberWords, error: memberWordsError } =
      memberIds.length > 0
        ? await supabase
            .from("game_words")
            .select("hot_seat_team_member_id")
            .eq("game_id", gameId)
            .in("hot_seat_team_member_id", memberIds)
        : { data: [], error: null };

    if (memberWordsError) {
      console.error("Failed to load Hot Seat submissions:", memberWordsError);
      throw new Error("Unable to load team submissions.");
    }

    const counts = new Map<string, number>();

    for (const submittedWord of memberWords ?? []) {
      const memberId = submittedWord.hot_seat_team_member_id;

      if (memberId) {
        counts.set(memberId, (counts.get(memberId) ?? 0) + 1);
      }
    }

    const currentMember = roster.find(
      (member) => (counts.get(member.id) ?? 0) < requiredCount,
    );

    hotSeatSubmission = {
      currentMemberId: currentMember?.id ?? null,
      currentMemberName: currentMember?.display_name ?? null,
      submittedCount: currentMember
        ? (counts.get(currentMember.id) ?? 0)
        : requiredCount,
      requiredCount,
      teamComplete: !currentMember,
    };
  }

  return {
    participant,
    game,
    submittedWords: submittedWords ?? [],
    hotSeatSubmission,
  };
}
