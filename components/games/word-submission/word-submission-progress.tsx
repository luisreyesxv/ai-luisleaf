type WordSubmissionProgressProps = {
  submittedCount: number;
  requiredCount: number;
};

export function WordSubmissionProgress({
  submittedCount,
  requiredCount,
}: WordSubmissionProgressProps) {
  return (
    <div
      className="flex items-center justify-center gap-2"
      aria-label={`${submittedCount} of ${requiredCount} words completed`}
    >
      {Array.from({ length: requiredCount }, (_, index) => {
        const isComplete = index < submittedCount;
        const isCurrent = index === submittedCount;

        return (
          <div
            key={index}
            className={[
              "flex size-8 shrink-0 items-center justify-center rounded-full",
              "border-2 transition-all duration-300",
              isComplete
                ? "border-black bg-[var(--secondary)]"
                : isCurrent
                  ? "border-black bg-white font-black"
                  : "border-black/15 bg-black/5 text-black/40",
            ].join(" ")}
            aria-label={
              isComplete
                ? `Word ${index + 1} completed`
                : isCurrent
                  ? `Word ${index + 1} current`
                  : `Word ${index + 1} upcoming`
            }
          >
            {isComplete ? (
              <svg
                viewBox="0 0 24 24"
                fill="none"
                stroke="currentColor"
                strokeWidth="3"
                strokeLinecap="round"
                strokeLinejoin="round"
                className="size-4"
                aria-hidden="true"
              >
                <path d="m5 12 4 4L19 6" />
              </svg>
            ) : (
              <span className="text-xs">{index + 1}</span>
            )}
          </div>
        );
      })}
    </div>
  );
}
