import {
  type EncounterDefinition,
  callout,
  defineEncounter,
  isYou,
  responses,
} from "$src/content/api";
import {
  type Cardinal,
  type HailMoves,
  trainCleaveDirection,
} from "$src/content/encounters/07-dt/trials/doomtrain-geometry";
import { hasCoordinate } from "$src/content/geometry";

import { hailTriggers } from "./hail";

export type State = {
  addTrainId: string | null;
  hailCar: 4 | 5 | null;
  hailLandingSide: Cardinal;
  hailMoveCount: HailMoves;
  hailActorId: string | null;
  findingHailActor: boolean;
  hailArmed: boolean;
};

const castWindow = { severity: "info", durationMs: 6700 } as const;

const encounter = defineEncounter({
  id: "dt-trial-doomtrain",
  zoneId: "51B",
  initialState: (): State => ({
    addTrainId: null,
    hailCar: null,
    hailLandingSide: "N",
    hailMoveCount: 4,
    hailActorId: null,
    findingHailActor: false,
    hailArmed: true,
  }),
  triggers: [
    {
      id: "lightning-express",
      eventKind: "StartsUsing",
      match: { abilityId: "B232" },
      alert: callout("avoidLasers", castWindow),
    },
    {
      id: "windpipe",
      eventKind: "StartsUsing",
      match: { abilityId: "B239" },
      alert: callout("drawIn", castWindow),
    },
    {
      id: "tank-cleave",
      eventKind: "headMarker",
      match: { markerId: "0157" },
      condition: isYou,
      response: responses.tankCleave(),
    },
    {
      id: "turret-side",
      eventKind: "StartsUsing",
      match: { abilityId: "B23D" },
      suppressMs: 1000,
      postRun: ({ event }) => {
        if (!hasCoordinate(event.x)) {
          return { diagnostic: "insufficientEvidence" };
        }
        return {
          alerts: [callout(event.x < 100 ? "turretsWest" : "turretsEast", { severity: "info" })],
        };
      },
    },
    {
      id: "add-train",
      eventKind: "ActorMove",
      match: { moveType: "0096" },
      suppressMs: 9999000,
      updateState: ({ state, event }) => ({ ...state, addTrainId: event.id }),
    },
    {
      id: "add-train-cleave",
      eventKind: "headMarker",
      match: { markerId: "0282" },
      condition: ({ event, world }) => world.player.matches(event.data0),
      postRun: ({ state, world, nowMs }) => {
        const position =
          state.addTrainId === null
            ? undefined
            : world.actorPosition(state.addTrainId, { maxAgeMs: 30000 });
        if (position?.kind !== "available") {
          return { diagnostic: "insufficientEvidence" };
        }
        const { event, elapsedMs } = position.observation;
        // The source estimates the normal train's speed and marker-to-hit rotation.
        const direction = trainCleaveDirection(event, nowMs - elapsedMs, {
          angle: 2.022,
          radiansPerMs: 0.000367,
        });
        if (direction === undefined) {
          return { diagnostic: "insufficientEvidence" };
        }
        return {
          alerts: [
            callout("addTrainCleave", {
              values: { direction },
              durationMs: 7600,
              countdownMs: 7600,
            }),
          ],
        };
      },
    },
    {
      id: "derailment-siege",
      eventKind: "StartsUsing",
      match: { abilityId: "B250" },
      alert: callout("towersThenPlatform", { severity: "info", durationMs: 19700 }),
    },
    {
      id: "headlight",
      eventKind: "StartsUsing",
      match: { abilityId: "B244" },
      alert: callout("down", castWindow),
    },
    {
      id: "thunderous-breath",
      eventKind: "StartsUsing",
      match: { abilityId: "B242" },
      alert: callout("up", castWindow),
    },
    {
      id: "shockwave",
      eventKind: "ActionEffect",
      match: { abilityId: "B24E" },
      delayMs: 2700,
      response: responses.aoe(),
    },
    {
      id: "unlimited-express",
      eventKind: "StartsUsing",
      match: { abilityId: "B237" },
      delayMs: 2700,
      response: responses.aoe(),
    },
    {
      id: "battering-arms",
      eventKind: "StartsUsing",
      match: { abilityId: "B9A9" },
      alert: callout("threeTowers", { severity: "info", durationMs: 9100 }),
    },
    ...hailTriggers,
  ],
} satisfies EncounterDefinition<State>);

export { encounter };
