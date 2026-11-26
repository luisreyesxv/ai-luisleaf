"use client";

import { useFormStatus } from "react-dom";

import { DrawnButton } from "@/components/drawably/drawn-button";

export function EndGameSubmit() {
  const { pending } = useFormStatus();

  return (
    <DrawnButton
      type="submit"
      variant="solid"
      tone="danger"
      fill="var(--danger)"
      stroke="black"
      state={pending ? "loading" : "idle"}
      disabled={pending}
      className="w-full text-sm font-black!"
    >
      {pending ? "Ending game..." : "Confirm end game"}
    </DrawnButton>
  );
}
