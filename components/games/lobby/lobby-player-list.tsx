import { RemoveParticipantButton } from "@/components/games/lobby/remove-participant-button";

type LobbyParticipant = {
  id: string;
  display_name: string;
  joined_at: string;
  disconnected_at: string | null;
  submittedCount: number;
};

type HotSeatDevice = {
  teamId: string;
  teamName: string;
  participant: {
    id: string;
    display_name: string;
    disconnected_at: string | null;
  } | null;
};

type LobbyPlayerListProps = {
  gameId: string;
  mode: string;
  phase: string;
  requiredWordCount: number;
  participants: LobbyParticipant[];
  hotSeatDevices: HotSeatDevice[];
};

export function LobbyPlayerList({
  gameId,
  mode,
  phase,
  requiredWordCount,
  participants,
  hotSeatDevices,
}: LobbyPlayerListProps) {
  const isHotSeat = mode === "hot_seat";

  return (
    <section className="rounded-xl border border-border bg-card p-6">
      <div className="flex flex-wrap items-center justify-between gap-3">
        <h2 className="text-lg font-semibold text-foreground">
          {isHotSeat ? "Team devices" : "Players"}
        </h2>

        <p className="text-sm text-muted">
          1 host · {participants.length}{" "}
          {participants.length === 1 ? "guest" : "guests"}
        </p>
      </div>

      <div className="mt-5 space-y-4">
        {/* Host */}
        <div className="flex items-center justify-between gap-4">
          <div className="flex items-center gap-3">
            <span
              aria-hidden="true"
              className="flex size-10 items-center justify-center rounded-full bg-background text-lg"
            >
              👑
            </span>

            <div>
              <p className="font-semibold text-foreground">You</p>
              <p className="text-sm text-muted">Game host</p>
            </div>
          </div>

          <span className="rounded-md border border-border px-2.5 py-1 text-xs font-medium text-foreground">
            Host
          </span>
        </div>

        <div className="border-t border-border" />

        {isHotSeat ? (
          <div className="space-y-4">
            {hotSeatDevices.map((device) => {
              const participant = device.participant;
              const isDisconnected =
                participant?.disconnected_at !== null && participant !== null;

              return (
                <div
                  key={device.teamId}
                  className="rounded-lg border border-border bg-background p-4"
                >
                  <div className="flex flex-wrap items-center justify-between gap-3">
                    <div className="flex items-center gap-3">
                      <span
                        aria-hidden="true"
                        className="flex size-10 shrink-0 items-center justify-center rounded-full bg-card text-lg"
                      >
                        {device.teamName === "Team 1" ? "1️⃣" : "2️⃣"}
                      </span>

                      <div className="min-w-0">
                        <p className="font-semibold text-foreground">
                          {device.teamName}
                        </p>

                        {participant ? (
                          <>
                            <p className="truncate text-sm text-foreground">
                              {participant.display_name}
                            </p>

                            <p
                              className={`text-xs ${
                                isDisconnected ? "text-muted" : "text-green-600"
                              }`}
                            >
                              {isDisconnected
                                ? "Device disconnected"
                                : "Device connected"}
                            </p>
                          </>
                        ) : (
                          <p className="text-sm text-muted">
                            Waiting for a player
                          </p>
                        )}
                      </div>
                    </div>

                    {participant && (
                      <RemoveParticipantButton
                        gameId={gameId}
                        participantId={participant.id}
                        playerName={participant.display_name}
                      />
                    )}
                  </div>
                </div>
              );
            })}

            {hotSeatDevices.length === 0 && (
              <p className="py-5 text-center text-sm text-muted">
                Team devices are not available yet.
              </p>
            )}
          </div>
        ) : participants.length > 0 ? (
          <ul className="space-y-4">
            {participants.map((participant) => {
              const isDisconnected = participant.disconnected_at !== null;

              return (
                <li
                  key={participant.id}
                  className="flex items-center justify-between gap-3"
                >
                  <div className="flex min-w-0 items-center gap-3">
                    <span
                      aria-hidden="true"
                      className="flex size-10 shrink-0 items-center justify-center rounded-full bg-background text-foreground"
                    >
                      {participant.display_name.charAt(0).toUpperCase()}
                    </span>

                    <div className="min-w-0">
                      <p className="truncate font-medium text-foreground">
                        {participant.display_name}
                      </p>

                      <p
                        className={`text-sm ${
                          isDisconnected ? "text-muted" : "text-green-600"
                        }`}
                      >
                        {isDisconnected ? "Disconnected" : "Connected"}
                      </p>
                    </div>
                  </div>

                  <div className="flex shrink-0 items-center gap-3">
                    {phase === "word_submission" && (
                      <div className="flex items-center gap-1.5 text-sm tabular-nums text-muted">
                        {participant.submittedCount >= requiredWordCount ? (
                          <span
                            className="flex items-center gap-1 font-semibold text-green-600"
                            aria-label="All words submitted"
                          >
                            <span aria-hidden="true">✓</span>
                            {requiredWordCount}/{requiredWordCount}
                          </span>
                        ) : (
                          <span
                            aria-label={`${participant.submittedCount} of ${requiredWordCount} words submitted`}
                          >
                            {participant.submittedCount}/{requiredWordCount}
                          </span>
                        )}
                      </div>
                    )}

                    <RemoveParticipantButton
                      gameId={gameId}
                      participantId={participant.id}
                      playerName={participant.display_name}
                    />
                  </div>
                </li>
              );
            })}
          </ul>
        ) : (
          <div className="py-5 text-center">
            <p className="font-medium text-foreground">Waiting for players</p>

            <p className="mt-1 text-sm text-muted">
              Share your game code to invite others.
            </p>
          </div>
        )}
      </div>
    </section>
  );
}
