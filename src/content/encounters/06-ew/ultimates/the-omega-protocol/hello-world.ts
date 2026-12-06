import { beforeEffectExpires, callout, isYou, onCast } from "$src/content/api";
import { omit, sortBy } from "es-toolkit";

import { type State, type Target, type Triggers, omega } from "./state";

type Color = "red" | "blue";
const rotEffects = ["D65", "DC6"] as const;
type Cannon = "spread" | "stack";
type Regression = "local" | "remote";
export type HelloWorldState = {
  cannonFodder: Readonly<Record<string, Cannon>>;
  defamationTargets: readonly string[];
  smellRot: Readonly<Record<string, Color>>;
  defamationColor: Color | null;
  bugRot: Readonly<Record<string, Color>>;
  tether: Readonly<Record<string, Regression>>;
  latentDefect: number;
  brokenPatches: number;
  monitors: readonly Target[];
  cannonStacks: readonly Target[];
};

export const initialHelloWorld = (): HelloWorldState => ({
  cannonFodder: {},
  defamationTargets: [],
  smellRot: {},
  defamationColor: null,
  bugRot: {},
  tether: {},
  latentDefect: 0,
  brokenPatches: 0,
  monitors: [],
  cannonStacks: [],
});

function updateHello(state: Readonly<State>, patch: Partial<HelloWorldState>): State {
  return { ...state, helloWorld: { ...state.helloWorld, ...patch } };
}

function uniqueTargets(previous: readonly Target[], current: Target) {
  return [...previous.filter(({ id }) => id !== current.id), current];
}

function rotColor(effectId: string): Color {
  return effectId === "D65" ? "blue" : "red";
}

export const helloWorldTriggers: Triggers = [
  {
    id: "sniper-fodder-collect",
    eventKind: "GainsEffect",
    match: { effectId: ["D61", "D62"] },
    updateState: ({ state, event }) =>
      updateHello(state, {
        cannonFodder: {
          ...state.helloWorld.cannonFodder,
          [event.targetId]: event.effectId === "D61" ? "spread" : "stack",
        },
      }),
  },
  {
    id: "spread-sniper-fodder",
    eventKind: "GainsEffect",
    match: { effectId: "D61" },
    condition: isYou,
    alert: callout("global.spread", { severity: "info", durationMs: 15000 }),
  },
  {
    id: "stack-sniper-fodder",
    eventKind: "GainsEffect",
    match: { effectId: "D62" },
    delayMs: 500,
    suppressMs: 1000,
    postRun: ({ state, world }) => {
      const id = world.player.id;
      const fodder = state.helloWorld.cannonFodder;
      const marking = id === undefined ? undefined : fodder[id];
      if (id === undefined || marking === "spread") {
        return {};
      }
      const assignments = Object.values(fodder);
      // Four spreads and two stacks account for every marked player.
      const allMarkedSeen =
        assignments.filter((value) => value === "spread").length === 4 &&
        assignments.filter((value) => value === "stack").length === 2;
      if (marking === undefined && !allMarkedSeen) {
        return { diagnostic: "insufficientEvidence" };
      }
      const roster = world.partyRoster()?.event.party ?? [];
      const others = roster.flatMap(({ id: actorId, name, inParty }) =>
        inParty && name !== null && !world.player.matches(actorId) ? [{ id: actorId, name }] : [],
      );
      const partner = others.find((target) => fodder[target.id] === marking)?.name;
      const opposite = marking === "stack" ? undefined : "stack";
      const opposites = allMarkedSeen
        ? others.filter((target) => fodder[target.id] === opposite)
        : [];
      const [first, second] = sortBy(opposites, ["name"]).map(({ name }) => name);
      const options = { durationMs: 15000 };
      const stack =
        first === undefined || second === undefined
          ? callout("global.stackMarker", options)
          : callout(marking === "stack" ? "sniperStack" : "unmarkedSniperStack", {
              ...options,
              values: { first, second },
            });
      return {
        alerts: [
          stack,
          ...(partner === undefined
            ? []
            : [
                callout("sniperStackPartner", {
                  ...options,
                  severity: "info",
                  values: { player: partner },
                }),
              ]),
        ],
      };
    },
  },
  {
    id: "code-smell",
    eventKind: "GainsEffect",
    match: { effectId: ["D6D", "D6E", "D6F"] },
    updateState: ({ state, event }) => {
      if (event.effectId === "D6D") {
        return updateHello(state, {
          defamationTargets: [...new Set([...state.helloWorld.defamationTargets, event.targetId])],
        });
      }
      const color = event.effectId === "D6E" ? "red" : "blue";
      return updateHello(state, {
        smellRot: { ...state.helloWorld.smellRot, [event.targetId]: color },
      });
    },
  },
  {
    id: "defamation-color",
    eventKind: "GainsEffect",
    match: { effectId: "D6D" },
    delayMs: 500,
    suppressMs: 1000,
    postRun: ({ state }) => {
      const colors = new Set(
        state.helloWorld.defamationTargets.flatMap((id) => {
          const color = state.helloWorld.smellRot[id];
          return color === undefined ? [] : [color];
        }),
      );
      const color = colors.size === 1 ? [...colors][0] : undefined;
      return {
        state: updateHello(state, { defamationColor: color ?? null }),
        alerts: [callout(`defamation.${color ?? "unknown"}`, { severity: "info" })],
      };
    },
  },
  {
    id: "latent-defect-tower",
    eventKind: "StartsUsing",
    match: { abilityId: "7B6F", source: omega },
    postRun: ({ state, world }) => {
      const color =
        world.player.id === undefined ? undefined : state.helloWorld.bugRot[world.player.id];
      if (color === undefined) {
        return {};
      }
      const { defamationColor } = state.helloWorld;
      if (defamationColor === null) {
        return { diagnostic: "insufficientEvidence" };
      }
      const key = color === defamationColor ? "towerDefamation" : "towerStack";
      return { alerts: [callout(key, { severity: "info", values: { color } })] };
    },
  },
  {
    id: "rot-collector",
    eventKind: "GainsEffect",
    match: { effectId: rotEffects },
    updateState: ({ state, event }) =>
      updateHello(state, {
        bugRot: {
          ...state.helloWorld.bugRot,
          [event.targetId]: rotColor(event.effectId),
        },
      }),
  },
  {
    id: "rot-loss",
    eventKind: "LosesEffect",
    match: { effectId: rotEffects },
    updateState: ({ state, event }) => {
      const { bugRot } = state.helloWorld;
      if (bugRot[event.targetId] !== rotColor(event.effectId)) {
        return state;
      }
      return updateHello(state, { bugRot: omit(bugRot, [event.targetId]) });
    },
  },
  {
    id: "rot-pass-or-get",
    eventKind: "ActionEffect",
    match: { abilityId: ["7B5F", "7B60"], source: omega },
    condition: ({ state }) => state.helloWorld.latentDefect < 3,
    suppressMs: 1000,
    postRun: ({ state, world }) => {
      const hasRot =
        world.player.id !== undefined && state.helloWorld.bugRot[world.player.id] !== undefined;
      return {
        state: updateHello(state, { bugRot: {}, latentDefect: state.helloWorld.latentDefect + 1 }),
        alerts: [hasRot ? callout("passRot", { severity: "info" }) : callout("getRot")],
      };
    },
  },
  {
    id: "latent-defect-tether",
    eventKind: "GainsEffect",
    match: { effectId: ["D71", "DAF"] },
    condition: isYou,
    delayMs: beforeEffectExpires(8750),
    postRun: ({ event, state }) => {
      const defamation = state.helloWorld.defamationColor;
      if (defamation === null) {
        return {};
      }
      const stack = defamation === "red" ? "blue" : "red";
      if (event.effectId === "D71") {
        return { alerts: [callout("farTowerTether", { values: { color: stack } })] };
      }
      const final = event.durationMs >= 80000;
      return {
        alerts: [
          callout(final ? "finalTowerTether" : "nearTowerTether", {
            values: { color: final ? stack : defamation },
          }),
        ],
      };
    },
  },
  {
    id: "regression-collector",
    eventKind: "GainsEffect",
    match: { effectId: ["DC9", "DCA"] },
    updateState: ({ event, state }) =>
      updateHello(state, {
        tether: {
          ...state.helloWorld.tether,
          [event.targetId]: event.effectId === "DC9" ? "local" : "remote",
        },
      }),
  },
  {
    id: "regression-break",
    eventKind: "GainsEffect",
    match: { effectId: ["DC9", "DCA"] },
    condition: isYou,
    delayMs: beforeEffectExpires(6000),
    postRun: ({ state, event }) => {
      const { brokenPatches, tether } = state.helloWorld;
      const type = tether[event.targetId];
      return (brokenPatches % 2 === 1 && type === "local") ||
        (brokenPatches === 7 && type === "remote")
        ? { alerts: [callout("breakTether")] }
        : {};
    },
  },
  {
    id: "regression-cleanup",
    eventKind: "LosesEffect",
    match: { effectId: ["DC9", "DCA"] },
    updateState: ({ state, event }) =>
      updateHello(state, { tether: omit(state.helloWorld.tether, [event.targetId]) }),
  },
  {
    id: "regression-break-counter",
    eventKind: "GainsEffect",
    match: { effectId: "DBC" },
    suppressMs: 1000,
    updateState: ({ state }) =>
      updateHello(state, { brokenPatches: state.helloWorld.brokenPatches + 1 }),
    delayMs: ({ event }) => event.durationMs,
    postRun: ({ state }) =>
      state.helloWorld.brokenPatches === 8
        ? { state: updateHello(state, { brokenPatches: 0 }) }
        : {},
  },
  {
    id: "rot-expiry-spread",
    eventKind: "GainsEffect",
    match: { effectId: rotEffects },
    condition: isYou,
    delayMs: beforeEffectExpires(3000),
    postRun: ({ event, state }) => ({
      state: updateHello(state, { bugRot: omit(state.helloWorld.bugRot, [event.targetId]) }),
      alerts: [callout("global.spread", { severity: "info" })],
    }),
  },
  onCast("east-monitor", { abilityId: "7B6B", source: omega }, callout("eastMonitor")),
  onCast("west-monitor", { abilityId: "7B6C", source: omega }, callout("westMonitor")),
  {
    id: "monitor-players",
    eventKind: "GainsEffect",
    match: { effectId: ["D7C", "D7D"] },
    postRun: ({ event, world, state }) => {
      const monitors = uniqueTargets(state.helloWorld.monitors, {
        id: event.targetId,
        name: event.target,
      });
      if (monitors.length !== 3) {
        return { state: updateHello(state, { monitors }) };
      }
      const next = updateHello(state, { monitors: [] });
      if (!monitors.some(({ id }) => world.player.matches(id))) {
        return { state: next, alerts: [callout("unmarked", { severity: "info" })] };
      }
      const [first, second] = sortBy(
        monitors.filter(({ id }) => !world.player.matches(id)),
        ["name"],
      ).map(({ name }) => name);
      return first === undefined || second === undefined
        ? { state: next }
        : { state: next, alerts: [callout("monitorPartners", { values: { first, second } })] };
    },
  },
  {
    id: "wave-cannon-stack-collector",
    eventKind: "ActionEffect",
    match: { abilityId: "5779", source: omega },
    updateState: ({ state, event }) =>
      updateHello(state, {
        cannonStacks: uniqueTargets(state.helloWorld.cannonStacks, {
          id: event.targetId,
          name: event.target,
        }),
      }),
  },
  {
    id: "wave-cannon-stacks",
    eventKind: "ActionEffect",
    match: { abilityId: "5779", source: omega },
    delayMs: 300,
    suppressMs: 1000,
    postRun: ({ state, world }) => {
      const targets = sortBy(state.helloWorld.cannonStacks, ["name"]);
      const [first, second] = targets;
      const next = updateHello(state, { cannonStacks: [] });
      if (targets.length !== 2 || first === undefined || second === undefined) {
        return { state: next };
      }
      if (world.player.matches(first.id) || world.player.matches(second.id)) {
        const other = world.player.matches(first.id) ? second : first;
        return {
          state: next,
          alerts: [callout("waveStackSelf", { values: { player: other.name } })],
        };
      }
      return {
        state: next,
        alerts: [
          callout("waveStacks", {
            severity: "info",
            values: { first: first.name, second: second.name },
          }),
        ],
      };
    },
  },
];
