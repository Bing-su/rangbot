import { type EncounterDefinition, callout, defineEncounter, responses } from "$src/content/api";

import { type TurretState, deceiver } from "./deceiver";
import { type Sweep, herpekaris } from "./herpekaris";

type CageLane = "north" | "middle" | "south";
export type State = TurretState & {
  sweeps: Sweep[];
  blockedCages: CageLane[];
  sawCages: boolean;
  sawCharge: boolean;
};
const ambrose = ["Ambrose the Undeparted", "Ambrose The Undeparted"] as const;
const cageLanes: readonly CageLane[] = ["north", "middle", "south"];
const info = { severity: "info" } as const;

export const encounter = defineEncounter({
  id: "dt-dungeon-origenics",
  zoneId: "4B8",
  initialState: (): State => ({
    sweeps: [],
    sawDroids: false,
    turretSide: null,
    flickering: { east: [], west: [] },
    blockedCages: [],
    sawCages: false,
    sawCharge: false,
  }),
  triggers: [
    ...herpekaris,
    ...deceiver,
    {
      id: "psychic-wave",
      eventKind: "StartsUsing",
      match: { abilityId: "8E54", source: ambrose },
      response: responses.aoe(),
    },
    {
      id: "overwhelming-charge",
      eventKind: "StartsUsing",
      match: { abilityId: "9941", source: ambrose },
      response: responses.getBehind(),
    },
    {
      id: "voltaic-slash",
      eventKind: "StartsUsing",
      match: { abilityId: "8E55", source: ambrose },
      response: responses.tankBuster(),
    },
    {
      id: "psychokinesis-cages",
      eventKind: "StartsUsing",
      match: { abilityId: "8E4C", source: ambrose },
      postRun: ({ event, state }) => {
        if (typeof event.y !== "number" || state.blockedCages.length === 2) {
          return undefined;
        }
        const row = Math.round(event.y);
        let lane: CageLane = "middle";
        if (row !== 0) {
          lane = row < 0 ? "north" : "south";
        }
        if (state.blockedCages.includes(lane)) {
          return undefined;
        }
        const blockedCages = [...state.blockedCages, lane];
        const next = { ...state, blockedCages };
        const safe = cageLanes.find((candidate) => !blockedCages.includes(candidate));
        if (blockedCages.length !== 2 || safe === undefined) {
          return { state: next };
        }
        const timing = { durationMs: 9000 };
        const alert = state.sawCages
          ? callout("cagesThenSpread", { ...timing, values: { safe } })
          : callout("lane." + safe, timing);
        return { state: { ...next, sawCages: true }, alerts: [alert] };
      },
    },
    {
      id: "cages-resolved",
      eventKind: "ActionEffect",
      match: { abilityId: "8E4C", source: ambrose },
      updateState: ({ state }) => ({ ...state, blockedCages: [], sawCages: true }),
    },
    {
      id: "extrasensory-field",
      eventKind: "StartsUsing",
      match: { abilityId: "8E50", source: ambrose },
      alert: callout("knockbackNorthSouth", info),
    },
    {
      id: "psychokinetic-charge",
      eventKind: "StartsUsing",
      match: { abilityId: "988F", source: ambrose },
      postRun: ({ state }) => ({
        state: { ...state, sawCharge: true },
        alerts: [callout(state.sawCharge ? "knockbackBehindThenSpread" : "knockbackBehind", info)],
      }),
    },
    {
      id: "electrolance",
      eventKind: "ActionEffect",
      match: { abilityId: "8E4D", source: ambrose },
      delayMs: 5000,
      alert: callout("avoidZigzag", { ...info, durationMs: 8000 }),
    },
    {
      id: "electrolance-assimilation",
      eventKind: "ActionEffect",
      match: { abilityId: "982A", source: "Electrolance" },
      delayMs: 4500,
      suppressMs: 10000,
      alert: callout("global.sides"),
    },
  ],
} satisfies EncounterDefinition<State>);
