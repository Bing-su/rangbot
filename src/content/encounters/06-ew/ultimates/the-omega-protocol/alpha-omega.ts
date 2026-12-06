import {
  type RuleContext,
  bearingRadians,
  callout,
  direction8,
  onCast,
  rotate8,
} from "$src/content/api";

import { type Definition, type State, alphaOmega } from "./state";

// Each Cosmo Arrow lasts 14 seconds and the next one opens over a minute later.
const cosmoArrowDurationMs = 14000;

export type AlphaOmegaState = {
  arrowCasters: readonly string[];
  lastArrowCastMs: number | null;
  arrowInsideFirst: boolean | null;
  nextArrowDodge: number;
  latestFlareCasts: { atMs: number; casters: readonly string[] } | null;
};

export const initialAlphaOmega = (): AlphaOmegaState => ({
  arrowCasters: [],
  lastArrowCastMs: null,
  arrowInsideFirst: null,
  nextArrowDodge: 0,
  latestFlareCasts: null,
});

function updateAlpha(state: Readonly<State>, patch: Partial<AlphaOmegaState>): State {
  return { ...state, alphaOmega: { ...state.alphaOmega, ...patch } };
}

function currentArrowRound(state: Readonly<AlphaOmegaState>, nowMs: number): AlphaOmegaState {
  if (state.lastArrowCastMs !== null && nowMs - state.lastArrowCastMs < cosmoArrowDurationMs) {
    return state;
  }
  return {
    ...state,
    arrowCasters: [],
    lastArrowCastMs: null,
    arrowInsideFirst: null,
    nextArrowDodge: 0,
  };
}

type FlareState = RuleContext<"StartsUsing">["localState"];

function collectFlare(state: FlareState, caster: string): FlareState {
  if (state.firstCaster === undefined) {
    return { firstCaster: caster };
  }
  if (state.secondCaster === undefined && state.firstCaster !== caster) {
    return { ...state, secondCaster: caster };
  }
  return state;
}

const cannonCues = [
  "alpha-omega/main/wave-cannon-1-12360",
  "alpha-omega/main/wave-cannon-1-12699",
] as const;
const galeCues = [
  "alpha-omega/main/flash-gale-1-11728",
  "alpha-omega/main/flash-gale-1-12070",
  "alpha-omega/main/flash-gale-1-12493",
  "alpha-omega/main/flash-gale-1-12832",
  "alpha-omega/main/flash-gale-1-13201",
] as const;

export const alphaOmegaTriggers = [
  {
    id: "flash-gale-tank-autos",
    on: { kind: "timelineCue", eventId: galeCues, beforeMs: 5500 },
    alert: callout("tankAutos", { severity: "info" }),
  },
  {
    id: "wave-cannon-protean",
    on: { kind: "timelineCue", eventId: cannonCues, beforeMs: 6000 },
    alert: callout("protean", { durationMs: 5000 }),
  },
  onCast(
    "alpha-cosmo-memory",
    { abilityId: "7BA1", source: alphaOmega },
    callout("tankLimit", { severity: "alarm" }),
    {
      condition: ({ world }) => world.player.isRole("tank"),
    },
  ),
  {
    id: "cosmo-arrow-open",
    eventKind: "ActionEffect",
    match: { abilityId: "7BA2", source: alphaOmega },
    updateState: ({ state, nowMs }) => ({
      ...state,
      alphaOmega: currentArrowRound(state.alphaOmega, nowMs),
    }),
  },
  {
    id: "cosmo-arrow-casters",
    eventKind: "StartsUsing",
    match: { abilityId: "7BA3" },
    updateState: ({ state, event, nowMs }) => {
      const round = currentArrowRound(state.alphaOmega, nowMs);
      return {
        ...state,
        alphaOmega: {
          ...round,
          lastArrowCastMs: nowMs,
          arrowCasters: [...new Set([...round.arrowCasters, event.sourceId])],
        },
      };
    },
  },
  {
    id: "cosmo-arrow-first",
    eventKind: "StartsUsing",
    match: { abilityId: "7BA3" },
    delayMs: 100,
    suppressMs: 5000,
    postRun: ({ state }) => {
      const inside = state.alphaOmega.arrowCasters.length === 2;
      return {
        state: updateAlpha(state, { arrowInsideFirst: inside, nextArrowDodge: 1 }),
        alerts: [
          callout(inside ? "arrowInFirst" : "arrowOutFirst", {
            severity: "info",
            durationMs: 7000,
          }),
        ],
      };
    },
  },
  {
    id: "cosmo-arrow-wait",
    eventKind: "ActionEffect",
    match: { abilityId: "7BA3" },
    condition: ({ state }) => state.alphaOmega.arrowInsideFirst !== null,
    suppressMs: 5000,
    postRun: ({ state }) => ({
      alerts: [
        callout(state.alphaOmega.arrowInsideFirst === true ? "arrowInWait" : "arrowOutWait", {
          severity: "info",
        }),
      ],
    }),
  },
  {
    id: "cosmo-arrow-dodges",
    eventKind: "ActionEffect",
    match: { abilityId: "7BA4", source: alphaOmega },
    condition: ({ state }) => state.alphaOmega.arrowInsideFirst !== null,
    suppressMs: 1000,
    postRun: ({ state }) => {
      const round = state.alphaOmega.nextArrowDodge + 1;
      const inside = state.alphaOmega.arrowInsideFirst === true;
      let key: string | undefined;
      if (inside) {
        if (round === 3) {
          key = "arrowOutWait";
        }
        if (round === 5) {
          key = "arrowMoveAway";
        }
        if (round === 6) {
          key = "global.getIn";
        }
      } else {
        if (round === 3 || round === 5) {
          key = "global.getIn";
        }
        if (round === 4) {
          key = "arrowSidesOut";
        }
      }
      return {
        state: updateAlpha(
          state,
          round === 7
            ? { nextArrowDodge: 0, arrowCasters: [], lastArrowCastMs: null, arrowInsideFirst: null }
            : { nextArrowDodge: round },
        ),
        alerts:
          key === undefined
            ? []
            : [
                callout(key, {
                  severity: "info",
                  durationMs: round === 3 && inside ? 5000 : 3000,
                }),
              ],
      };
    },
  },
  {
    id: "cosmo-dive",
    eventKind: "StartsUsing",
    match: { abilityId: "7BA6", source: alphaOmega },
    postRun: ({ world }) => ({
      alerts: [
        callout(world.player.isRole("tank") ? "cosmoDiveTank" : "cosmoDiveParty", {
          durationMs: 5000,
        }),
      ],
    }),
  },
  onCast("unlimited-wave-cannon", { abilityId: "7BAC", source: alphaOmega }, callout("baitMiddle")),
  {
    id: "unlimited-wave-cannon-casters",
    eventKind: "StartsUsing",
    match: { abilityId: "7BAD", source: alphaOmega },
    updateState: ({ state, event, nowMs }) => {
      const latest = state.alphaOmega.latestFlareCasts;
      const casters = latest?.atMs === nowMs ? latest.casters : [];
      return updateAlpha(state, {
        latestFlareCasts: { atMs: nowMs, casters: [...casters, event.sourceId] },
      });
    },
  },
  {
    id: "unlimited-wave-cannon-dodges",
    eventGroup: "waveCannon",
    round: { startOn: "unlimited-wave-cannon" },
    events: {
      StartsUsing: [
        {
          match: { abilityId: "7BAD", source: alphaOmega },
          preRun: ({ event, localState }) => collectFlare(localState, event.sourceId),
        },
        {
          match: { abilityId: "7BAC", source: alphaOmega },
          preRun: ({ state, nowMs, localState }) => {
            const latest = state.alphaOmega.latestFlareCasts;
            // The first flare can be received just before its opener at the same timestamp.
            let collected = localState;
            if (latest?.atMs === nowMs) {
              for (const caster of latest.casters) {
                collected = collectFlare(collected, caster);
              }
            }
            return collected;
          },
          delayMs: 1500,
          request: ({ localState }) => {
            const { firstCaster, secondCaster } = localState;
            if (firstCaster === undefined || secondCaster === undefined) {
              return undefined;
            }
            // These invisible casters can have inaccurate coordinates in the cast logs.
            return {
              actorIds: [String(firstCaster), String(secondCaster)],
              maxAgeMs: 1000,
              timeoutMs: 500,
            };
          },
          postRun: ({ localState, query }) => {
            const { firstCaster, secondCaster } = localState;
            const positions = query?.kind === "positions" ? query.positions : [];
            const first = positions.find(({ actorId }) => actorId === firstCaster);
            const second = positions.find(({ actorId }) => actorId === secondCaster);
            if (first === undefined || second === undefined) {
              return { diagnostic: "waveCannon.positions" };
            }
            const center = { x: 100, y: 100 };
            const startBearing = bearingRadians(center, first);
            const followBearing = bearingRadians(center, second);
            if (startBearing === undefined || followBearing === undefined) {
              return { diagnostic: "waveCannon.positions" };
            }
            const clockwise = Math.sin(followBearing - startBearing);
            // Collinear origins do not identify the rotation.
            if (Math.abs(clockwise) < 0.001) {
              return { diagnostic: "waveCannon.rotation" };
            }
            const start = rotate8(direction8(startBearing), clockwise > 0 ? -1 : 1);
            return {
              alerts: [
                callout("flareDodge", {
                  severity: "info",
                  durationMs: 10600,
                  values: { start, rotation: clockwise > 0 ? "clockwise" : "counterclockwise" },
                }),
              ],
            };
          },
        },
      ],
    },
  },
  {
    id: "wave-cannon-wild-charge",
    eventKind: "StartsUsing",
    match: { abilityId: "7BA9", source: alphaOmega },
    delayMs: 5000,
    alert: callout("lineCharge"),
  },
  onCast("cosmo-meteor", { abilityId: "7BB0", source: alphaOmega }, callout("baitMiddle")),
] satisfies NonNullable<Definition["triggers"]>;
