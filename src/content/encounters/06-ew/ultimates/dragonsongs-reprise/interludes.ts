import { type EncounterTriggers, type RuleContext, callout, isYou } from "$src/content/api";
import { sortBy } from "es-toolkit";

import { type ChainMark, type State, chainByMarker, markerId, markers, nidhogg } from "./state";

const eyes = ["Left Eye", "Right Eye"] as const;
const thunder = { abilityId: "6B8F", source: "Darkscale" };

function deathMarker(context: RuleContext<"headMarker", State>) {
  const number = markerId(context);
  return number === undefined ? undefined : chainByMarker.get(number);
}

function personalChain(group: "deathShapes" | "deathMissing", mark: ChainMark, doom: boolean) {
  return `${group}.${mark}${doom ? "WithDoom" : ""}`;
}

export const interludeTriggers: EncounterTriggers<State> = [
  {
    id: "eye-blue",
    eventKind: "Tether",
    match: { id: "0033" },
    condition: ({ event, world }) => world.player.matches(event.sourceId),
    alert: callout("blueEye.text"),
  },
  {
    id: "eye-red",
    eventKind: "Tether",
    match: { id: "0034" },
    condition: ({ event, world }) => world.player.matches(event.sourceId),
    alert: callout("redEye.text", { severity: "info" }),
  },
  {
    id: "eyes-dive",
    eventKind: "StartsUsing",
    match: { abilityId: "68C3", source: eyes },
    suppressMs: 1000,
    alert: callout("eyeDive.text", { severity: "info" }),
  },
  {
    id: "eyes-dive-number",
    eventKind: "ActionExecution",
    match: { abilityId: "68C4", source: nidhogg },
    suppressMs: 1000,
    postRun: ({ state }) => ({
      state: { ...state, eyeDive: state.eyeDive + 1 },
      alerts:
        state.eyeDive <= 4
          ? [callout("number", { severity: "info", values: { num: state.eyeDive } })]
          : [],
    }),
  },
  {
    id: "steep-in-rage",
    eventKind: "StartsUsing",
    match: { abilityId: "68BD", source: eyes },
    suppressMs: 1000,
    alert: callout("global.bigAoe"),
  },
  {
    id: "eyes-right-reminder",
    eventKind: "StartsUsing",
    match: { abilityId: "68BD", source: "Left Eye" },
    delayMs: ({ event }) => event.castTimeMs,
    alert: callout("rightEye.text", { severity: "info" }),
  },
  {
    id: "spear-tank-lb",
    eventKind: "StartsUsing",
    match: { abilityId: "62E2", source: "Ser Zephirin" },
    condition: ({ state, world }) => state.phase === "rescue" && world.player.isRole("tank"),
    delayMs: 7200,
    guard: ({ state }) => state.phase === "rescue",
    alert: callout("limitBreak.text", { severity: "alarm" }),
  },
  {
    id: "wrath-twisting-dive",
    eventKind: "ActionEffect",
    match: { abilityId: "6B8B", source: "Vedrfolnir" },
    suppressMs: 1000,
    alert: callout("twistingDive.text"),
  },
  {
    id: "wrath-spiral-pierce",
    eventKind: "Tether",
    match: { id: "0005" },
    condition: isYou,
    alert: callout("pierce.text"),
  },
  {
    id: "wrath-leap-and-cauterize",
    eventKind: "headMarker",
    condition: isYou,
    postRun: (context) => {
      const id = markerId(context);
      if (id === markers.leap) {
        return { alerts: [callout("wrathLeap.leapOnYou", { severity: "alarm" })] };
      }
      if (id === markers.cauterize) {
        return { alerts: [callout("cauterizeMarker.diveOnYou", { severity: "alarm" })] };
      }
      return {};
    },
  },
  {
    id: "wrath-thunder-collect",
    eventKind: "ActionEffect",
    match: thunder,
    updateState: ({ state, event }) => {
      if (state.thunder.some(({ id }) => id === event.targetId)) {
        return state;
      }
      return { ...state, thunder: [...state.thunder, { id: event.targetId, name: event.target }] };
    },
  },
  {
    id: "wrath-thunder-you",
    eventKind: "ActionEffect",
    match: thunder,
    condition: isYou,
    delayMs: 2500,
    suppressMs: 1000,
    alert: callout("thunder.text"),
  },
  {
    id: "wrath-thunder-targets",
    eventKind: "ActionEffect",
    match: thunder,
    delayMs: 2800,
    suppressMs: 1000,
    postRun: ({ state }) => {
      const [first, second] = sortBy(state.thunder, ["name"]);
      return {
        state: { ...state, thunder: [] },
        alerts:
          first === undefined || second === undefined
            ? []
            : [
                callout("thunderTargets.text", {
                  severity: "info",
                  speechKey: undefined,
                  values: { name1: first.name, name2: second.name },
                }),
              ],
      };
    },
  },
  {
    id: "death-doom",
    eventKind: "GainsEffect",
    match: { effectId: "BA0" },
    condition: ({ state, event }) => !state.doom.some(({ id }) => id === event.targetId),
    postRun: ({ state, event, world }) => {
      const doom = [...state.doom, { id: event.targetId, name: event.target }];
      const alerts = [];
      if (world.player.matches(event.targetId)) {
        alerts.push(callout("doom.doomOnYou"));
      } else if (doom.length === 4 && !doom.some(({ id }) => world.player.matches(id))) {
        alerts.push(callout("doom.noDoom", { severity: "info" }));
      }
      return { state: { ...state, doom }, alerts };
    },
  },
  {
    id: "death-markers",
    eventKind: "headMarker",
    condition: ({ state }) => state.phase === "thordan-return",
    postRun: (context) => {
      const { state, event, world } = context;
      const mark = deathMarker(context);
      if (mark === undefined) {
        return {};
      }
      const doom = state.doom.some(({ id }) => id === event.targetId);
      return {
        state: {
          ...state,
          deathChains: {
            ...state.deathChains,
            [event.targetId]: { id: event.targetId, name: event.target, mark },
          },
        },
        alerts: world.player.matches(event.targetId)
          ? [callout(personalChain("deathShapes", mark, doom))]
          : [],
      };
    },
  },
  {
    id: "death-unmarked",
    eventKind: "headMarker",
    condition: (context) =>
      context.state.phase === "thordan-return" && deathMarker(context) !== undefined,
    delayMs: 500,
    suppressMs: 5000,
    guard: ({ state }) => state.phase === "thordan-return",
    postRun: ({ state, world }) => {
      const playerId = world.player.id;
      if (playerId === undefined || state.deathChains[playerId] !== undefined) {
        return {};
      }
      const received = Object.values(state.deathChains);
      const observed = new Set(received.map(({ mark }) => mark));
      const missing = [...chainByMarker.values()].filter((mark) => !observed.has(mark));
      const [mark] = missing;
      // One failed Death assignment produces six recorded marks and a missing mark.
      if (mark === undefined || missing.length !== 1 || received.length < 6) {
        return {};
      }
      const doom = state.doom.some(({ id }) => world.player.matches(id));
      return {
        alerts: [callout(personalChain("deathMissing", mark, doom), { severity: "alarm" })],
      };
    },
  },
  {
    id: "death-shared-non-doom",
    eventKind: "headMarker",
    condition: (context) =>
      context.state.phase === "thordan-return" &&
      isYou(context) &&
      deathMarker(context) !== undefined,
    delayMs: 500,
    guard: ({ state }) => state.phase === "thordan-return",
    postRun: (context) => {
      const { state, world } = context;
      const mark = deathMarker(context);
      if (mark !== "triangle" && mark !== "square") {
        return {};
      }
      const partner = Object.values(state.deathChains).find(
        (marked) => marked.mark === mark && !world.player.matches(marked.id),
      );
      if (
        partner === undefined ||
        state.doom.some(({ id }) => world.player.matches(id) || id === partner.id)
      ) {
        return {};
      }
      const key =
        mark === "triangle" ? "deathUnexpected.doubleTriangle" : "deathUnexpected.doubleSquare";
      return { alerts: [callout(key, { severity: "alarm", values: { player: partner.name } })] };
    },
  },
];
