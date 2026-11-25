import {
  type EncounterTriggers,
  callout,
  direction8,
  headingBearingRadians,
  isCardinal,
} from "$src/content/api";
import {
  type PhantomJob,
  currentPhantomJob,
} from "$src/content/encounters/07-dt/eureka/phantom-job";
import { hasCoordinate } from "$src/content/geometry";

import type { State } from "./state";

const info = { severity: "info" } as const;

function canDispel(job: PhantomJob | null): boolean {
  if (job === null) {
    return false;
  }
  return (job.effectId === "110D" && job.level >= 4) || (job.effectId === "14D7" && job.level >= 5);
}

function safeWedge(heading: number | "" | undefined): State["sisyphusWedge"] {
  if (!hasCoordinate(heading)) {
    return "unknown";
  }
  return isCardinal(direction8(headingBearingRadians(heading))) ? "intercards" : "cardinals";
}

export const fieldMechanicTriggers = [
  {
    id: "berserker-dispel",
    eventKind: "GainsEffect",
    match: { effectId: "3D", target: "Crescent Berserker" },
    condition: (context) => canDispel(currentPhantomJob(context)),
    postRun: ({ event }) => ({
      alerts: [callout("dispel", { ...info, values: { name: event.target } })],
    }),
  },
  {
    id: "garula-dispel",
    eventKind: "GainsEffect",
    match: { effectId: "489", target: "Neo Garula" },
    condition: (context) => canDispel(currentPhantomJob(context)),
    postRun: ({ event }) => ({
      alerts: [callout("dispel", { ...info, values: { name: event.target } })],
    }),
  },
  {
    id: "sisyphus-thunderous-wedge",
    eventKind: "StartsUsing",
    match: { abilityId: "A3FA", source: "Sisyphus" },
    suppressMs: 1000,
    postRun: ({ event, state }) => {
      const wedge = safeWedge(event.heading);
      return {
        state: { ...state, sisyphusWedge: wedge },
        alerts: [callout("memory." + wedge, info)],
      };
    },
  },
  {
    id: "sisyphus-resounding-memory",
    eventKind: "StartsUsing",
    match: { abilityId: ["A3FC", "A3FD"], source: "Sisyphus" },
    task: { cancelOn: { triggerId: ["critical-encounter", "arena-unsealed"] } },
    delayMs: 300,
    postRun: ({ event, state }) => ({
      state: { ...state, sisyphusWedge: "unknown" },
      alerts: [
        callout("memoryCombined", {
          ...info,
          values: { place: event.abilityId === "A3FC" ? "out" : "in", wedge: state.sisyphusWedge },
        }),
      ],
    }),
  },
] satisfies EncounterTriggers<State>;
