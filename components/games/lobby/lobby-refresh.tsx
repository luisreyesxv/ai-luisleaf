"use client";

import { useEffect } from "react";
import { useRouter } from "next/navigation";

import { cleanupInactiveParticipantsAction } from "@/app/actions/cleanup-inactive-participants";
import { processGameProgressionAction } from "@/app/actions/process-game-progression";

type LobbyRefreshProps = {
  gameId: string;
  phase: string;
  status: string;
};

export function LobbyRefresh({ gameId, phase, status }: LobbyRefreshProps) {
  const router = useRouter();

  // Keep the shared game screen synchronized while the game is active.
  useEffect(() => {
    if (status !== "active") {
      return;
    }

    const interval = window.setInterval(() => {
      router.refresh();
    }, 2500);

    return () => {
      window.clearInterval(interval);
    };
  }, [status, router]);

  // Process expired turns and round breaks.
  useEffect(() => {
    if (
      status !== "active" ||
      !["in_progress", "round_break"].includes(phase)
    ) {
      return;
    }

    let stopped = false;
    let progressionInFlight = false;

    async function processProgression() {
      if (stopped || progressionInFlight) {
        return;
      }

      progressionInFlight = true;

      try {
        const advanced = await processGameProgressionAction(gameId);

        if (!stopped && advanced) {
          router.refresh();
        }
      } catch (error) {
        console.error("Unable to process game progression:", error);
      } finally {
        progressionInFlight = false;
      }
    }

    void processProgression();

    const interval = window.setInterval(() => {
      void processProgression();
    }, 2500);

    return () => {
      stopped = true;
      window.clearInterval(interval);
    };
  }, [gameId, phase, status, router]);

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
