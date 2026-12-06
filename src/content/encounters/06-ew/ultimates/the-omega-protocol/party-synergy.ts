import {
  callout,
  matchTable,
  memoryNpcId,
  memoryNumber,
  onCast,
  responses,
} from "$src/content/api";
import { omit, sortBy } from "es-toolkit";

import { type State, type Target, type Triggers, markerId, omega, omegaM } from "./state";

type Glitch = "mid" | "remote";
type Symbol = "circle" | "triangle" | "square" | "cross";
type Clone = { kind: "male" | "female"; weapon: number | null };
export type PartySynergyState = {
  glitch: Glitch | null;
  partners: Readonly<Record<string, Target & { symbol: Symbol }>>;
  stack: readonly Target[];
  clones: Readonly<Record<string, Clone>>;
};

export const initialPartySynergy = (): PartySynergyState => ({
  glitch: null,
  partners: {},
  stack: [],
  clones: {},
});

const symbols = matchTable("markerId", [
  ["01A0", "circle"],
  ["01A1", "triangle"],
  ["01A2", "square"],
  ["01A3", "cross"],
]);

const eyes = matchTable("location", [
  ["01", "N"],
  ["02", "NE"],
  ["03", "E"],
  ["04", "SE"],
  ["05", "S"],
  ["06", "SW"],
  ["07", "W"],
  ["08", "NW"],
]);

function updatePartySynergy(state: Readonly<State>, patch: Partial<PartySynergyState>): State {
  return { ...state, partySynergy: { ...state.partySynergy, ...patch } };
}

function cloneKind(npc: string | undefined): Clone["kind"] | undefined {
  if (npc === "3D62") {
    return "male";
  }
  if (npc === "3D63") {
    return "female";
  }
  return undefined;
}

export const synergyTriggers: Triggers = [
  {
    id: "glitch-collector",
    eventKind: "GainsEffect",
    match: { effectId: ["D63", "D64"] },
    suppressMs: 10000,
    updateState: ({ event, state }) =>
      updatePartySynergy(state, { glitch: event.effectId === "D63" ? "mid" : "remote" }),
  },
  {
    id: "synergy-marker-collector",
    eventKind: "headMarker",
    updateState: ({ event, state }) => {
      const symbol = symbols.get(markerId(event.markerId, state.markerOffset));
      if (symbol === undefined) {
        return state;
      }
      const target = { id: event.targetId, name: event.target, symbol };
      return updatePartySynergy(state, {
        partners: { ...state.partySynergy.partners, [target.id]: target },
      });
    },
  },
  {
    id: "synergy-clones",
    eventKind: "CombatantMemory",
    condition: ({ state, event }) =>
      state.phase === "p2" &&
      (cloneKind(memoryNpcId(event)) !== undefined ||
        state.partySynergy.clones[event.id] !== undefined),
    updateState: ({ event, state }) => {
      const clones = { ...state.partySynergy.clones };
      if (event.change === "Remove") {
        return updatePartySynergy(state, { clones: omit(clones, [event.id]) });
      }
      const previous = clones[event.id];
      const kind = cloneKind(memoryNpcId(event)) ?? previous?.kind;
      if (kind === undefined) {
        return state;
      }
      clones[event.id] = {
        kind,
        weapon: memoryNumber(event, "WeaponId") ?? previous?.weapon ?? null,
      };
      return updatePartySynergy(state, { clones });
    },
  },
  {
    id: "party-synergy",
    eventKind: "ActionEffect",
    match: { abilityId: "7B3E", source: omega },
    delayMs: 5500,
    suppressMs: 1000,
    postRun: ({ state }) => {
      const clones = Object.values(state.partySynergy.clones);
      const male = clones.filter(({ kind }) => kind === "male");
      const female = clones.filter(({ kind }) => kind === "female");
      if (
        male.length === 0 ||
        female.length === 0 ||
        clones.some(({ weapon }) => weapon === null)
      ) {
        return { diagnostic: "partySynergy.weapons" };
      }
      const maleIn = male.some(({ weapon }) => weapon === 4);
      const femaleIn = female.some(({ weapon }) => weapon === 4);
      if (maleIn) {
        return { alerts: [callout(femaleIn ? "superliminalStrength" : "blizzardStrength")] };
      }
      return { alerts: [callout(femaleIn ? "superliminalBladework" : "blizzardBladework")] };
    },
  },
  {
    id: "synergy-partner",
    eventKind: "GainsEffect",
    match: { effectId: ["D63", "D64"] },
    delayMs: 500,
    suppressMs: 10000,
    postRun: ({ state, world }) => {
      const { partners, glitch } = state.partySynergy;
      const current = world.player.id === undefined ? undefined : partners[world.player.id];
      const values = { glitch: glitch ?? "unknown" };
      const options = { severity: "info" as const, durationMs: 14000 };
      if (!current) {
        return { alerts: [callout(`glitch.${values.glitch}`, options)] };
      }
      const partner = Object.values(partners).find(
        ({ id, symbol }) => symbol === current.symbol && !world.player.matches(id),
      );
      const marker = { ...values, symbol: current.symbol };
      if (partner === undefined) {
        return { alerts: [callout("glitchMarkerUnknown", { ...options, values: marker })] };
      }
      return {
        alerts: [
          callout("glitchMarkerPartner", {
            ...options,
            values: { ...marker, player: partner.name },
          }),
        ],
      };
    },
  },
  {
    id: "optical-unit-location",
    eventKind: "MapEffect",
    match: { location: eyes.keys, flags: "00020001" },
    delayMs: 5000,
    suppressMs: 99999000,
    postRun: ({ event }) => {
      const direction = eyes.get(event.location);
      return direction === undefined
        ? {}
        : {
            alerts: [
              callout("eyeLocation", { severity: "info", durationMs: 4000, values: { direction } }),
            ],
          };
    },
  },
  {
    id: "spotlight",
    eventKind: "headMarker",
    condition: ({ state, event }) => markerId(event.markerId, state.markerOffset) === "0064",
    postRun: ({ event, state, world }) => {
      const marked = { id: event.targetId, name: event.target };
      const targets = [...state.partySynergy.stack, marked];
      const next = updatePartySynergy(state, { stack: targets });
      const [first, second] = sortBy(targets, ["name"]);
      if (targets.length !== 2 || first === undefined || second === undefined) {
        return { state: next };
      }
      const self = targets.some(({ id }) => world.player.matches(id));
      return {
        state: next,
        alerts: [
          ...(self ? [callout("global.stackOnYou")] : []),
          callout("spotlightStacks", {
            severity: "info",
            values: {
              glitch: state.partySynergy.glitch ?? "unknown",
              first: first.name,
              second: second.name,
            },
          }),
        ],
      };
    },
  },
  {
    id: "optimized-meteor",
    eventKind: "headMarker",
    condition: ({ event, state, world }) =>
      markerId(event.markerId, state.markerOffset) === "015A" &&
      world.player.matches(event.targetId),
    alert: callout("meteorOnYou"),
  },
  {
    id: "beyond-defense",
    eventKind: "ActionEffect",
    match: { abilityId: "7B28" },
    postRun: ({ event, state, world }) => {
      if (world.player.matches(event.targetId)) {
        return { alerts: [callout("dontStack", { severity: "alarm" })] };
      }
      const color =
        world.player.id === undefined ? undefined : state.dynamis.deltaTethers[world.player.id];
      return color === "green"
        ? {}
        : { alerts: [callout("global.stackMarker", { severity: "info" })] };
    },
  },
  onCast("party-synergy-cosmo-memory", { abilityId: "7B22", source: omegaM }, responses.aoe()),
];
