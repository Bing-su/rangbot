import {
  type EncounterDefinition,
  type EncounterTrigger,
  callout,
  cardinals,
  defineEncounter,
  headingBearingRadians,
  isYou,
  responses,
} from "$src/content/api";
import { type Player, tankOrBlueMage } from "$src/content/encounters/07-dt/trials/unreal-roles";

type State = { blazing: boolean; marked: readonly string[]; withForce: boolean };
type Groups = { "blazing-aramitama": "StartsUsing" | "ActionEffect" };
function support(player: Player) {
  const role = player.role();
  return role === "tank" || role === "healer";
}

const risingMarker = {
  id: "serpent-ascending-markers",
  eventKind: "headMarker",
  match: { markerId: "00A9" },
  condition: ({ state, event }) => state.blazing && !state.marked.includes(event.targetId),
  postRun: ({ state, event, world }) => {
    const marked = [...state.marked, event.targetId];
    const next = { ...state, marked };
    const player = world.player;
    if (player.matches(event.targetId)) {
      const assigned = support(player) ? "spreadDpsTowers" : "spreadSupportTowers";
      const message = player.role() === undefined ? "global.spread" : assigned;
      return { state: next, alerts: [callout(message, { severity: "info" })] };
    }
    if (marked.length !== 4 || player.id === undefined || marked.some(player.matches)) {
      return { state: next };
    }
    const assigned = support(player) ? "getSupportTower" : "getDpsTower";
    const message = player.role() === undefined ? "global.getTowers" : assigned;
    return { state: next, alerts: [callout(message, { severity: "alarm" })] };
  },
} satisfies EncounterTrigger<State>;

const snakes = {
  id: "find-snakes",
  eventKind: "StartsUsingExtra",
  match: { id: "ABEE" },
  postRun: ({ event, state }) => {
    // ACT heading gives the serpent's facing. The safe side is the opposite cardinal.
    const index = Math.round(headingBearingRadians(event.heading) / (Math.PI / 2) + 2) % 4;
    const dir = cardinals[index];
    const message = state.withForce ? "knockbackTowardSnakes" : "goTowardSnakes";
    const severity = "alarm" as const;
    const alert =
      dir === "E" || dir === "W"
        ? callout(message, { severity, values: { dir } })
        : callout(state.withForce ? "knockbackTowardUnknownSnakes" : "goTowardUnknownSnakes", {
            severity,
          });
    return { state: { ...state, withForce: true }, alerts: [alert] };
  },
} satisfies EncounterTrigger<State>;

export const encounter = defineEncounter({
  id: "dt-trial-seiryu-un",
  zoneId: "516",
  initialState: (): State => ({ blazing: false, marked: [], withForce: false }),
  triggers: [
    {
      id: "forbidden-arts-groups",
      on: {
        kind: "timelineCue",
        eventId: ["fight/main/forbidden-arts-1-5898", "fight/main/forbidden-arts-1-7686"],
        beforeMs: 4000,
      },
      alert: callout("global.healerGroups", { severity: "info" }),
    },
    {
      id: "forbidden-arts-line-stack",
      on: {
        kind: "timelineCue",
        eventId: ["fight/main/forbidden-arts-4943", "fight/main/forbidden-arts-4963"],
        beforeMs: 1000,
        suppressMs: 10000,
      },
      alert: callout("global.stackMarker", { severity: "info" }),
    },
    {
      id: "kanabo-tether",
      on: {
        kind: "timelineCue",
        eventId: ["fight/opening/kanabo-895", "fight/main/kanabo-6675"],
        beforeMs: 7000,
      },
      alert: {
        ...callout("kanaboTether"),
        resolve: ({ player }) => ({
          messageKey: "kanaboTether",
          values: { duty: tankOrBlueMage(player) ? "take" : "avoid" },
        }),
      },
    },
    {
      id: "blazing-aramitama",
      eventGroup: "blazing-aramitama",
      match: { source: "Seiryu" },
      events: {
        StartsUsing: {
          match: { abilityId: "ABDB" },
          updateState: ({ state }) => ({ ...state, blazing: true }),
        },
        ActionEffect: {
          match: { abilityId: "ABDB" },
          updateState: ({ state }) => ({ ...state, blazing: true }),
        },
      },
    },
    {
      id: "fifth-element",
      eventKind: "StartsUsing",
      match: { abilityId: "ABBA", source: "Seiryu" },
      response: responses.aoe(),
    },
    {
      id: "cursekeeper-swap",
      eventKind: "StartsUsing",
      match: { abilityId: "ABC9", source: "Seiryu" },
      postRun: (context) => {
        if (isYou(context)) {
          return { alerts: [callout("tankSwap")] };
        }
        return context.world.player.isRole("tank") ? { alerts: [callout("swapThenBuster")] } : {};
      },
    },
    {
      id: "infirm-soul",
      eventKind: "StartsUsing",
      match: { abilityId: "ABC9", source: "Seiryu" },
      condition: ({ world }) => !world.player.isRole("tank"),
      delayMs: 3000,
      alert: callout("awayFromTanks"),
    },
    {
      id: "serpent-ascending",
      eventKind: "StartsUsing",
      match: { abilityId: "AC02", source: "Seiryu" },
      updateState: ({ state }) => ({ ...state, marked: [] }),
      delayMs: 1000,
      alert: callout("global.baitPuddles", { severity: "info" }),
    },
    risingMarker,
    {
      id: "handprint-east",
      eventKind: "ActionEffect",
      match: { abilityId: "ABDC", source: "Yama-no-shiki" },
      alert: callout("getEast"),
    },
    {
      id: "handprint-west",
      eventKind: "ActionEffect",
      match: { abilityId: "ABDD", source: "Yama-no-shiki" },
      alert: callout("getWest"),
    },
    snakes,
    {
      id: "interrupt",
      eventKind: "StartsUsing",
      match: { abilityId: "ABEB", source: "Numa-no-shiki" },
      condition: ({ world }) => world.player.hasCapability("silence"),
      resolve: ({ event }) => ({ name: event.source }),
      alert: callout("interruptTarget"),
    },
    {
      id: "ao-no-shiki-stack",
      eventKind: "AddedCombatant",
      match: { name: ["Ao-no-shiki", "Ao-No-Shiki"] },
      postRun: ({ world }) => ({
        alerts: [
          callout(support(world.player) ? "stackSouth" : "stackIfNoTether", { severity: "info" }),
        ],
      }),
    },
    {
      id: "sigil-single-out",
      eventKind: "StartsUsing",
      match: { abilityId: "ABF8", source: "Seiryu" },
      alert: callout("global.getOut", { severity: "info" }),
    },
    {
      id: "sigil-order",
      eventKind: "StartsUsing",
      match: { abilityId: ["ABFC", "ABFA"], source: "Seiryu" },
      postRun: ({ event }) => ({
        alerts: [
          callout(event.abilityId === "ABFC" ? "inThenOut" : "outThenIn", { severity: "info" }),
        ],
      }),
    },
    {
      id: "sigil-second-move",
      eventKind: "StartsUsing",
      match: { abilityId: ["ABFC", "ABFA"], source: "Seiryu" },
      delayMs: 2700,
      postRun: ({ event }) => ({
        alerts: [
          callout(event.abilityId === "ABFC" ? "global.getOut" : "global.getIn", {
            severity: "info",
          }),
        ],
      }),
    },
    {
      id: "swim-sprint",
      eventKind: "StartsUsing",
      match: { abilityId: "ABC2" },
      delayMs: 28000,
      alert: callout("sprint"),
    },
  ],
} satisfies EncounterDefinition<State, Groups>);
