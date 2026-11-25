import {
  type EncounterDefinition,
  callout,
  defineEncounter,
  isYou,
  responses,
} from "$src/content/api";

import { addTriggers } from "./adds";
import { carTriggers } from "./cars";
import { hailTriggers } from "./hail";
import type { Phase, State } from "./state";

const laterStage = new Map<string, Phase>([
  ["B246", "adds"],
  ["B24C", "car3"],
  ["B283", "car3"],
  ["B284", "car4"],
  ["B285", "car5"],
  ["B286", "car6"],
]);
const nextCar = new Map<Phase, Phase>([
  ["car3", "car4"],
  ["car4", "car5"],
  ["car5", "car6"],
]);

const thirdRailBaits = [
  "train/restored/third-rail-bait-5710",
  "train/restored/third-rail-bait-6498",
  "train/restored/third-rail-bait-7022",
  "train/restored/third-rail-bait-7335",
  "train/restored/third-rail-bait-8093",
  "train/restored/third-rail-bait-8754",
  "train/restored/third-rail-bait-9164",
] as const;

const encounter = defineEncounter({
  id: "dt-trial-doomtrain-ex",
  zoneId: "51C",
  initialState: (): State => ({
    phase: "car1",
    stored: null,
    turretSide: null,
    car2Count: 0,
    car6Count: 0,
    psychokinesisCount: 0,
    train: null,
    trainDirection: null,
    cleaveOnMe: false,
    hailActorId: null,
    findingHailActor: false,
    hailLanding: "N",
    hailMoves: 4,
    hailArmed: true,
  }),
  triggers: [
    {
      id: "third-rail-bait",
      on: { kind: "timelineCue", eventId: thirdRailBaits, beforeMs: 2000 },
      alert: callout("global.baitPuddles", { severity: "info" }),
    },
    {
      id: "car-transfer-opening",
      eventKind: "StartsUsing",
      match: { abilityId: "B237" },
      updateState: ({ state }) => {
        if (state.phase === "car1") {
          return { ...state, phase: "car2" };
        }
        return state.phase === "car2" ? { ...state, phase: "car3" } : state;
      },
    },
    {
      id: "adds-entry",
      eventKind: "StartsUsing",
      match: { abilityId: "B246" },
      updateState: ({ state }) => ({ ...state, phase: "adds" }),
    },
    {
      id: "later-stage",
      eventKind: "ActionEffect",
      match: { abilityId: ["B246", "B24C", "B283", "B284", "B285", "B286"] },
      updateState: ({ state, event }) => ({
        ...state,
        phase: laterStage.get(event.abilityId) ?? state.phase,
      }),
    },
    {
      id: "car-transfer-late",
      eventKind: "StartsUsing",
      match: { abilityId: "B28F" },
      updateState: ({ state }) => ({ ...state, phase: nextCar.get(state.phase) ?? state.phase }),
    },
    {
      id: "third-rail-move",
      eventKind: "ActionEffect",
      match: { abilityId: "B261" },
      alert: callout("global.move"),
    },
    {
      id: "later-tankbusters",
      eventKind: "headMarker",
      match: { markerId: "0157" },
      condition: (context) =>
        isYou(context) && (context.state.phase === "car3" || context.state.phase === "car4"),
      response: responses.tankBuster(),
    },
    {
      id: "three-towers",
      eventKind: "StartsUsing",
      match: { abilityId: "B250" },
      alert: callout("threeTowers", { severity: "info", durationMs: 15000 }),
    },
    {
      id: "four-towers",
      eventKind: "StartsUsing",
      match: { abilityId: "B284" },
      updateState: ({ state }) => ({ ...state, hailActorId: null, findingHailActor: false }),
      alert: callout("fourTowers", { severity: "info", durationMs: 17100 }),
    },
    {
      id: "five-towers",
      eventKind: "StartsUsing",
      match: { abilityId: "B285" },
      alert: callout("fiveTowers", { severity: "info", durationMs: 17500 }),
    },
    {
      id: "final-towers",
      eventKind: "StartsUsing",
      match: { abilityId: "B286" },
      alert: callout("finalTowers", { severity: "info", durationMs: 11000 }),
    },
    {
      id: "headlight",
      eventKind: "StartsUsing",
      match: { abilityId: "B27A" },
      alert: callout("downThenUp", { severity: "info", durationMs: 9600 }),
    },
    {
      id: "thunderous-breath",
      eventKind: "StartsUsing",
      match: { abilityId: "B277" },
      alert: callout("upThenDown", { severity: "info", durationMs: 9600 }),
    },
    ...carTriggers,
    ...addTriggers,
    ...hailTriggers,
  ],
} satisfies EncounterDefinition<State>);

export { encounter };
