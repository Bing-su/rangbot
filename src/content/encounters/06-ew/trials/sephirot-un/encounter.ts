import {
  type EncounterDefinition,
  type RuleContext,
  actionExecutionKey,
  callout,
  defineEncounter,
  isYou,
  matchTable,
  onCast,
  responses,
  tankCleaveCue,
} from "$src/content/api";
import {
  type PersonalTargetWindow,
  collectPersonalTarget,
} from "$src/content/encounters/06-ew/trials/personal-target-window";

const source = "Sephirot";
const forceMight = "3ED";
const forceMagic = "3EE";
const ratzonColors = matchTable("markerId", [
  ["0046", "greenSpread"],
  ["0047", "purpleSpread"],
]);
const yesodPillarCues = ["final/sephirot/yesod-11013", "final/sephirot/yesod-12986"] as const;
const shakerTiming = { collectMs: 500, suppressMs: 1000 };

type StatusIdentity = { effectId: string; sourceId: string; targetId: string };
type State = {
  pastOpening: boolean;
  mainTankId: string | null;
  force: StatusIdentity | null;
  towerActions: readonly string[];
  shaker: PersonalTargetWindow | null;
};

function currentForce({
  state,
  world,
}: Pick<RuleContext<"StartsUsing", State>, "state" | "world">) {
  const status = state.force;
  return status !== null &&
    world.player.matches(status.targetId) &&
    world.statusEffect(status).kind === "active"
    ? status.effectId
    : undefined;
}

function fiendishRage({ state, world }: RuleContext<"headMarker", State>) {
  if (state.mainTankId !== null && world.player.id !== undefined) {
    return callout(world.player.matches(state.mainTankId) ? "dontStack" : "groupStacks");
  }
  return callout("checkStack");
}

function compareSides(context: RuleContext<"StartsUsing", State>) {
  const mightOnLeft = context.event.abilityId === "76A5";
  const force = currentForce(context);
  if (force === undefined) {
    return callout("global.aoe");
  }
  return callout((force === forceMight) === mightOnLeft ? "global.goLeft" : "global.goRight");
}

export const encounter = defineEncounter({
  id: "ew-trial-sephirot-un",
  zoneId: "442",
  initialState: (): State => ({
    pastOpening: false,
    mainTankId: null,
    force: null,
    towerActions: [],
    shaker: null,
  }),
  triggers: [
    {
      id: "tiferet",
      on: {
        kind: "timelineCue",
        beforeMs: 4000,
        suppressMs: 5000,
        eventId: [
          "opening/sephirot/tiferet-112",
          "opening/sephirot/tiferet-174",
          "opening/sephirot/tiferet-297",
          "opening/sephirot/tiferet-492",
          "opening/sephirot/tiferet-533",
          "opening/sephirot/tiferet-709",
          "opening/sephirot/tiferet-855",
          "opening/sephirot/tiferet-896",
          "opening/sephirot/tiferet-1060",
          "opening/sephirot/tiferet-1255",
          "opening/sephirot/tiferet-1296",
          "opening/sephirot/tiferet-1472",
          "opening/sephirot/tiferet-1618",
          "opening/sephirot/tiferet-1659",
          "opening/sephirot/tiferet-1823",
          "opening/sephirot/tiferet-2018",
          "opening/sephirot/tiferet-2059",
        ],
      },
      alert: callout("global.aoe", { severity: "info" }),
    },
    {
      id: "triple-trial",
      on: {
        kind: "timelineCue",
        beforeMs: 4000,
        eventId: [
          "opening/sephirot/triple-trial-71",
          "opening/sephirot/triple-trial-216",
          "opening/sephirot/triple-trial-616",
          "opening/sephirot/triple-trial-979",
          "opening/sephirot/triple-trial-1379",
          "opening/sephirot/triple-trial-1742",
        ],
      },
      alert: tankCleaveCue(),
    },
    {
      id: "ein-sof-rage",
      on: {
        kind: "timelineCue",
        eventId: [
          "opening/sephirot/ein-sof-4-puddles-256",
          "opening/sephirot/ein-sof-4-puddles-1019",
          "opening/sephirot/ein-sof-4-puddles-1782",
        ],
      },
      alert: callout("safeQuadrant", { severity: "info" }),
    },
    {
      id: "ein-sof-ratzon",
      on: {
        kind: "timelineCue",
        eventId: [
          "opening/sephirot/ein-sof-1-puddle-677",
          "opening/sephirot/ein-sof-1-puddle-1440",
        ],
      },
      alert: callout("baitTowardPuddle"),
    },
    {
      id: "bait-yesod",
      on: {
        kind: "timelineCue",
        beforeMs: 6000,
        eventId: [
          "final/sephirot/yesod-10132",
          "final/sephirot/yesod-10701",
          "final/sephirot/yesod-11297",
          "final/sephirot/yesod-11665",
          "final/sephirot/yesod-11858",
          "final/sephirot/yesod-12104",
          "final/sephirot/yesod-12674",
          "final/sephirot/yesod-13270",
          "final/sephirot/yesod-13638",
          "final/sephirot/yesod-13829",
        ],
      },
      alert: callout("baitYesod"),
    },
    {
      id: "bait-yesod-inside",
      on: { kind: "timelineCue", beforeMs: 6000, eventId: yesodPillarCues },
      alert: callout("baitYesodInside"),
    },
    {
      id: "sephirot-hides",
      eventKind: "NameToggle",
      match: { name: source, toggle: "00" },
      updateState: ({ state }) => ({ ...state, pastOpening: true }),
    },
    {
      id: "observe-final",
      eventKind: "ActionEffect",
      match: { abilityId: ["769E", "76AB", "76A3", "76B4"], source },
      condition: ({ state }) => !state.pastOpening,
      updateState: ({ state }) => ({ ...state, pastOpening: true }),
    },
    {
      id: "main-tank",
      eventKind: "ActionEffect",
      match: { abilityId: "368", source },
      condition: ({ state }) => !state.pastOpening,
      updateState: ({ event, state, world }) => {
        const targetId = world.actor(event.targetId).id;
        return targetId === undefined ? state : { ...state, mainTankId: targetId };
      },
    },
    {
      id: "chesed-buster",
      eventKind: "StartsUsing",
      match: { abilityId: "7694", source },
      updateState: ({ event, state, world }) => {
        if (state.mainTankId === null || world.actor(event.sourceId).matches(event.targetId)) {
          return state;
        }
        const target = world.actor(event.targetId);
        if (target.id === undefined || target.matches(state.mainTankId)) {
          return state;
        }
        // A conflicting buster target invalidates the earlier auto, even if no new auto arrives.
        return { ...state, mainTankId: null };
      },
      response: responses.tankBuster(),
    },
    onCast("ein", { abilityId: "7696", source }, responses.getBehind()),
    {
      id: "ratzon-spread",
      eventKind: "headMarker",
      match: { markerId: ratzonColors.keys },
      condition: isYou,
      postRun: ({ event }) => {
        const color = ratzonColors.get(event.markerId);
        return color === undefined ? {} : { alerts: [callout(color, { severity: "info" })] };
      },
    },
    {
      id: "fiendish-rage",
      eventKind: "headMarker",
      match: { markerId: "0048" },
      condition: ({ state }) => !state.pastOpening,
      suppressMs: 10000,
      postRun: (context) => ({ alerts: [fiendishRage(context)] }),
    },
    onCast("daat-spread", { abilityId: "769F", source }, responses.spread()),
    onCast("malkuth", { abilityId: "76AF", source }, responses.knockback()),
    {
      id: "yesod-move",
      eventKind: "StartsUsing",
      match: { abilityId: "76AB", source },
      suppressMs: 2000,
      postRun: ({ state }) => ({
        state: { ...state, pastOpening: true },
        alerts: [callout("global.moveAway", { severity: "alarm" })],
      }),
    },
    {
      id: "force-gain",
      eventKind: "GainsEffect",
      match: { effectId: [forceMight, forceMagic] },
      condition: isYou,
      postRun: ({ event, state }) => {
        const { effectId, sourceId, targetId } = event;
        const color = effectId === forceMight ? "forceMight" : "forceMagic";
        return {
          state: { ...state, pastOpening: true, force: { effectId, sourceId, targetId } },
          alerts: [callout(color, { values: { force: event.effect } })],
        };
      },
    },
    {
      id: "force-sides",
      eventKind: "StartsUsing",
      match: { abilityId: ["76A5", "76A6"], source },
      postRun: (context) => ({
        state: { ...context.state, pastOpening: true },
        alerts: [compareSides(context)],
      }),
    },
    {
      id: "fiendish-wail",
      eventKind: "ActionEffect",
      match: { abilityId: "76A2", source },
      condition: ({ event, state }) => !state.towerActions.includes(actionExecutionKey(event)),
      postRun: (context) => {
        const force = currentForce(context);
        const role = context.world.player.role();
        let warning = "avoidTower";
        if (force === forceMight || (force === undefined && role === "tank")) {
          warning = "getTower";
        } else if (force === undefined && role === undefined) {
          warning = "checkTower";
        }
        return {
          state: {
            ...context.state,
            pastOpening: true,
            towerActions: [...context.state.towerActions, actionExecutionKey(context.event)],
          },
          alerts: [callout(warning)],
        };
      },
    },
    {
      id: "daat-tethers",
      eventKind: "Tether",
      match: { id: "0030" },
      suppressMs: 30000,
      postRun: (context) => {
        const force = currentForce(context);
        return { alerts: [callout(force === forceMagic ? "tetherMagic" : "tetherMight")] };
      },
    },
    {
      id: "earth-shaker-collect",
      eventKind: "headMarker",
      match: { markerId: "0028" },
      updateState: (context) => {
        const { state, nowMs } = context;
        const shaker = collectPersonalTarget(state.shaker, nowMs, isYou(context), shakerTiming);
        return shaker === state.shaker ? state : { ...state, pastOpening: true, shaker };
      },
    },
    {
      id: "earth-shaker",
      eventKind: "headMarker",
      match: { markerId: "0028" },
      delayMs: shakerTiming.collectMs,
      suppressMs: shakerTiming.suppressMs,
      postRun: ({ event, state, world }) => {
        let warning = "shakerAvoid";
        if (state.shaker?.onSelf === true) {
          warning = "shakerTarget";
        } else if (world.player.id === undefined || world.actor(event.targetId).id === undefined) {
          warning = "checkShaker";
        }
        return { alerts: [callout(warning)] };
      },
    },
    onCast(
      "revelation",
      { abilityId: "7680", source: "Storm of Words" },
      callout("killStorm", { severity: "alarm" }),
    ),
    {
      id: "ascension",
      eventKind: "headMarker",
      match: { markerId: "003E" },
      alert: callout("global.stackMarker"),
    },
  ],
} satisfies EncounterDefinition<State>);
