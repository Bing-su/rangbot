import { type EncounterDefinition, callout, defineEncounter, responses } from "$src/content/api";

import { type State, initialState, observeSphere, safeSpots } from "./sand-spheres";
import { type Tempest, tempestPose, tempestWarning } from "./tempest";

const boss = "Ttokrrone";
const sandspouts = new Map<string, { away: string; blockedMiddle?: "front" | "back" }>([
  ["91C1", { away: "front", blockedMiddle: "front" }],
  ["91C2", { away: "rear", blockedMiddle: "back" }],
  ["91C3", { away: "rightFlank" }],
  ["91C4", { away: "leftFlank" }],
]);
const tempestIds = ["91D3", "91D4", "91D5", "91D6"] as const;
const tempests = new Map<string, Tempest>([
  ["91D3", { range: "out" }],
  ["91D4", { range: "in" }],
  ["91D5", { range: "in", flank: "right" }],
  ["91D6", { range: "in", flank: "left" }],
]);

function logClock(time: string): string {
  if (time.startsWith("[")) {
    return time.slice(1, -1);
  }
  const fraction = time.match(/\.(\d+)/)?.[1] ?? "";
  return `${time.slice(11, 19)}.${fraction.padEnd(3, "0").slice(0, 3)}`;
}

function sameCastTime(first: string, second: string): boolean {
  if (!first.startsWith("[") && !second.startsWith("[")) {
    return Date.parse(first) === Date.parse(second);
  }
  // Native extensions use the same host-local clock as the ACT line, with millisecond precision.
  return logClock(first) === logClock(second);
}

export const encounter = defineEncounter({
  id: "dt-hunt-ttokrrone",
  zoneId: "4A6",
  initialState,
  rootActor: (event) =>
    event.kind === "StartsUsing" && event.abilityId !== "994D" && event.abilityId !== "994E"
      ? event.sourceId
      : undefined,
  triggers: [
    {
      id: "sandspout",
      eventKind: "StartsUsing",
      match: { abilityId: ["91C1", "91C2", "91C3", "91C4"], source: boss },
      postRun: ({ state, event }) => {
        const cast = sandspouts.get(event.abilityId);
        if (cast === undefined) {
          return {};
        }
        const fallback = callout("sandspout", {
          severity: "info",
          durationMs: 6000,
          values: { away: cast.away },
        });
        const pattern = state.patterns[state.nextPattern];
        const rotated = event.abilityId !== "91C1";
        if (pattern === undefined) {
          return { state: { ...state, rotated }, alerts: [fallback] };
        }
        const next = { ...state, nextPattern: state.nextPattern + 1, rotated };
        const spot = safeSpots[pattern].find(
          ({ end, flank }) => flank !== "middle" || end !== cast.blockedMiddle,
        );
        if (spot === undefined) {
          return { state: next, diagnostic: "insufficientEvidence", alerts: [fallback] };
        }
        return {
          state: next,
          alerts: [
            callout(spot.flank === "middle" ? "sandspoutEnd" : "sandspoutCorner", {
              durationMs: 6000,
              values: spot,
            }),
          ],
        };
      },
    },
    {
      id: "desert-tempest-extra",
      eventKind: "StartsUsingExtra",
      match: { id: tempestIds },
      updateState: ({ state, event: { sourceId, id, time, x, y, heading }, nowMs }) => ({
        ...state,
        tempestExtra: { sourceId, id, time, x, y, heading, receivedAtMs: nowMs },
      }),
    },
    {
      id: "desert-tempest",
      eventKind: "StartsUsing",
      match: { abilityId: tempestIds, source: boss },
      postRun: ({ state, event, world, nowMs }) => {
        const cast = tempests.get(event.abilityId);
        if (cast === undefined) {
          return {};
        }
        const pattern = state.patterns[state.nextPattern] ?? "unknown";
        const extra = state.tempestExtra;
        let pose = tempestPose(event);
        if (
          pose === undefined &&
          extra?.id === event.abilityId &&
          nowMs - extra.receivedAtMs <= 1000 &&
          sameCastTime(extra.time, event.time)
        ) {
          const caster = world.actor(event.sourceId);
          const selfCast =
            caster.matches(event.targetId) || world.actor(event.targetId).id === undefined;
          if (selfCast && caster.matches(extra.sourceId)) {
            pose = tempestPose(extra);
          }
        }
        return {
          state: { ...state, nextPattern: state.nextPattern + 1, tempestExtra: null },
          alerts: [tempestWarning(cast, safeSpots[pattern], pose, state.rotated)],
        };
      },
    },
    {
      id: "touchdown",
      eventKind: "StartsUsing",
      match: { abilityId: "91DB", source: boss },
      response: responses.aoe(),
      updateState: initialState,
    },
    {
      id: "dustdevil",
      eventKind: "StartsUsing",
      match: { abilityId: ["91C9", "91C5", "91CA", "91C6"], source: boss },
      suppressMs: 1000,
      postRun: ({ event }) => ({
        alerts: [
          callout("stayOutsideHitbox", { durationMs: 16000 }),
          {
            messageKey:
              event.abilityId === "91C9" || event.abilityId === "91C5"
                ? "rotatingFront"
                : "rotatingRear",
            severity: "info",
            durationMs: 16000,
          },
        ],
      }),
    },
    {
      id: "landswallow",
      eventKind: "StartsUsing",
      match: { abilityId: "96F2", source: boss },
      alert: callout("dash", { severity: "info", durationMs: 15000 }),
    },
    {
      id: "sandburst",
      eventKind: "StartsUsing",
      match: { abilityId: ["994D", "994E"], source: "Sand Sphere" },
      delayMs: ({ event }) => (event.abilityId === "994E" ? 0 : 2000),
      suppressMs: 1000,
      alert: callout("avoidSpheres", { severity: "info", durationMs: 5000 }),
    },
    {
      id: "summoning-sands",
      eventKind: "StartsUsingExtra",
      match: { id: "96F7" },
      updateState: ({ state, event, nowMs }) => observeSphere(state, event.x, event.y, nowMs),
    },
  ],
} satisfies EncounterDefinition<State>);
