import type { sessionState } from "./session-state";

type Session = ReturnType<typeof sessionState.create>;

// A hidden row also suppresses its authored cues. Its clock and syncs still run.
const timelineAudience = (
  session: Session,
  eventId: string,
): false | { player: string } | undefined => {
  const rule = session.structured?.audience.get(eventId);
  if (
    rule?.roles !== undefined &&
    (session.role === undefined || !rule.roles.includes(session.role))
  ) {
    return false;
  }
  if (rule?.requiresPlayer === true) {
    return session.playerName === undefined ? false : { player: session.playerName };
  }
  return undefined;
};

export { timelineAudience };
