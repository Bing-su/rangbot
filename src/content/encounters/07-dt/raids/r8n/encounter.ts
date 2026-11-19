import {
  type ActorReference,
  type Direction8,
  type EncounterDefinition,
  type EncounterTrigger,
  type RuleContext,
  bearingRadians,
  callout,
  defineEncounter,
  direction16,
  direction8,
  headingBearingRadians,
  inspectPositionEvidence,
  intercardinals as intercards,
  missingPositionRequest,
  responses,
  rotate16,
  rotate8,
} from "$src/content/api";
import type { PositionOutcome } from "$src/engine/input/position-query";

type State = {
  moonlightOrderKnown: boolean;
  received: number;
  cleaves: Record<string, Direction8>;
  dash: number;
};

const boss = "Howling Blade";
const reign = ["A96D", "A96E", "A90F", "A910"] as const;
const shadows = ["A97E", "A3DE", "A97F", "A3DF"] as const;
const bites = ["A97C", "A376", "A97D", "A377"] as const;
const cancelMoonlight = { triggerId: "moonlight-reset" };

function quadrant(first: Direction8 | undefined, second: Direction8 | undefined) {
  if (first === undefined || second === undefined) {
    return undefined;
  }
  const blocked = new Set([
    rotate8(first, -1),
    rotate8(first, 1),
    rotate8(second, -1),
    rotate8(second, 1),
  ]);
  const safe = intercards.filter((dir) => !blocked.has(dir));
  return safe.length === 1 ? safe[0] : undefined;
}

function queriedPoint(world: RuleContext["world"], actorId: string, query?: PositionOutcome) {
  return query?.kind === "positions"
    ? query.positions.find((point) => world.actor(actorId).matches(point.actorId))
    : undefined;
}

export const encounter = defineEncounter({
  id: "dt-raid-r8n",
  zoneId: "4EE",
  initialState: () => ({ moonlightOrderKnown: false, received: 0, cleaves: {}, dash: 0 }),
  resetOn: [{ eventKind: "ActorControl", match: { command: "4000000F" } }],
  triggers: [
    {
      id: "pursuit",
      eventKind: "StartsUsing",
      match: { abilityId: "A38E", source: boss },
      response: responses.aoe(),
    },
    {
      id: "great-divide",
      eventKind: "headMarker",
      match: { markerId: "0256" },
      response: responses.sharedTankBuster(),
    },
    {
      id: "reign-later",
      eventKind: "StartsUsing",
      match: { abilityId: reign, source: boss },
      alert: callout("inLater", { severity: "info" }),
    },
    {
      id: "reign-direction",
      eventKind: "StartsUsing",
      match: { abilityId: reign, source: boss },
      delayMs: ({ event }) => event.castTimeMs + 1200,
      capture: ({ event, nowMs, world }) => ({
        actor: world.actor(event.sourceId).reference,
        castEnd: nowMs + event.castTimeMs,
      }),
      guard: ({ event, capture, world }) =>
        world.actor(event.sourceId).matchesReference(capture.actor),
      request: ({ world, capture }) =>
        missingPositionRequest(
          world,
          [capture.actor],
          { maxAgeMs: 1200, notBeforeMs: capture.castEnd, required: "heading" },
          { maxAgeMs: 1000, timeoutMs: 1000 },
        ),
      postRun: ({ event, world, capture, query }) => {
        const evidence = inspectPositionEvidence(
          world,
          event.sourceId,
          {
            maxAgeMs: 2200,
            notBeforeMs: capture.castEnd,
            required: "heading",
          },
          query,
        );
        if (evidence.kind === "missing") {
          return { diagnostic: `position.${evidence.reason}` };
        }
        const heading = evidence.sample.heading;
        const dir = rotate16(direction16(headingBearingRadians(heading)), 8);
        return { alerts: [callout("inDirection", { severity: "info", values: { dir } })] };
      },
    } satisfies EncounterTrigger<State, { actor: ActorReference | null; castEnd: number }>,
    {
      id: "heavensearth",
      eventKind: "headMarker",
      match: { markerId: ["003E", "005D"] },
      response: responses.stack(),
    },
    {
      id: "moonlight-reset",
      eventKind: "StartsUsing",
      match: { abilityId: ["A97B", "A375"], source: boss },
      updateState: ({ state }) => ({
        ...state,
        moonlightOrderKnown: true,
        received: 0,
        cleaves: {},
        dash: 0,
      }),
    },
    {
      id: "moonlight-count",
      eventKind: "ActionEffect",
      match: { abilityId: shadows, source: "Moonlit Shadow" },
      updateState: ({ state, world }) =>
        state.moonlightOrderKnown || world.combatStart() !== undefined
          ? { ...state, moonlightOrderKnown: true, received: state.received + 1 }
          : state,
    },
    {
      id: "moonlight-quadrants",
      eventKind: "ActionEffect",
      match: { abilityId: shadows, source: "Moonlit Shadow" },
      condition: ({ state }) => state.moonlightOrderKnown && state.received <= 4,
      delayMs: 100,
      task: { cancelOn: cancelMoonlight },
      capture: ({ state, event, world }) => ({
        slot: state.received,
        actor: world.actor(event.sourceId).reference,
      }),
      guard: ({ capture, event, world }) =>
        world.actor(event.sourceId).matchesReference(capture.actor),
      request: ({ event, world }) =>
        world.actorPosition(event.sourceId, { maxAgeMs: 30000 }).kind === "available"
          ? undefined
          : { actorIds: [event.sourceId], maxAgeMs: 1000, timeoutMs: 1000 },
      postRun: ({ state, event, world, capture, query }) => {
        const sample = world.actorPosition(event.sourceId, { maxAgeMs: 30000 });
        const point =
          queriedPoint(world, event.sourceId, query) ??
          (sample.kind === "available" ? sample.observation.event : undefined);
        const bearing = point === undefined ? undefined : bearingRadians({ x: 100, y: 100 }, point);
        if (bearing === undefined) {
          return { diagnostic: "insufficientEvidence" };
        }
        const right = event.abilityId === "A97E" || event.abilityId === "A3DE";
        const cleaves = {
          ...state.cleaves,
          [String(capture.slot)]: rotate8(direction8(bearing), right ? -2 : 2),
        };
        const next = { ...state, cleaves };
        const first = quadrant(cleaves["1"], cleaves["2"]);
        const second = quadrant(cleaves["3"], cleaves["4"]);
        if (first !== undefined && second !== undefined) {
          return {
            state: next,
            alerts: [
              callout("quadrants", {
                severity: "info",
                durationMs: 10000,
                values: { first, second },
              }),
            ],
          };
        }
        if (capture.slot <= 2 && first !== undefined) {
          return {
            state: next,
            alerts: [
              callout("quadrant", { severity: "info", durationMs: 10000, values: { dir: first } }),
            ],
          };
        }
        return { state: next };
      },
    } satisfies EncounterTrigger<State, { slot: number; actor: ActorReference | null }>,
    {
      id: "moonlight-dash-count",
      eventKind: "StartsUsing",
      match: { abilityId: bites, source: "Moonlit Shadow" },
      condition: ({ state }) => state.moonlightOrderKnown,
      updateState: ({ state }) => ({ ...state, dash: state.dash + 1 }),
    },
    {
      id: "moonlight-move",
      eventKind: "StartsUsing",
      match: { abilityId: bites, source: "Moonlit Shadow" },
      condition: ({ state }) => state.dash === 2,
      task: { cancelOn: cancelMoonlight },
      delayMs: ({ event }) => event.castTimeMs,
      postRun: ({ state }) => {
        const dir = quadrant(state.cleaves["3"], state.cleaves["4"]);
        return dir === undefined
          ? { diagnostic: "insufficientEvidence" }
          : { alerts: [callout("quadrant", { severity: "info", values: { dir } })] };
      },
    },
    {
      id: "shadowchase",
      eventKind: "StartsUsing",
      match: { abilityId: ["A981", "A374"], source: boss },
      suppressMs: 1000,
      alert: callout("behind"),
    },
    {
      id: "shadowchase-rotate",
      eventKind: "StartsUsing",
      match: { abilityId: "A374", source: boss },
      suppressMs: 1000,
      delayMs: ({ event }) => event.castTimeMs,
      alert: callout("rotate", { severity: "info" }),
    },
    {
      id: "gust",
      eventKind: "headMarker",
      match: { markerId: "0178" },
      condition: ({ event, world }) => world.player.matches(event.targetId),
      response: responses.spread(),
    },
    {
      id: "ravenous-saber",
      eventKind: "StartsUsing",
      match: { abilityId: "A743", source: boss },
      response: responses.bigAoe({ durationMs: 7000 }),
    },
    {
      id: "weal-lines",
      eventKind: "StartsUsing",
      match: { abilityId: "A989", source: "Wolf of Stone" },
      suppressMs: 1000,
      alert: callout("lines"),
    },
    {
      id: "tracking-tremors",
      eventKind: "StartsUsing",
      match: { abilityId: "A4E2", source: boss },
      alert: callout("stackFive", { severity: "info", durationMs: 10000 }),
    },
    {
      id: "weal-cardinals",
      eventKind: "StartsUsing",
      match: { abilityId: "A98D", source: "Wolf of Stone" },
      suppressMs: 1000,
      alert: callout("cardinals"),
    },
  ],
} satisfies EncounterDefinition<State>);
