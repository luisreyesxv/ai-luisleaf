"use client";

import { startTransition, useActionState, useEffect, useState } from "react";
import { submitWordAction } from "@/app/actions/submit-word";
import { DrawnAlert } from "@/components/drawably/drawn-alert";
import { DrawnButton } from "@/components/drawably/drawn-button";
import { WordConfirmationCard } from "@/components/games/word-submission/word-confirmation-card";
import { WordEntryCard } from "@/components/games/word-submission/word-entry-card";
import { WordSubmissionComplete } from "@/components/games/word-submission/word-submission-complete";
import { initialSubmitWordState } from "@/lib/participants/types";
import { WordSubmissionProgress } from "@/components/games/word-submission/word-submission-progress";

type WordSubmissionFlowProps = {
  gameId: string;
  displayName: string;
  requiredCount: number;
  initialSubmittedCount: number;
};

export function WordSubmissionFlow({
  gameId,
  displayName,
  requiredCount,
  initialSubmittedCount,
}: WordSubmissionFlowProps) {
  const [actionState, formAction, isPending] = useActionState(
    submitWordAction,
    initialSubmitWordState,
  );

  const [submittedCount, setSubmittedCount] = useState(initialSubmittedCount);
  const [word, setWord] = useState("");
  const [step, setStep] = useState<"entry" | "confirmation">("entry");
  const [inputError, setInputError] = useState("");

  useEffect(() => {
    if (actionState.status !== "success") {
      return;
    }

    setSubmittedCount(actionState.submittedCount);
    setWord("");
    setInputError("");
    setStep("entry");
  }, [actionState]);

  function handleReviewWord() {
    const trimmedWord = word.trim();

    if (!trimmedWord) {
      setInputError("Enter a word before continuing.");
      return;
    }

    if (trimmedWord.length > 40) {
      setInputError("Keep your word under 40 characters.");
      return;
    }

    setWord(trimmedWord);
    setInputError("");
    setStep("confirmation");
  }

  function handleConfirmWord() {
    const formData = new FormData();

    formData.set("gameId", gameId);
    formData.set("word", word);

    startTransition(() => {
      formAction(formData);
    });
  }

  if (submittedCount >= requiredCount) {
    return (
      <WordSubmissionComplete
        displayName={displayName}
        submittedCount={submittedCount}
      />
    );
  }

  const wordNumber = submittedCount + 1;

  return (
    <div className="space-y-5">
      <WordSubmissionProgress
        submittedCount={submittedCount}
        requiredCount={requiredCount}
      />
      {actionState.status === "error" && (
        <DrawnAlert>{actionState.message}</DrawnAlert>
      )}

      {step === "entry" ? (
        <>
          <WordEntryCard
            word={word}
            onWordChange={(value) => {
              setWord(value);
              setInputError("");
            }}
            error={inputError}
          />

          <DrawnButton
            variant="solid"
            tone="neutral"
            stroke="black"
            fill="var(--primary)"
            className="w-full"
            onClick={handleReviewWord}
          >
            Review word
          </DrawnButton>
        </>
      ) : (
        <WordConfirmationCard
          word={word}
          wordNumber={wordNumber}
          totalWords={requiredCount}
          onEdit={() => setStep("entry")}
          onConfirm={handleConfirmWord}
          isSubmitting={isPending}
        />
      )}
    </div>
  );
}
