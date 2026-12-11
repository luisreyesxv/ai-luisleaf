"use client";

import { useState, useTransition } from "react";
import { useRouter } from "next/navigation";

import {
  manageSixVSixTeamsAction,
  type SixVSixTeamAction,
} from "@/app/actions/manage-six-v-six-teams";
import { DrawnButton } from "@/components/drawably/drawn-button";

type TeamParticipant = {
  id: string;
  display_name: string;
  disconnected_at: string | null;
};

type SixVSixTeam = {
  id: string;
  name: string;
  participants: TeamParticipant[];
};

type SixVSixTeamEditorProps = {
  gameId: string;
  teams: SixVSixTeam[];
  unassignedParticipants: TeamParticipant[];
  readOnly?: boolean;
};

export function SixVSixTeamEditor({
  gameId,
  teams,
  unassignedParticipants,
  readOnly = false,
}: SixVSixTeamEditorProps) {
  const router = useRouter();
  const [isPending, startTransition] = useTransition();
  const [error, setError] = useState<string | null>(null);

  const totalAssigned = teams.reduce(
    (total, team) => total + team.participants.length,
    0,
  );

  function runAction(
    action: SixVSixTeamAction,
    options?: {
      participantId?: string;
      teamId?: string;
    },
  ) {
    setError(null);

    startTransition(async () => {
      const result = await manageSixVSixTeamsAction({
        gameId,
        action,
        participantId: options?.participantId,
        teamId: options?.teamId,
      });

      if (!result.success) {
        setError(result.error ?? "Unable to update the teams.");
        return;
      }

      router.refresh();
    });
  }

  return (
    <section className="rounded-xl border border-border bg-card p-6">
      <div className="flex flex-wrap items-start justify-between gap-3">
        <div>
          <div className="flex flex-wrap items-center gap-2">
            <h2 className="text-lg font-semibold text-foreground">
              Team assignments
            </h2>

            {readOnly && (
              <span className="rounded-md border border-border px-2.5 py-1 text-xs font-medium text-muted">
                Locked
              </span>
            )}
          </div>

          <p className="mt-1 text-sm text-muted">
            {readOnly
              ? "These are the teams saved for this game."
              : "Split players randomly or move them between teams. Each team can have up to six players."}
          </p>
        </div>

        {!readOnly && (
          <DrawnButton
            type="button"
            variant="solid"
            tone="neutral"
            paper="white"
            stroke="black"
            fill="var(--secondary)"
            disabled={
              isPending || unassignedParticipants.length + totalAssigned > 12
            }
            onClick={() => runAction("randomize")}
            className="min-h-10 px-4 text-sm!"
          >
            {isPending ? "Saving..." : "Random split"}
          </DrawnButton>
        )}
      </div>

      <div className="mt-5 grid grid-cols-1 gap-4 md:grid-cols-2">
        {teams.map((team) => {
          const otherTeam = teams.find((item) => item.id !== team.id);
          const isFull = team.participants.length >= 6;

          return (
            <div
              key={team.id}
              className="min-w-0 rounded-lg border border-border bg-background p-4"
            >
              <div className="flex items-center justify-between gap-3">
                <h3 className="font-semibold text-foreground">{team.name}</h3>

                <span
                  className={`text-xs font-medium tabular-nums ${
                    isFull ? "text-primary" : "text-muted"
                  }`}
                >
                  {team.participants.length}/6 players
                </span>
              </div>

              {team.participants.length > 0 ? (
                <ul className="mt-3 space-y-2">
                  {team.participants.map((participant) => {
                    const isDisconnected = participant.disconnected_at !== null;

                    return (
                      <li
                        key={participant.id}
                        className="flex min-w-0 items-center justify-between gap-2 rounded-md border border-border bg-card p-3"
                      >
                        <div className="min-w-0">
                          <p className="truncate text-sm font-medium text-foreground">
                            {participant.display_name}
                          </p>

                          {isDisconnected && (
                            <p className="text-xs text-muted">Disconnected</p>
                          )}
                        </div>

                        {!readOnly && otherTeam && (
                          <DrawnButton
                            type="button"
                            variant="outline"
                            disabled={
                              isPending || otherTeam.participants.length >= 6
                            }
                            onClick={() =>
                              runAction("assign", {
                                participantId: participant.id,
                                teamId: otherTeam.id,
                              })
                            }
                            className="min-h-8 shrink-0 px-2 text-xs!"
                          >
                            Move to {otherTeam.name}
                          </DrawnButton>
                        )}
                      </li>
                    );
                  })}
                </ul>
              ) : (
                <p className="mt-3 rounded-md border border-dashed border-border px-3 py-5 text-center text-sm text-muted">
                  No players assigned yet.
                </p>
              )}
            </div>
          );
        })}
      </div>

      {!readOnly && unassignedParticipants.length > 0 && (
        <div className="mt-4 rounded-lg border border-dashed border-border bg-background p-4">
          <div className="flex flex-wrap items-center justify-between gap-2">
            <h3 className="font-semibold text-foreground">
              Unassigned players
            </h3>

            <span className="text-xs text-muted">
              {unassignedParticipants.length}{" "}
              {unassignedParticipants.length === 1 ? "player" : "players"}
            </span>
          </div>

          <ul className="mt-3 space-y-2">
            {unassignedParticipants.map((participant) => (
              <li
                key={participant.id}
                className="flex min-w-0 flex-wrap items-center justify-between gap-2 rounded-md border border-border bg-card p-3"
              >
                <div className="min-w-0">
                  <p className="truncate text-sm font-medium text-foreground">
                    {participant.display_name}
                  </p>

                  {participant.disconnected_at !== null && (
                    <p className="text-xs text-muted">Disconnected</p>
                  )}
                </div>

                <div className="flex shrink-0 gap-2">
                  {teams.map((team) => (
                    <DrawnButton
                      key={team.id}
                      type="button"
                      variant="outline"
                      disabled={isPending || team.participants.length >= 6}
                      onClick={() =>
                        runAction("assign", {
                          participantId: participant.id,
                          teamId: team.id,
                        })
                      }
                      className="min-h-8 px-2 text-xs!"
                    >
                      {team.name}
                    </DrawnButton>
                  ))}
                </div>
              </li>
            ))}
          </ul>
        </div>
      )}

      {!readOnly && unassignedParticipants.length === 0 && (
        <p className="mt-4 text-sm font-medium text-green-700">
          All players have been assigned.
        </p>
      )}

      {!readOnly && error && (
        <p role="alert" className="mt-4 text-sm text-destructive">
          {error}
        </p>
      )}

      {!readOnly && isPending && (
        <p className="mt-3 text-xs text-muted" aria-live="polite">
          Saving team assignments...
        </p>
      )}
    </section>
  );
}
