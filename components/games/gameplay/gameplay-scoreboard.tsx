"use client";

type Score = {
  teamId: string;
  teamName: string;
  score: number;
};

type GameplayScoreboardProps = {
  scores: Score[];
  title: string;
  wordProgress?: {
    guessed: number;
    total: number;
  };
};

const TEAM_STYLES = [
  {
    background: "#FCE6E5",
    accent: "#E85D3F",
    eyebrow: "#A83B2B",
  },
  {
    background: "#E4EFFB",
    accent: "#3977B8",
    eyebrow: "#285B91",
  },
];

export function GameplayScoreboard({
  scores,
  title,
  wordProgress,
}: GameplayScoreboardProps) {
  return (
    <section>
      <div className="mb-3 flex items-center justify-between gap-3">
        <h2 className="text-xl font-black text-[#25221E]">{title}</h2>

        {wordProgress && (
          <p className="text-xs font-bold tabular-nums text-[#746E63]">
            {wordProgress.guessed} / {wordProgress.total} guessed
          </p>
        )}
      </div>

      <div className="grid grid-cols-2 gap-3">
        {scores.map((team, index) => {
          const style = TEAM_STYLES[index % TEAM_STYLES.length];

          return (
            <div
              key={team.teamId}
              className="flex min-h-32 flex-col justify-between rounded-xl border-2 border-[#25221E] px-4 py-3 shadow-[3px_4px_0_#25221E] sm:min-h-40 sm:px-6 sm:py-4"
              style={{ backgroundColor: style.background }}
            >
              <p
                className="truncate text-[10px] font-black tracking-[0.16em] uppercase sm:text-xs"
                style={{ color: style.eyebrow }}
              >
                {team.teamName}
              </p>

              <p
                key={`${team.teamId}-${team.score}`}
                className="score-pop text-5xl leading-none font-black tabular-nums sm:text-7xl"
                style={{ color: style.accent }}
              >
                {team.score}
              </p>
            </div>
          );
        })}
      </div>
    </section>
  );
}
