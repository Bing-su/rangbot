import {
  type EncounterDefinition,
  type EncounterTrigger,
  callout,
  defineEncounter,
  isYou,
  responses,
} from "$src/content/api";

type Moon = "in" | "out";
type Moonlight = { lit: number | null; shadowed: number | null };
type State = { moon: Moon | null; moonlight: Moonlight };

function emptyMoonlight(): Moonlight {
  return { lit: null, shadowed: null };
}

const torment = {
  id: "torment-unto-death",
  eventKind: "StartsUsing",
  match: { abilityId: ["B12F", "B16A"], source: "Tsukuyomi" },
  postRun: (context) => {
    const { event, world } = context;
    if (isYou(context)) {
      return { alerts: [callout("global.tankBusterOnYou")] };
    }
    if (world.player.isRole("tank")) {
      return { alerts: [callout("tankSwap", { severity: "alarm" })] };
    }
    if (world.player.isRole("healer") && event.target !== "") {
      return {
        alerts: [callout("global.tankBusterOnPlayer", { values: { player: event.target } })],
      };
    }
    return { alerts: [callout("outOfFront", { severity: "info" })] };
  },
} satisfies EncounterTrigger<State>;

const blade = {
  id: "moon-blade",
  eventKind: "StartsUsing",
  match: { abilityId: ["B14E", "B14F"], source: "Tsukuyomi" },
  postRun: ({ event, state }) => {
    const left = event.abilityId === "B14E";
    const directions = left
      ? { in: "leftAndIn", out: "leftAndOut", unknown: "global.goLeft" }
      : { in: "rightAndIn", out: "rightAndOut", unknown: "global.goRight" };
    return { alerts: [callout(directions[state.moon ?? "unknown"], { severity: "info" })] };
  },
} satisfies EncounterTrigger<State>;

const moonlight = {
  id: "moonlight-stacks",
  eventKind: "GainsEffect",
  match: { effectId: ["602", "603"] },
  condition: isYou,
  postRun: ({ event, state }) => {
    const lit = event.effectId === "602";
    const previous = lit ? state.moonlight.lit : state.moonlight.shadowed;
    // The first gain in each Selenomancy calls the opening move, as in the source.
    const count = ((previous ?? 3) + 1) % 5;
    return {
      state: {
        ...state,
        moonlight: lit ? { lit: count, shadowed: 0 } : { lit: 0, shadowed: count },
      },
      ...(count === 4
        ? { alerts: [callout(lit ? "moveToBlack" : "moveToWhite", { severity: "info" })] }
        : {}),
    };
  },
} satisfies EncounterTrigger<State>;

export const encounter = defineEncounter({
  id: "dt-trial-tsukuyomi-un",
  zoneId: "526",
  initialState: (): State => ({ moon: null, moonlight: emptyMoonlight() }),
  triggers: [
    {
      id: "reprimand",
      eventKind: "StartsUsing",
      match: { abilityId: "B12E", source: "Tsukuyomi" },
      response: responses.aoe(),
    },
    {
      id: "nightfall-gun",
      eventKind: "StartsUsing",
      match: { abilityId: "B130", source: "Tsukuyomi" },
      alert: callout("global.stackMarker"),
    },
    {
      id: "nightfall-spear",
      eventKind: "StartsUsing",
      match: { abilityId: "B131", source: "Tsukuyomi" },
      alert: callout("global.rolePositions", { severity: "info" }),
    },
    torment,
    {
      id: "moon-phase",
      eventKind: "GainsEffect",
      match: { effectId: ["5FF", "600"], target: "Tsukuyomi" },
      updateState: ({ event, state }) => ({
        ...state,
        moon: event.effectId === "5FF" ? "out" : "in",
      }),
    },
    blade,
    {
      id: "meteor",
      eventKind: "headMarker",
      match: { markerId: "0083" },
      condition: isYou,
      alert: callout("meteorOnYou", { severity: "alarm" }),
    },
    {
      id: "lunacy-stack",
      eventKind: "headMarker",
      match: { markerId: "003E" },
      alert: callout("global.stackMarker"),
    },
    {
      id: "hagetsu-spread",
      eventKind: "headMarker",
      match: { markerId: "0017" },
      condition: isYou,
      response: responses.spread(),
    },
    {
      id: "dance-of-the-dead",
      eventKind: "BattleTalk2",
      match: { instanceContentTextId: "4C41" },
      response: responses.aoe(),
    },
    {
      id: "supreme-selenomancy",
      eventKind: "ActionEffect",
      match: { abilityId: "B169", source: "Tsukuyomi" },
      suppressMs: 5000,
      updateState: ({ state }) => ({ ...state, moonlight: emptyMoonlight() }),
    },
    moonlight,
  ],
} satisfies EncounterDefinition<State>);
