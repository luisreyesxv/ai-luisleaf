"use client";

import { startTransition, useActionState, useEffect, useState } from "react";

import { submitWordAction } from "@/app/actions/submit-word";
import { DrawnAlert } from "@/components/drawably/drawn-alert";
import { DrawnButton } from "@/components/drawably/drawn-button";
import { WordConfirmationCard } from "@/components/games/word-submission/word-confirmation-card";
import { WordEntryCard } from "@/components/games/word-submission/word-entry-card";
import { WordSubmissionComplete } from "@/components/games/word-submission/word-submission-complete";
import { WordSubmissionProgress } from "@/components/games/word-submission/word-submission-progress";
import { initialSubmitWordState } from "@/lib/participants/types";

type WordSubmissionFlowProps = {
  gameId: string;
  displayName: string;
  requiredCount: number;
  initialSubmittedCount: number;
  isHotSeat: boolean;
  initialTeamComplete: boolean;
};

export function WordSubmissionFlow({
  gameId,
  displayName: initialDisplayName,
  requiredCount,
  initialSubmittedCount,
  isHotSeat,
  initialTeamComplete,
}: WordSubmissionFlowProps) {
  const [actionState, formAction, isPending] = useActionState(
    submitWordAction,
    initialSubmitWordState,
  );

  const [displayName, setDisplayName] = useState(initialDisplayName);
  const [submittedCount, setSubmittedCount] = useState(initialSubmittedCount);
  const [word, setWord] = useState("");
  const [step, setStep] = useState<"entry" | "confirmation">("entry");
  const [inputError, setInputError] = useState("");
  const [showHandoff, setShowHandoff] = useState(false);
  const [teamComplete, setTeamComplete] = useState(initialTeamComplete);

  useEffect(() => {
    if (actionState.status !== "success") {
      return;
    }

    startTransition(() => {
      setSubmittedCount(actionState.submittedCount);
      setWord("");
      setInputError("");
      setStep("entry");

      if (isHotSeat) {
        if (actionState.memberComplete && !actionState.teamComplete) {
          setShowHandoff(true);
        } else {
          setShowHandoff(false);
          setDisplayName(
            actionState.nextDisplayName ?? actionState.submittedDisplayName,
          );
        }

        setTeamComplete(actionState.teamComplete);
      } else {
        setTeamComplete(actionState.teamComplete);
      }
    });
  }, [actionState, isHotSeat]);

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

  function handleNextPlayer() {
    if (actionState.status !== "success" || !actionState.nextDisplayName) {
      return;
    }

    setDisplayName(actionState.nextDisplayName);
    setSubmittedCount(actionState.submittedCount);
    setShowHandoff(false);
  }

  if (teamComplete) {
    return (
      <WordSubmissionComplete
        displayName={displayName}
        submittedCount={requiredCount}
        teamComplete={isHotSeat}
      />
    );
  }

  if (showHandoff && actionState.status === "success") {
    return (
      <WordSubmissionComplete
        displayName={actionState.submittedDisplayName}
        submittedCount={requiredCount}
        nextDisplayName={actionState.nextDisplayName}
        onContinue={handleNextPlayer}
      />
    );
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
      {isHotSeat && (
        <div className="rounded-xl border-2 border-black bg-white px-4 py-3 text-center">
          <p className="text-xs font-semibold uppercase tracking-wide text-muted-foreground">
            Up next
          </p>
          <p className="text-xl font-bold">{displayName}</p>
        </div>
      )}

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
