"use client";

import { useState, useTransition, type FormEvent } from "react";
import { useRouter } from "next/navigation";

import {
  manageHotSeatRosterAction,
  type HotSeatRosterAction,
} from "@/app/actions/manage-hot-seat-roster";
import { DrawnButton } from "@/components/drawably/drawn-button";
import { DrawnInput } from "@/components/drawably/drawn-input";

type RosterMember = {
  id: string;
  displayName: string;
  sortOrder: number;
};

type TeamRoster = {
  teamId: string;
  teamName: string;
  members: RosterMember[];
};

type HotSeatRosterEditorProps = {
  gameId: string;
  rosters: TeamRoster[];
  readOnly?: boolean;
};

export function HotSeatRosterEditor({
  gameId,
  rosters,
  readOnly = false,
}: HotSeatRosterEditorProps) {
  return (
    <section className="rounded-xl border border-border bg-card p-6">
      <div>
        <div className="flex flex-wrap items-center justify-between gap-3">
          <h2 className="text-lg font-semibold text-foreground">
            Team Rosters
          </h2>

          {readOnly && (
            <span className="rounded-md border border-border px-2.5 py-1 text-xs font-medium text-muted">
              Read only
            </span>
          )}
        </div>

        <p className="mt-1 text-sm text-muted">
          {readOnly
            ? "These are the player names and submission order saved for this game."
            : "Add the players on each team. Their order determines who submits words first."}
        </p>
      </div>

      <div className="mt-5 grid grid-cols-1 gap-5 md:grid-cols-2">
        {rosters.map((roster) => (
          <TeamRosterEditor
            key={roster.teamId}
            gameId={gameId}
            roster={roster}
            readOnly={readOnly}
          />
        ))}
      </div>
    </section>
  );
}

function TeamRosterEditor({
  gameId,
  roster,
  readOnly,
}: {
  gameId: string;
  roster: TeamRoster;
  readOnly: boolean;
}) {
  const router = useRouter();
  const [isPending, startTransition] = useTransition();

  const [newName, setNewName] = useState("");
  const [editingId, setEditingId] = useState<string | null>(null);
  const [editingName, setEditingName] = useState("");
  const [error, setError] = useState<string | null>(null);

  function runAction(
    action: HotSeatRosterAction,
    options?: {
      memberId?: string;
      displayName?: string;
    },
    onSuccess?: () => void,
  ) {
    setError(null);

    startTransition(async () => {
      const result = await manageHotSeatRosterAction({
        gameId,
        teamId: roster.teamId,
        action,
        memberId: options?.memberId,
        displayName: options?.displayName,
      });

      if (!result.success) {
        setError(result.error ?? "Unable to update this roster.");
        return;
      }

      onSuccess?.();
      router.refresh();
    });
  }

  function handleAdd(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();

    const displayName = newName.trim().replace(/\s+/g, " ");

    if (!displayName) {
      setError("Enter a player name.");
      return;
    }

    if (displayName.length > 16) {
      setError("Names must be 16 characters or fewer.");
      return;
    }

    runAction("add", { displayName }, () => setNewName(""));
  }

  function handleRename(event: FormEvent<HTMLFormElement>, memberId: string) {
    event.preventDefault();

    const displayName = editingName.trim().replace(/\s+/g, " ");

    if (!displayName) {
      setError("Enter a player name.");
      return;
    }

    if (displayName.length > 16) {
      setError("Names must be 16 characters or fewer.");
      return;
    }

    runAction("rename", { memberId, displayName }, () => {
      setEditingId(null);
      setEditingName("");
    });
  }

  function handleRemove(member: RosterMember) {
    const confirmed = window.confirm(
      `Remove ${member.displayName} from ${roster.teamName}? Their submitted words will also be deleted.`,
    );

    if (!confirmed) {
      return;
    }

    runAction("remove", { memberId: member.id });
  }

  function startEditing(member: RosterMember) {
    setError(null);
    setEditingId(member.id);
    setEditingName(member.displayName);
  }

  function cancelEditing() {
    setEditingId(null);
    setEditingName("");
    setError(null);
  }

  return (
    <div className="min-w-0 rounded-lg border border-border bg-background p-4">
      <div className="flex items-center justify-between gap-3">
        <h3 className="font-semibold text-foreground">{roster.teamName}</h3>

        <span className="text-xs text-muted">
          {roster.members.length}{" "}
          {roster.members.length === 1 ? "player" : "players"}
        </span>
      </div>

      {!readOnly && (
        <form onSubmit={handleAdd} className="mt-4 flex items-start gap-2">
          <div className="min-w-0 flex-1">
            <DrawnInput
              value={newName}
              onChange={(event) => setNewName(event.target.value)}
              placeholder="Player name"
              maxLength={16}
              aria-label={`New ${roster.teamName} player name`}
              className="min-h-10 px-3 text-sm"
              disabled={isPending}
            />
          </div>

          <DrawnButton
            type="submit"
            variant="solid"
            tone="neutral"
            paper="white"
            stroke="black"
            fill="var(--primary)"
            disabled={isPending || !newName.trim()}
            className="min-h-10 shrink-0 px-3 text-sm!"
          >
            Add
          </DrawnButton>
        </form>
      )}

      {roster.members.length > 0 ? (
        <ol className="mt-4 space-y-2">
          {roster.members.map((member, index) => {
            const isEditing = editingId === member.id;

            return (
              <li
                key={member.id}
                className="rounded-md border border-border bg-card p-3"
              >
                {readOnly ? (
                  <div className="flex items-center gap-3">
                    <span className="flex size-7 shrink-0 items-center justify-center rounded-full bg-background text-xs font-bold text-muted">
                      {index + 1}
                    </span>

                    <span className="min-w-0 break-words text-sm font-medium text-foreground">
                      {member.displayName}
                    </span>
                  </div>
                ) : isEditing ? (
                  <form
                    onSubmit={(event) => handleRename(event, member.id)}
                    className="space-y-2"
                  >
                    <DrawnInput
                      value={editingName}
                      onChange={(event) => setEditingName(event.target.value)}
                      maxLength={16}
                      aria-label={`Rename ${member.displayName}`}
                      className="min-h-10 px-3 text-sm"
                      disabled={isPending}
                      autoFocus
                    />

                    <div className="flex flex-wrap justify-end gap-2">
                      <DrawnButton
                        type="button"
                        variant="outline"
                        disabled={isPending}
                        onClick={cancelEditing}
                        className="min-h-8 px-3 text-xs!"
                      >
                        Cancel
                      </DrawnButton>

                      <DrawnButton
                        type="submit"
                        variant="solid"
                        tone="neutral"
                        paper="white"
                        stroke="black"
                        fill="var(--primary)"
                        disabled={isPending || !editingName.trim()}
                        className="min-h-8 px-3 text-xs!"
                      >
                        Save
                      </DrawnButton>
                    </div>
                  </form>
                ) : (
                  <div className="flex flex-wrap items-center justify-between gap-3">
                    <div className="flex min-w-0 items-center gap-3">
                      <span className="flex size-7 shrink-0 items-center justify-center rounded-full bg-background text-xs font-bold text-muted">
                        {index + 1}
                      </span>

                      <span className="min-w-0 break-words text-sm font-medium text-foreground">
                        {member.displayName}
                      </span>
                    </div>

                    <div className="flex shrink-0 flex-wrap items-center gap-1">
                      <DrawnButton
                        type="button"
                        variant="outline"
                        disabled={isPending || index === 0}
                        onClick={() =>
                          runAction("move_up", { memberId: member.id })
                        }
                        aria-label={`Move ${member.displayName} up`}
                        className="min-h-8 min-w-8 px-2 text-xs!"
                      >
                        ↑
                      </DrawnButton>

                      <DrawnButton
                        type="button"
                        variant="outline"
                        disabled={
                          isPending || index === roster.members.length - 1
                        }
                        onClick={() =>
                          runAction("move_down", { memberId: member.id })
                        }
                        aria-label={`Move ${member.displayName} down`}
                        className="min-h-8 min-w-8 px-2 text-xs!"
                      >
                        ↓
                      </DrawnButton>

                      <DrawnButton
                        type="button"
                        variant="outline"
                        disabled={isPending}
                        onClick={() => startEditing(member)}
                        className="min-h-8 px-2 text-xs!"
                      >
                        Edit
                      </DrawnButton>

                      <DrawnButton
                        type="button"
                        variant="solid"
                        tone="neutral"
                        paper="black"
                        stroke="black"
                        fill="var(--secondary)"
                        disabled={isPending}
                        onClick={() => handleRemove(member)}
                        className="min-h-8 px-2 text-xs!"
                      >
                        Remove
                      </DrawnButton>
                    </div>
                  </div>
                )}
              </li>
            );
          })}
        </ol>
      ) : (
        <p className="mt-4 rounded-md border border-dashed border-border px-3 py-5 text-center text-sm text-muted">
          No players added yet.
        </p>
      )}

      {!readOnly && error && (
        <p role="alert" className="mt-3 text-sm text-destructive">
          {error}
        </p>
      )}

      {!readOnly && isPending && (
        <p className="mt-3 text-xs text-muted" aria-live="polite">
          Saving roster...
        </p>
      )}
    </div>
  );
}
