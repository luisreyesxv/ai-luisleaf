export type JoinGameActionState =
  | { status: "idle" }
  | { status: "error"; message: string };

export const initialJoinGameState: JoinGameActionState = {
  status: "idle",
};

export type SubmitWordActionState =
  | { status: "idle" }
  | { status: "error"; message: string }
  | {
      status: "success";
      submittedCount: number;
      requiredCount: number;
      phase: string;
    };

export const initialSubmitWordState: SubmitWordActionState = {
  status: "idle",
};
