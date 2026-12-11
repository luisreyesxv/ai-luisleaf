"use client";

import { useEffect, useState } from "react";

type TurnCountdownProps = {
  deadline: string | null;
  label: string;
  compact?: boolean;
};

export function TurnCountdown({
  deadline,
  label,
  compact = false,
}: TurnCountdownProps) {
  const [secondsRemaining, setSecondsRemaining] = useState<number | null>(null);

  const deadlineTimestamp = deadline === null ? null : Date.parse(deadline);

  useEffect(() => {
    if (deadlineTimestamp === null || !Number.isFinite(deadlineTimestamp)) {
      return;
    }

    const targetTime = deadlineTimestamp;

    function updateCountdown() {
      const remaining = Math.max(
        0,
        Math.ceil((targetTime - Date.now()) / 1000),
      );

      setSecondsRemaining(remaining);
    }

    updateCountdown();

    const interval = window.setInterval(updateCountdown, 250);

    return () => window.clearInterval(interval);
  }, [deadlineTimestamp]);

  const minutes =
    secondsRemaining === null ? "--" : Math.floor(secondsRemaining / 60);

  const seconds =
    secondsRemaining === null
      ? "--"
      : String(secondsRemaining % 60).padStart(2, "0");

  return (
    <div className={compact ? "text-center" : "text-center"}>
      {label && (
        <p
          className={
            compact
              ? "text-[9px] font-bold uppercase tracking-wide text-[#746E63]"
              : "text-sm font-semibold uppercase tracking-wider text-[#746E63]"
          }
        >
          {label}
        </p>
      )}

      <p
        aria-live="off"
        className={
          compact
            ? "font-mono text-xl leading-none font-black tabular-nums text-[#25221E]"
            : "font-mono text-5xl font-bold tabular-nums text-[#25221E]"
        }
      >
        {minutes}:{seconds}
      </p>
    </div>
  );
}
