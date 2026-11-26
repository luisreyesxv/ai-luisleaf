"use client";

import { useFormStatus } from "react-dom";

import { DrawnButton } from "@/components/drawably/drawn-button";

type StartGameSubmitProps = {
  disabled?: boolean;
};

export function StartGameSubmit({ disabled = false }: StartGameSubmitProps) {
  const { pending } = useFormStatus();

  return (
    <DrawnButton
      type="submit"
      variant="solid"
      fill="var(--primary)"
      stroke="black"
      state={pending ? "loading" : "idle"}
      disabled={pending || disabled}
      className="w-full sm:w-auto font-black!"
    >
      {pending ? "Starting game..." : "Start game"}
    </DrawnButton>
  );
}
