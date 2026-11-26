"use client";

import { useEffect } from "react";
import { useRouter } from "next/navigation";

import { heartbeatParticipantAction } from "@/app/actions/heartbeat-participant";

type PlayerLobbyRefreshProps = {
  gameId: string;
  phase: string;
};

export function PlayerLobbyRefresh({ gameId, phase }: PlayerLobbyRefreshProps) {
  const router = useRouter();

  // Keep the existing page refresh behavior.
  useEffect(() => {
    if (phase !== "lobby" && phase !== "word_submission") {
      return;
    }

    const interval = window.setInterval(() => {
      router.refresh();
    }, 2500);

    return () => {
      window.clearInterval(interval);
    };
  }, [phase, router]);

  // Keep the participant session active while the player is using the page.
  useEffect(() => {
    let heartbeatInFlight = false;
    let stopped = false;

    async function sendHeartbeat() {
      if (
        stopped ||
        document.visibilityState !== "visible" ||
        heartbeatInFlight
      ) {
        return;
      }

      heartbeatInFlight = true;

      try {
        const result = await heartbeatParticipantAction(gameId);

        if (stopped) {
          return;
        }

        if (result === "expired") {
          router.replace("/join");
        }
      } catch (error) {
        // A temporary request failure must not invalidate the player's session.
        console.error("Unable to send participant heartbeat:", error);
      } finally {
        heartbeatInFlight = false;
      }
    }

    function handleVisibilityChange() {
      if (document.visibilityState === "visible") {
        void sendHeartbeat();
      }
    }

    // Send immediately when the component becomes active.
    void sendHeartbeat();

    const interval = window.setInterval(() => {
      void sendHeartbeat();
    }, 30_000);

    document.addEventListener("visibilitychange", handleVisibilityChange);

    return () => {
      stopped = true;
      window.clearInterval(interval);
      document.removeEventListener("visibilitychange", handleVisibilityChange);
    };
  }, [gameId, router]);

  return null;
}
