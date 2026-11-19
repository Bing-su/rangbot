import { type LogEvent, logEvent } from "$src/engine/log/log-event";

import { encounterLogRule } from "./encounter-log-rule";
import type { sessionState } from "./session-state";

type Session = ReturnType<typeof sessionState.create>;
type SourceChange =
  | "territory-notice"
  | "territory-changed"
  | "player-invalidated"
  | "reset"
  | "source-lost";

// A repeated territory notice discards actor evidence but leaves encounter progression to KDL.
const resetsEncounter = (change: SourceChange | undefined): boolean =>
  change !== undefined && change !== "territory-notice";

const bindRoot = (current: Session, event: LogEvent): Session => {
  try {
    const actor = current.encounter.rootActor?.(event);
    if (actor === undefined) {
      return current;
    }
    const parsed = logEvent.npcYell.shape.npcId.safeParse(actor);
    if (!parsed.success) {
      return {
        ...current,
        contentFailures: [
          ...current.contentFailures,
          { hook: "rootActor", messageKey: "rootActor", reason: "invalidResult" },
        ],
      };
    }
    if (parsed.data === current.defeatedActorId) {
      return { ...current, encounterReset: "ended" };
    }
    return {
      ...current,
      rootActorId: parsed.data,
      encounterReset:
        current.rootActorId !== undefined && current.rootActorId !== parsed.data
          ? "replaced"
          : current.encounterReset,
    };
  } catch {
    return {
      ...current,
      contentFailures: [
        ...current.contentFailures,
        { hook: "rootActor", messageKey: "rootActor", reason: "exception" },
      ],
    };
  }
};

// Actor lifetime is opt-in; multi-boss content keeps its explicit reset signals.
const updateLifecycle = (previous: Session): Session => {
  const event = previous.logEvent;
  if (event === undefined || previous.zoneId !== previous.encounter.zoneId) {
    return previous;
  }
  const current =
    event.kind === "AddedCombatant" && event.id.toUpperCase() === previous.defeatedActorId
      ? { ...previous, defeatedActorId: undefined }
      : previous;
  const root = current.rootActorId,
    defeated = event.kind === "WasDefeated" && event.targetId.toUpperCase() === root,
    removed =
      (event.kind === "RemovedCombatant" ||
        (event.kind === "CombatantMemory" && event.change === "Remove")) &&
      event.id.toUpperCase() === root,
    reset = current.encounter.resetOn.some((matcher) => encounterLogRule.matches(event, matcher));
  if (defeated || removed || reset) {
    return {
      ...current,
      rootActorId: undefined,
      defeatedActorId: defeated ? root : current.defeatedActorId,
      encounterReset: "ended",
    };
  }
  const relevant = current.encounter.encounterLogRules.some(
    (rule) => rule.scope !== "territory" && encounterLogRule.matches(event, rule.on),
  );
  return relevant ? bindRoot(current, event) : current;
};

export { type SourceChange, resetsEncounter, updateLifecycle };
