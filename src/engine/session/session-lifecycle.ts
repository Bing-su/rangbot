import { actorIdSchema, sameActor } from "$src/engine/actor-id";
import type { LogEvent } from "$src/engine/log/log-event";
import { contentEvent } from "$src/engine/log/log-field";
import { world } from "$src/engine/world/world";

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
    const actor = current.encounter.rootActor?.(Object.freeze(contentEvent(event)));
    if (actor === undefined) {
      return current;
    }
    const rootActorId = actorIdSchema.safeParse(actor).data;
    if (rootActorId === undefined) {
      return {
        ...current,
        contentFailures: [
          ...current.contentFailures,
          { hook: "rootActor", messageKey: "rootActor", reason: "invalidResult" },
        ],
      };
    }
    if (rootActorId === current.defeatedActorId) {
      return { ...current, encounterReset: "ended" };
    }
    return {
      ...current,
      rootActorId,
      encounterReset:
        current.rootActorId !== undefined && current.rootActorId !== rootActorId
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

function declaredReset(
  current: Session,
  event: LogEvent | undefined,
  transition: ReturnType<typeof world.combatTransition>,
) {
  const matchers = current.encounter.resetOn;
  if (
    event !== undefined &&
    matchers.some(
      (matcher) =>
        !("combatTransition" in matcher) &&
        encounterLogRule.matchingEvent(event, current.actionObservation?.execution, matcher) !==
          undefined,
    )
  ) {
    return "ended";
  }
  if (
    transition !== undefined &&
    matchers.some(
      (matcher) =>
        "combatTransition" in matcher &&
        (matcher.combatTransition === "changed" || matcher.combatTransition === transition),
    )
  ) {
    return transition === "entered" ? "combat-entered" : "ended";
  }
  return undefined;
}

// Actor lifetime is opt-in; multi-boss content keeps its explicit reset signals.
const updateLifecycle = (observed: Session): Session => {
  const event = observed.logEvent;
  const transition = world.combatTransition(observed.world, observed.sequence);
  if (
    observed.zoneId !== observed.encounter.zoneId ||
    (event === undefined && transition === undefined)
  ) {
    return observed;
  }
  const current =
    event?.kind === "AddedCombatant" && sameActor(event.id, observed.defeatedActorId)
      ? { ...observed, defeatedActorId: undefined }
      : observed;
  const root = current.rootActorId;
  const defeated = event?.kind === "WasDefeated" && sameActor(event.targetId, root);
  const removed =
    (event?.kind === "RemovedCombatant" ||
      (event?.kind === "CombatantMemory" && event.change === "Remove")) &&
    sameActor(event.id, root);
  const reset = defeated || removed ? "ended" : declaredReset(current, event, transition);
  if (reset !== undefined) {
    return {
      ...current,
      rootActorId: undefined,
      defeatedActorId: defeated ? root : current.defeatedActorId,
      encounterReset: reset,
    };
  }
  if (event === undefined) {
    return current;
  }
  const relevant = current.encounter.encounterLogRules.some(
    (rule) =>
      rule.scope !== "territory" &&
      encounterLogRule.matchingEvent(event, current.actionObservation?.execution, rule.on) !==
        undefined,
  );
  return relevant ? bindRoot(current, event) : current;
};

export { type SourceChange, resetsEncounter, updateLifecycle };
