"use client";

import { DrawnCard } from "@/components/drawably/drawn-card";
import { DrawnFormField } from "@/components/drawably/drawn-form-field";
import { DrawnInput } from "@/components/drawably/drawn-input";
import { Card } from "@/components/ui/card";

type WordEntryCardProps = {
  word: string;
  onWordChange: (value: string) => void;
  error?: string;
};

export function WordEntryCard({
  word,
  onWordChange,
  error,
}: WordEntryCardProps) {
  return (
    <Card variant="layered" className="w-full">
      <DrawnCard stroke="black" className="w-full p-5">
        <DrawnFormField
          label="Your word"
          htmlFor="word-entry"
          required
          error={error}
          description="Keep it under 40 characters."
        >
          <DrawnInput
            id="word-entry"
            name="word"
            value={word}
            onChange={(event) => onWordChange(event.target.value)}
            placeholder="Type your word..."
            maxLength={40}
            autoComplete="off"
            aria-invalid={Boolean(error)}
            aria-describedby={error ? "word-entry-message" : undefined}
            className="text-lg"
          />
        </DrawnFormField>
      </DrawnCard>
    </Card>
  );
}
