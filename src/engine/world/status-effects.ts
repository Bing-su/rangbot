import type { LogEvent } from "$src/engine/log/log-event";

type EffectEvent = Extract<LogEvent, { kind: "GainsEffect" | "LosesEffect" }>;
type EffectIdentity = Pick<EffectEvent, "targetId" | "effectId" | "sourceId">;
type Receipt = Readonly<{ elapsedMs: number; sequence: number }>;
type Observation = Receipt &
  Readonly<{ applicationSequence: number | undefined; event: Readonly<EffectEvent> }>;
type Effects = Readonly<Partial<Record<string, Observation>>>;

const empty: Effects = Object.freeze({}),
  normalizeId = (id: string) => id.toUpperCase().replace(/^0+(?=[0-9A-F])/, ""),
  keyOf = ({ targetId, effectId, sourceId }: EffectIdentity) =>
    [targetId, effectId, sourceId].map(normalizeId).join(":"),
  clearTarget = (effects: Effects, targetId: string): Effects => {
    const prefix = `${normalizeId(targetId)}:`,
      keys = Object.keys(effects).filter((key) => key.startsWith(prefix));
    if (keys.length === 0) {
      return effects;
    }
    // End the target's observations when the actor leaves or a new actor takes its ID.
    return Object.freeze(
      Object.fromEntries(Object.entries(effects).filter(([key]) => !keys.includes(key))),
    );
  },
  observe = (effects: Effects, event: LogEvent, { elapsedMs, sequence }: Receipt): Effects => {
    if (
      event.kind === "AddedCombatant" ||
      event.kind === "RemovedCombatant" ||
      (event.kind === "CombatantMemory" && event.change !== "Change")
    ) {
      return clearTarget(effects, event.id);
    }
    if (event.kind !== "GainsEffect" && event.kind !== "LosesEffect") {
      return effects;
    }
    const key = keyOf(event),
      previous = effects[key];
    let applicationSequence: number | undefined = sequence;
    if (event.kind === "LosesEffect") {
      if (previous?.event.kind === "LosesEffect") {
        return effects;
      }
      // A capture may begin after the gain. Preserve the loss without guessing its application.
      applicationSequence = previous?.applicationSequence;
    }
    // A refresh replaces the prior application. The wire has no application ID to pair late removals.
    return Object.freeze({
      ...effects,
      [key]: Object.freeze({ applicationSequence, elapsedMs, event, sequence }),
    });
  },
  hasApplication = (
    observation: Observation,
  ): observation is Observation & Readonly<{ applicationSequence: number }> =>
    observation.applicationSequence !== undefined,
  applicationStatus = (
    observation: Observation & Readonly<{ applicationSequence: number }>,
    elapsedMs: number,
    applicationSequence: number | undefined,
  ) => {
    if (
      applicationSequence !== undefined &&
      applicationSequence !== observation.applicationSequence
    ) {
      return Object.freeze({ kind: "differentApplication" as const, observation });
    }
    if (observation.event.kind === "LosesEffect") {
      return Object.freeze({ kind: "removed" as const, observation });
    }
    // A duration predicts expiry. Only an explicit loss confirms removal.
    if (elapsedMs - observation.elapsedMs >= observation.event.durationMs) {
      return Object.freeze({ kind: "estimatedExpired" as const, observation });
    }
    return Object.freeze({ kind: "active" as const, observation });
  },
  lookup = (
    effects: Effects,
    identity: EffectIdentity,
    {
      elapsedMs,
      applicationSequence,
    }: Readonly<{ elapsedMs: number; applicationSequence: number | undefined }>,
  ) => {
    const observation = effects[keyOf(identity)];
    if (observation === undefined) {
      return Object.freeze({ kind: "unobserved" as const });
    }
    if (!hasApplication(observation)) {
      return Object.freeze({ kind: "unpairedRemoval" as const, observation });
    }
    return applicationStatus(observation, elapsedMs, applicationSequence);
  },
  latestApplication = (effects: Effects, targetId: string, effectIds: readonly string[]) => {
    const target = normalizeId(targetId);
    const requested = new Set(effectIds.map(normalizeId));
    let latest: Observation | undefined;
    for (const observation of Object.values(effects)) {
      if (
        observation?.applicationSequence === undefined ||
        observation.applicationSequence <= (latest?.applicationSequence ?? -1) ||
        normalizeId(observation.event.targetId) !== target ||
        !requested.has(normalizeId(observation.event.effectId))
      ) {
        continue;
      }
      latest = observation;
    }
    return latest;
  },
  statusEffects = { empty, lookup, latestApplication, observe };

export { statusEffects };
