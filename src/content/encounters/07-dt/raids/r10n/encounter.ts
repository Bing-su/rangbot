import {
  type EncounterDefinition,
  callout,
  defineEncounter,
  directions8,
  isYou,
  onCast,
  responses,
} from "$src/content/api";
import {
  type Cardinal,
  swellAvoid,
  waveDirection,
} from "$src/content/encounters/07-dt/raids/xtremes-wave";
import { actorIdSchema } from "$src/engine/actor-id";

type State = {
  wave: Cardinal | "unknown";
  snakingCount: number | null;
  snakingStarted: boolean;
  snakeMid: "fire" | "water" | null;
};

const snakeMarkers = ["027B", "027C", "0295", "0296"] as const;
const info = { severity: "info" } as const;

function snakeDirection(
  round: number | null,
  element: "fire" | "water",
  middle: State["snakeMid"],
) {
  if (round === null) {
    return "unknown";
  }
  if (round === 3) {
    if (middle === null) {
      return "unknown";
    }
    if (element === middle) {
      return "middle";
    }
  }
  return directions8[round + (element === "fire" ? 4 : 0)] ?? "unknown";
}

export const encounter = defineEncounter({
  id: "dt-raid-r10n",
  zoneId: "52A",
  initialState: () => ({
    wave: "unknown",
    snakingCount: null,
    snakingStarted: false,
    snakeMid: null,
  }),
  resetOn: [{ eventKind: "ActorControl", match: { command: "4000000F" } }],
  triggers: [
    {
      id: "hot-impact",
      eventKind: "headMarker",
      match: { markerId: "0103" },
      response: responses.sharedTankBuster(),
    },
    {
      id: "deep-impact",
      eventKind: "headMarker",
      match: { markerId: "0158" },
      response: responses.tankBuster(),
    },
    {
      id: "pyrotation",
      eventKind: "headMarker",
      match: { markerId: "0293" },
      response: responses.stack(),
    },
    {
      id: "inferno",
      eventKind: "headMarker",
      match: { markerId: "0294" },
      condition: isYou,
      response: responses.spread(),
    },
    {
      id: "cutback",
      eventKind: "headMarker",
      match: { markerId: "0298" },
      condition: ({ event, world }) => {
        const targetId = actorIdSchema.safeParse(event.data0).data;
        return targetId?.startsWith("1") === true && targetId === world.player.id;
      },
      alert: callout("coneSpread", info),
    },
    onCast("raidwide", { abilityId: ["B582", "B57E"], source: "Red Hot" }, responses.aoe()),
    {
      id: "wave",
      eventKind: "Tether",
      match: { source: "Deep Blue", id: "0174" },
      delayMs: 100,
      postRun: ({ event, state, world }) => {
        const position = world.actorPosition(event.targetId, { maxAgeMs: 30000 });
        if (position.kind !== "available") {
          return { state: { ...state, wave: "unknown" }, diagnostic: "insufficientEvidence" };
        }
        const { x, y } = position.observation.event;
        return { state: { ...state, wave: waveDirection(x, y) ?? "unknown" } };
      },
    },
    {
      id: "sick-swell",
      eventKind: "StartsUsingExtra",
      match: { id: "B593" },
      postRun: ({ event, state }) => {
        const { wave } = state;
        if (wave === "unknown") {
          return { alerts: [callout("swellUnknown", info)], diagnostic: "insufficientEvidence" };
        }
        const avoid = swellAvoid(wave, event.x, event.y);
        return { alerts: [callout("swell", { ...info, values: { wave, avoid } })] };
      },
    },
    {
      id: "deep-varial",
      eventKind: "StartsUsingExtra",
      match: { id: "B598" },
      postRun: ({ event }) => ({
        alerts: [callout(`edge.${waveDirection(event.x, event.y) ?? "unknown"}`, info)],
      }),
    },
    {
      id: "spectacular",
      eventKind: "StartsUsing",
      match: { abilityId: "B5A1", source: "Red Hot" },
      updateState: ({ state }) => (state.snakingStarted ? state : { ...state, snakingCount: -1 }),
      delayMs: ({ event }) => event.castTimeMs,
      alert: callout("spectacular"),
    },
    {
      id: "snaking-recovery",
      eventKind: "ActionEffect",
      match: { abilityId: "B5A1", source: "Red Hot" },
      condition: ({ state }) => !state.snakingStarted,
      updateState: ({ state }) => ({ ...state, snakingCount: -1 }),
    },
    {
      id: "hot-aerial",
      eventKind: "StartsUsing",
      match: { abilityId: "B58A", source: "Red Hot" },
      alert: callout("towers", { ...info, durationMs: 12000 }),
    },
    {
      id: "steam-burst",
      eventKind: "ActorControlExtra",
      match: { category: "0197", param1: "11D4" },
      condition: ({ event }) => /^4[0-9A-F]{7}$/i.test(event.id),
      suppressMs: 5000,
      alert: callout("orbs", info),
    },
    {
      id: "maelstrom",
      eventKind: "StartsUsing",
      match: { abilityId: "B59E" },
      suppressMs: 10000,
      alert: callout("dodgeCones", info),
    },
    {
      id: "firesnaking-tether",
      eventKind: "Tether",
      match: { id: "017D" },
      condition: ({ event, world }) => world.player.matches(event.sourceId),
      alert: callout("baitFire", info),
    },
    {
      id: "watersnaking-tether",
      eventKind: "Tether",
      match: { id: "017C" },
      condition: ({ event, world }) => world.player.matches(event.sourceId),
      alert: callout("baitWater", info),
    },
    {
      id: "snaking-count",
      eventKind: "headMarker",
      match: { markerId: snakeMarkers },
      suppressMs: 3000,
      updateState: ({ state, world }) => {
        const initial = !state.snakingStarted && world.combatStart() !== undefined ? -1 : null;
        const count = state.snakingCount ?? initial;
        return {
          ...state,
          snakingStarted: true,
          snakingCount: count === null || count >= 3 ? null : count + 1,
        };
      },
    },
    {
      id: "snaking-pattern",
      eventKind: "MapEffect",
      match: { location: ["06", "08"], flags: "00020001" },
      suppressMs: 9999000,
      updateState: ({ state, event }) => ({
        ...state,
        snakeMid: event.location === "06" ? "fire" : "water",
      }),
    },
    {
      id: "snaking-bait",
      eventKind: "headMarker",
      match: { markerId: snakeMarkers },
      condition: isYou,
      postRun: ({ state, event }) => {
        const element = event.markerId === "027C" || event.markerId === "0296" ? "fire" : "water";
        const dir = snakeDirection(state.snakingCount, element, state.snakeMid);
        return { alerts: [callout("snake", { ...info, values: { element, dir } })] };
      },
    },
  ],
} satisfies EncounterDefinition<State>);
