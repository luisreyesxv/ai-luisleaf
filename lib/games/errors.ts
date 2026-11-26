type DatabaseErrorLike = {
  message?: unknown;
};

export function getGameCreationErrorMessage(error: DatabaseErrorLike): string {
  const message = typeof error.message === "string" ? error.message : "";

  if (message.includes("UNAUTHORIZED")) {
    return "Your session is no longer valid. Please sign in again.";
  }

  if (message.includes("FEATURE_DISABLED")) {
    return "Game creation is temporarily unavailable.";
  }

  if (message.includes("INVALID_INPUT")) {
    return "Some game settings are invalid. Please review them.";
  }

  if (message.includes("CONFLICT")) {
    return "You already have an active game, or this creation request conflicts with an earlier request.";
  }

  return "We couldn't create your game. Please try again.";
}

export function getGameStartErrorMessage(error: DatabaseErrorLike): string {
  const message = typeof error.message === "string" ? error.message : "";

  if (message.includes("UNAUTHORIZED")) {
    return "Your session is no longer valid. Please sign in again.";
  }

  if (message.includes("INSUFFICIENT_PLAYERS")) {
    return "At least one guest must join before you can start.";
  }

  if (message.includes("CONFLICT")) {
    return "This game has already started or can no longer be started.";
  }

  return "We couldn't start your game. Please try again.";
}

export function getGameEndErrorMessage(error: DatabaseErrorLike): string {
  const message = typeof error.message === "string" ? error.message : "";

  if (message.includes("UNAUTHORIZED")) {
    return "Your session is no longer valid. Please sign in again.";
  }

  if (message.includes("CONFLICT")) {
    return "This game has already ended or can no longer be ended.";
  }

  return "We couldn't end your game. Please try again.";
}
