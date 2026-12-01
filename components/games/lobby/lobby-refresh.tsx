"use client";

import { useEffect } from "react";
import { useRouter } from "next/navigation";

import { cleanupInactiveParticipantsAction } from "@/app/actions/cleanup-inactive-participants";

type LobbyRefreshProps = {
  gameId: string;
  phase: string;
  status: string;
};

export function LobbyRefresh({ gameId, phase, status }: LobbyRefreshProps) {
  const router = useRouter();

  // Keep the lobby list and game state fresh.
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

  // Detect inactive participants while the game is active.
  useEffect(() => {
    if (status !== "active") {
      return;
    }

    let stopped = false;
    let cleanupInFlight = false;

    async function cleanupInactivePlayers() {
      if (stopped || cleanupInFlight) {
        return;
      }

      cleanupInFlight = true;

      try {
        const result = await cleanupInactiveParticipantsAction(gameId);

        if (!stopped && result.success && result.disconnectedCount > 0) {
          router.refresh();
        }
      } catch (error) {
        console.error("Unable to check inactive players:", error);
      } finally {
        cleanupInFlight = false;
      }
    }

    // Check immediately, then every 30 seconds.
    void cleanupInactivePlayers();

    const interval = window.setInterval(() => {
      void cleanupInactivePlayers();
    }, 30_000);

    return () => {
      stopped = true;
      window.clearInterval(interval);
    };
  }, [gameId, status, router]);

  return null;
}
