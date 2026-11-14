import { type EncounterTriggers, type RuleContext, callout, rotate8 } from "$src/content/api";
import { swellAvoid, waveDirection } from "$src/content/encounters/07-dt/raids/xtremes-wave";

import type { State } from "./state";

function observedWaveDirection({ event, world }: RuleContext<"Tether", State>) {
  const actor = world.actorPosition(event.targetId, { maxAgeMs: 30000 });
  return actor.kind === "available"
    ? waveDirection(actor.observation.event.x, actor.observation.event.y)
    : undefined;
}

export const waveTriggers = [
  {
    id: "wave-end",
    eventKind: "ActionEffect",
    match: { abilityId: "B5CE", source: "Deep Blue" },
    updateState: ({ state }) => ({ ...state, waveDirection: "unknown" }),
  },
  {
    id: "wave-direction",
    eventKind: "Tether",
    match: { source: "Deep Blue", id: "0174" },
    delayMs: 100,
    task: { cancelOn: { triggerId: "wave-end" } },
    postRun: (context) => {
      const { state } = context;
      const direction = observedWaveDirection(context);
      return direction === undefined
        ? { state: { ...state, waveDirection: "unknown" }, diagnostic: "insufficientEvidence" }
        : { state: { ...state, waveDirection: direction } };
    },
  },
  {
    id: "snaking-wave-cone",
    eventKind: "Tether",
    match: { source: "Deep Blue", id: "0174" },
    condition: ({ state }) => state.phase === "snaking",
    delayMs: 100,
    suppressMs: 9999000,
    task: { cancelOn: { triggerId: "wave-end" } },
    postRun: (context) => {
      const wave = observedWaveDirection(context);
      if (wave === undefined) {
        return { diagnostic: "insufficientEvidence" };
      }
      return {
        alerts: [
          callout("waveCone", {
            severity: "info",
            durationMs: 10200,
            values: { wave, cone: rotate8(wave, 4) },
          }),
        ],
      };
    },
  },
  {
    id: "sick-swell",
    eventKind: "StartsUsingExtra",
    match: { id: "B5CE" },
    delayMs: 1000,
    task: { cancelOn: { triggerId: "wave-end" } },
    postRun: ({ event, state }) => {
      const wave = state.waveDirection;
      if (wave === "unknown") {
        return {
          alerts: [callout("swellUnknown")],
          diagnostic: "insufficientEvidence",
        };
      }
      const avoid = swellAvoid(wave, event.x, event.y);
      return { alerts: [callout("sickSwell", { values: { wave, avoid } })] };
    },
  },
] satisfies EncounterTriggers<State>;
