"use client";

import { useEffect } from "react";
import { useRouter } from "next/navigation";

import { heartbeatParticipantAction } from "@/app/actions/heartbeat-participant";
import { processGameProgressionAction } from "@/app/actions/process-game-progression";

type PlayerLobbyRefreshProps = {
  gameId: string;
  phase: string;
};

export function PlayerLobbyRefresh({ gameId, phase }: PlayerLobbyRefreshProps) {
  const router = useRouter();

  useEffect(() => {
    const refreshablePhases = [
      "lobby",
      "word_submission",
      "ready",
      "in_progress",
      "round_break",
    ];

    if (!refreshablePhases.includes(phase)) {
      return;
    }

    const interval = window.setInterval(() => {
      router.refresh();
    }, 2500);

    return () => {
      window.clearInterval(interval);
    };
  }, [phase, router]);

  useEffect(() => {
    if (!["in_progress", "round_break"].includes(phase)) {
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
  }, [gameId, phase, router]);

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
