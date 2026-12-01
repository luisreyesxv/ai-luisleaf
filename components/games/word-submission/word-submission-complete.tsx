"use client";

import { DrawnCard } from "@/components/drawably/drawn-card";
import { Card } from "@/components/ui/card";

type WordSubmissionCompleteProps = {
  displayName: string;
  submittedCount: number;
};

export function WordSubmissionComplete({
  displayName,
  submittedCount,
}: WordSubmissionCompleteProps) {
  return (
    <Card variant="layered" className="w-full">
      <DrawnCard stroke="black" className="w-full p-6">
        <div className="space-y-5 text-center">
          <div className="mx-auto flex size-16 items-center justify-center rounded-full border-2 border-black bg-[var(--secondary)] text-3xl">
            ✓
          </div>

          <div className="space-y-2">
            <p className="text-sm font-semibold uppercase tracking-wide">
              All done!
            </p>

            <h2 className="text-2xl font-bold">You're ready, {displayName}.</h2>

            <p className="text-sm text-muted-foreground">
              You've submitted all {submittedCount} of your words. Hang tight
              while everyone else finishes.
            </p>
          </div>
        </div>
      </DrawnCard>
    </Card>
  );
}
