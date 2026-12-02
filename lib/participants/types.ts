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
      submittedDisplayName: string;
      nextDisplayName: string | null;
      memberComplete: boolean;
      teamComplete: boolean;
    };

export const initialSubmitWordState: SubmitWordActionState = {
  status: "idle",
};
