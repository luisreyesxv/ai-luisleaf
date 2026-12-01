"use client";

import { DrawnButton } from "@/components/drawably/drawn-button";
import { DrawnCard } from "@/components/drawably/drawn-card";
import { DrawnHighlight } from "@/components/drawably/drawn-highlight";
import { Card } from "@/components/ui/card";

type WordConfirmationCardProps = {
  word: string;
  wordNumber: number;
  totalWords: number;
  onConfirm: () => void;
  onEdit: () => void;
  isSubmitting?: boolean;
};

export function WordConfirmationCard({
  word,
  wordNumber,
  totalWords,
  onConfirm,
  onEdit,
  isSubmitting = false,
}: WordConfirmationCardProps) {
  return (
    <Card variant="layered" className="w-full">
      <DrawnCard stroke="black" className="w-full p-5">
        <div className="space-y-6 text-center">
          <div className="space-y-2">
            <p className="text-sm font-semibold uppercase tracking-wide">
              Word {wordNumber} of {totalWords}
            </p>

            <h2 className="text-2xl font-bold">Ready to submit?</h2>

            <p className="text-sm text-muted-foreground">
              Make sure this is the word you want to use.
            </p>
          </div>

          <DrawnCard className="rounded-lg  bg-white/70 px-4 py-8">
            <DrawnHighlight fill="var(--primary)">
              <p className="break-words text-3xl font-bold p-4 capitalize">
                {word}
              </p>
            </DrawnHighlight>
          </DrawnCard>

          <div className="flex flex-col gap-3 sm:flex-row">
            <DrawnButton
              variant="outline"
              stroke="black"
              paper="white"
              className="w-full"
              onClick={onEdit}
              disabled={isSubmitting}
            >
              Edit word
            </DrawnButton>

            <DrawnButton
              variant="solid"
              tone="neutral"
              stroke="black"
              fill="var(--primary)"
              className="w-full"
              onClick={onConfirm}
              disabled={isSubmitting}
            >
              {isSubmitting ? "Submitting..." : "Confirm word"}
            </DrawnButton>
          </div>
        </div>
      </DrawnCard>
    </Card>
  );
}
