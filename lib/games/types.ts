export type CreateGameActionState =
  | {
      status: "idle";
    }
  | {
      status: "error";
      message: string;
    };

export const initialCreateGameState: CreateGameActionState = {
  status: "idle",
};

export type StartGameActionState =
  | {
      status: "idle";
    }
  | {
      status: "error";
      message: string;
    };

export const initialStartGameState: StartGameActionState = {
  status: "idle",
};
export type EndGameActionState =
  | {
      status: "idle";
    }
  | {
      status: "error";
      message: string;
    };

export const initialEndGameState: EndGameActionState = {
  status: "idle",
};
