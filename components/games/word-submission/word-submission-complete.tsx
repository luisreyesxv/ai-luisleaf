"use client";

import { DrawnButton } from "@/components/drawably/drawn-button";
import { DrawnCard } from "@/components/drawably/drawn-card";
import { Card } from "@/components/ui/card";

type WordSubmissionCompleteProps = {
  displayName: string;
  submittedCount: number;
  nextDisplayName?: string | null;
  onContinue?: () => void;
  teamComplete?: boolean;
};

export function WordSubmissionComplete({
  displayName,
  submittedCount,
  nextDisplayName = null,
  onContinue,
  teamComplete = false,
}: WordSubmissionCompleteProps) {
  const isHandoff = Boolean(nextDisplayName) && !teamComplete;

  return (
    <Card variant="layered" className="w-full">
      <DrawnCard stroke="black" className="w-full p-6">
        <div className="space-y-5 text-center">
          <div className="mx-auto flex size-16 items-center justify-center rounded-full border-2 border-black bg-secondary text-3xl">
            {isHandoff ? "↗" : "✓"}
          </div>

          <div className="space-y-2">
            <p className="text-sm font-semibold uppercase tracking-wide">
              {isHandoff ? "Your turn is complete!" : "All done!"}
            </p>

            <h2 className="text-2xl font-bold">
              {isHandoff
                ? `Nice work, ${displayName}!`
                : teamComplete
                  ? "Your team is ready!"
                  : `You're ready, ${displayName}.`}
            </h2>

            <p className="text-sm text-muted-foreground">
              {isHandoff
                ? `You've submitted all ${submittedCount} of your words. Pass the device to ${nextDisplayName}.`
                : teamComplete
                  ? "Everyone on your team has submitted their words. Hang tight while the other team finishes."
                  : `You've submitted all ${submittedCount} of your words. Hang tight while everyone else finishes.`}
            </p>
          </div>

          {isHandoff && onContinue && (
            <DrawnButton
              variant="solid"
              tone="neutral"
              stroke="black"
              fill="var(--primary)"
              className="w-full"
              onClick={onContinue}
            >
              Next player
            </DrawnButton>
          )}
        </div>
      </DrawnCard>
    </Card>
  );
}
