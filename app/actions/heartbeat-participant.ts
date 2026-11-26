"use server";

import { createHash } from "node:crypto";
import { cookies } from "next/headers";

import { createAdminClient } from "@/lib/supabase/admin";

type HeartbeatResult = "active" | "expired" | "error";

export async function heartbeatParticipantAction(
  gameId: string,
): Promise<HeartbeatResult> {
  if (!gameId) {
    return "expired";
  }

  try {
    const cookieStore = await cookies();
    const sessionToken = cookieStore.get(`guest_session_${gameId}`)?.value;

    if (!sessionToken) {
      return "expired";
    }

    const sessionTokenHash = createHash("sha256")
      .update(sessionToken)
      .digest("hex");

    const supabase = createAdminClient();

    const { data, error } = await supabase.rpc("heartbeat_participant", {
      p_game_id: gameId,
      p_session_token_hash: sessionTokenHash,
    });

    if (error) {
      console.error("Participant heartbeat failed:", error);
      return "error";
    }

    return data === true ? "active" : "expired";
  } catch (error) {
    console.error("Unable to send participant heartbeat:", error);
    return "error";
  }
}
