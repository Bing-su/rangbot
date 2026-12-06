import {
  type Direction8,
  type EncounterDefinition,
  type EncounterTriggers,
  bearingRadians,
  callout,
  defineEncounter,
  direction8,
  hasCoordinate,
  headingBearingRadians,
  isYou,
  onCast,
  responses,
  rotate8,
  tankCleaveCue,
} from "$src/content/api";

import { cues } from "./cues";

type Recipient = { id: string; name: string };
type State = {
  phase: number;
  mainTank: string | null;
  thrusts: Readonly<Record<string, Direction8>>;
  thrustResolved: boolean;
  swordKnight: string | null;
  shieldKnight: string | null;
  swordTarget: Recipient | null;
  shieldTarget: Recipient | null;
  defamationCount: number;
};

const boss = "King Thordan";
const knights = ["Ser Adelphel", "Ser Janlenoux"] as const;
const sortedDirections = ["E", "N", "NE", "NW", "S", "SE", "SW", "W"] as const;
const tripleThrust = {
  abilityId: "89B7",
  source: ["Ser Ignasse", "Ser Paulecrain", "Ser Vellguine"],
} as const;

function opposite(direction: Direction8) {
  return rotate8(direction, 4);
}

function resolveThrusts(thrusts: State["thrusts"]) {
  const headings = Object.values(thrusts);
  if (headings.length !== 3) {
    return [];
  }
  const unsafe = new Set(headings.flatMap((direction) => [direction, opposite(direction)]));
  const [first, second, extra] = sortedDirections.filter((direction) => !unsafe.has(direction));
  return first !== undefined && second !== undefined && extra === undefined
    ? [callout("safeThrust", { severity: "info", values: { first, second } })]
    : [];
}

function bladedanceAlert({ swordTarget, shieldTarget }: Readonly<State>) {
  if (swordTarget === null || shieldTarget === null) {
    return callout("unknownDance");
  }
  if (swordTarget.id === shieldTarget.id) {
    return callout("singleDance", { values: { target: swordTarget.name } });
  }
  return callout("doubleDance", {
    values: { sword: swordTarget.name, shield: shieldTarget.name },
  });
}

const busterCues: EncounterTriggers<State> = [
  {
    id: "ascalons-might",
    on: { kind: "timelineCue", eventId: cues.ascalon, beforeMs: 4000, suppressMs: 5000 },
    alert: tankCleaveCue(),
  },
  {
    id: "heavenly-slash",
    on: { kind: "timelineCue", eventId: cues.slash, beforeMs: 4000, suppressMs: 5000 },
    alert: tankCleaveCue(),
  },
];

export const encounter = defineEncounter({
  id: "ew-trial-thordan-un",
  zoneId: "497",
  initialState: (): State => ({
    phase: 1,
    mainTank: null,
    thrusts: {},
    thrustResolved: false,
    swordKnight: null,
    shieldKnight: null,
    swordTarget: null,
    shieldTarget: null,
    defamationCount: 1,
  }),
  triggers: [
    ...busterCues,
    {
      id: "heavensflame",
      on: { kind: "timelineCue", eventId: cues.heavensflame, beforeMs: 10000, suppressMs: 5000 },
      alert: callout("baitHeavensflame", { severity: "info" }),
    },
    {
      id: "faith-unmoving",
      on: { kind: "timelineCue", eventId: cues.faith, beforeMs: 6000, suppressMs: 5000 },
      condition: ({ state }) => state.phase === 2,
      alert: callout("global.knockback"),
    },
    {
      id: "dimensional-collapse",
      on: { kind: "timelineCue", eventId: cues.collapse, beforeMs: 10000, suppressMs: 5000 },
      alert: callout("baitGravity"),
    },
    {
      id: "light-of-ascalon",
      on: { kind: "timelineCue", eventId: cues.light, beforeMs: 5000, suppressMs: 5000 },
      alert: callout("lightOfAscalon", { severity: "info" }),
    },
    {
      id: "ultimate-end",
      on: { kind: "timelineCue", eventId: cues.ultimateEnd, beforeMs: 6000, suppressMs: 5000 },
      alert: callout("global.bigAoe", { severity: "info" }),
    },
    {
      id: "intermission",
      eventKind: "ActionEffect",
      match: { abilityId: ["89BA", "89BB"], source: boss },
      condition: ({ state }) => state.phase < 2,
      updateState: ({ state }) => ({ ...state, phase: 2 }),
    },
    {
      id: "knights-of-the-round",
      eventKind: "ActionExecution",
      match: { abilityId: "89CB", source: boss },
      updateState: ({ state }) => ({
        ...state,
        phase: Math.max(state.phase, 2) + 1,
      }),
    },
    {
      id: "main-tank",
      eventKind: "ActionEffect",
      match: { abilityId: "89BC", source: boss },
      updateState: ({ state, event, world }) => ({
        ...state,
        mainTank: world.actor(event.targetId).id ?? state.mainTank,
      }),
    },
    {
      id: "lightning-storm",
      eventKind: "headMarker",
      match: { markerId: "0018" },
      condition: isYou,
      response: responses.spread(),
    },
    {
      id: "dragons-rage",
      eventKind: "headMarker",
      match: { markerId: "003E" },
      response: responses.stack(),
    },
    onCast("ancient-quaga", { abilityId: "89C4", source: boss }, responses.aoe()),
    onCast("heavenly-heel", { abilityId: "89C6", source: boss }, responses.tankBuster()),
    {
      id: "holy-chains",
      eventKind: "Tether",
      match: { id: "0009" },
      postRun: ({ event, world }) => {
        if (!world.player.matches(event.sourceId) && !world.player.matches(event.targetId)) {
          return {};
        }
        const partner = world.player.matches(event.sourceId) ? event.target : event.source;
        return { alerts: [callout("breakChains", { values: { partner } })] };
      },
    },
    {
      id: "conviction",
      eventKind: "StartsUsing",
      match: { abilityId: "89DC", source: "Ser Hermenost" },
      suppressMs: 5000,
      alert: callout("global.getTowers", { severity: "info" }),
    },
    {
      id: "dragons-gaze",
      eventKind: "StartsUsing",
      match: { abilityId: "89C8", source: boss },
      postRun: ({ state }) => ({
        alerts: [callout(state.phase === 1 ? "singleGaze" : "doubleGaze")],
      }),
    },
    {
      id: "triple-thrust-collect",
      eventKind: "ActionEffect",
      match: tripleThrust,
      condition: ({ state }) => state.phase === 2 && !state.thrustResolved,
      updateState: ({ state, event }) => {
        if (!hasCoordinate(event.sourceSnapshot.heading)) {
          return state;
        }
        return {
          ...state,
          thrusts: {
            ...state.thrusts,
            [event.source]: direction8(headingBearingRadians(event.sourceSnapshot.heading)),
          },
        };
      },
    },
    {
      id: "triple-thrust",
      eventKind: "ActionEffect",
      match: tripleThrust,
      condition: ({ state }) => state.phase === 2 && !state.thrustResolved,
      delayMs: 500,
      task: { policy: "keepPending" },
      postRun: ({ state }) => ({
        state: { ...state, thrusts: {}, thrustResolved: true },
        alerts: resolveThrusts(state.thrusts),
      }),
    },
    {
      id: "divine-right",
      eventKind: "GainsEffect",
      match: { effectId: ["3B0", "3B1"] },
      postRun: ({ state, event, world }) => {
        const knight = world.actor(event.targetId).id ?? null;
        if (event.effectId === "3B1") {
          return { state: { ...state, shieldKnight: knight } };
        }
        return {
          state: { ...state, swordKnight: knight },
          alerts: [callout("attackKnight", { severity: "info", values: { name: event.target } })],
        };
      },
    },
    {
      id: "holiest-of-holy",
      eventKind: "StartsUsing",
      match: { abilityId: "89D4", source: knights },
      suppressMs: 5000,
      response: responses.aoe(),
    },
    {
      id: "bladedance-targets",
      eventKind: "StartsUsing",
      match: { abilityId: "89D5", source: knights },
      updateState: ({ state, event, world }) => {
        const id = world.actor(event.targetId).id;
        if (id === undefined || event.target === "") {
          return state;
        }
        const target = { id, name: event.target };
        const knight = world.actor(event.sourceId);
        if (state.swordKnight !== null && knight.matches(state.swordKnight)) {
          return { ...state, swordTarget: target };
        }
        if (state.shieldKnight !== null && knight.matches(state.shieldKnight)) {
          return { ...state, shieldTarget: target };
        }
        return state;
      },
    },
    {
      id: "bladedance-warning",
      eventKind: "StartsUsing",
      match: { abilityId: "89D5", source: knights },
      delayMs: 500,
      suppressMs: 5000,
      postRun: ({ state }) => ({
        state: {
          ...state,
          swordKnight: null,
          shieldKnight: null,
          swordTarget: null,
          shieldTarget: null,
        },
        alerts: [bladedanceAlert(state)],
      }),
    },
    {
      id: "skyward-leap",
      eventKind: "headMarker",
      match: { markerId: "000E" },
      condition: isYou,
      postRun: ({ state }) => ({
        state: { ...state, defamationCount: state.defamationCount + 1 },
        alerts: [
          state.phase === 2
            ? callout("defamationCounted", {
                severity: "alarm",
                values: { count: state.defamationCount },
              })
            : callout("defamation", { severity: "alarm" }),
        ],
      }),
    },
    {
      id: "spiral-pierce",
      eventKind: "Tether",
      match: { id: "0005" },
      condition: isYou,
      suppressMs: 5000,
      alert: callout("pierceYou"),
    },
    {
      id: "hiemal-storm",
      eventKind: "headMarker",
      match: { markerId: "001D" },
      condition: isYou,
      alert: callout("icePuddleYou"),
    },
    {
      id: "comet-puddles",
      eventKind: "headMarker",
      match: { markerId: "000B" },
      condition: isYou,
      alert: callout("meteorYou"),
    },
    {
      id: "fury-spear",
      eventKind: "headMarker",
      match: { markerId: "0010" },
      postRun: ({ state, event, world }) => {
        const tank = state.mainTank !== null && world.player.matches(state.mainTank);
        const severity = tank ? "alarm" : "alert";
        if (world.player.matches(event.targetId)) {
          return { alerts: [callout("spearYou", { severity })] };
        }
        return {
          alerts: [
            tank
              ? callout("spearMainTank", { severity })
              : callout("spearOther", {
                  severity,
                  values: { target: event.target },
                }),
          ],
        };
      },
    },
    onCast("pure-of-soul", { abilityId: "89F0", source: "Ser Charibert" }, responses.aoe()),
    {
      id: "single-thrust",
      eventKind: "ActionEffect",
      match: { abilityId: "89B7", source: "Ser Vellguine" },
      condition: ({ state }) => state.phase === 5,
      suppressMs: 1000,
      postRun: ({ event }) => {
        if (!hasCoordinate(event.sourceSnapshot.heading)) {
          return {};
        }
        const direction = direction8(headingBearingRadians(event.sourceSnapshot.heading));
        const other = opposite(direction);
        const [first, second] = direction < other ? [direction, other] : [other, direction];
        return {
          alerts: [callout("unsafeThrust", { severity: "info", values: { first, second } })],
        };
      },
    },
    {
      id: "faith-unmoving-off-center",
      eventKind: "ActionEffect",
      match: { abilityId: "89B7", source: "Ser Grinnaux" },
      condition: ({ state }) => state.phase === 4,
      delayMs: 7000,
      task: { policy: "keepPending" },
      postRun: ({ event }) => {
        const { x, y } = event.sourceSnapshot;
        if (!hasCoordinate(x) || !hasCoordinate(y)) {
          return {};
        }
        const bearing = bearingRadians({ x: 0, y: 0 }, { x, y });
        return bearing === undefined
          ? {}
          : { alerts: [callout("knockbackFrom", { values: { direction: direction8(bearing) } })] };
      },
    },
  ],
} satisfies EncounterDefinition<State>);
