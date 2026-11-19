import {
  type EncounterDefinition,
  type EncounterTriggers,
  beforeCastEnds,
  callout,
  defineEncounter,
  direction8,
  headingBearingRadians,
  isYou,
  responses,
} from "$src/content/api";

type Weapon = "axe" | "scythe" | "sword" | "unknown";
type State = {
  trophyActive: boolean;
  models: Record<string, Weapon>;
  links: Record<string, string>;
  vertical: number;
  horizontal: number;
};

const boss = "The Tyrant";
const info = { severity: "info" } as const;
const weaponModels = [
  ["11D1", "sword"],
  ["11D2", "axe"],
  ["11D3", "scythe"],
] as const;
const [firstModel, ...otherModels] = weaponModels;
const weaponIds = [firstModel[0], ...otherModels.map(([id]) => id)] as const;
const weapons = new Map<string, Weapon>(weaponModels);

const weaponTriggers = [
  {
    id: "trophy-start",
    eventKind: "StartsUsing",
    match: { abilityId: ["B3CC", "B7EB"], source: boss },
    updateState: ({ state, event }) => ({
      ...state,
      trophyActive: state.trophyActive || event.abilityId === "B7EB",
      models: {},
      links: {},
    }),
  },
  {
    id: "trophy-recovery",
    eventKind: "ActionEffect",
    match: { abilityId: ["B7EB", "B7EC"], source: boss },
    condition: ({ state }) => !state.trophyActive,
    updateState: ({ state }) => ({ ...state, trophyActive: true, models: {}, links: {} }),
  },
  {
    id: "weapon-model",
    eventKind: "ActorControlExtra",
    match: { category: "0197", param1: weaponIds },
    condition: ({ state }) => !state.trophyActive,
    updateState: ({ state, event }) => ({
      ...state,
      models: { ...state.models, [event.id.toUpperCase()]: weapons.get(event.param1) ?? "unknown" },
    }),
  },
  {
    id: "weapon-link",
    eventKind: "Tether",
    match: { id: "00F9" },
    condition: ({ state, event }) =>
      !state.trophyActive &&
      /^4[0-9a-f]{7}$/i.test(event.sourceId) &&
      /^4[0-9a-f]{7}$/i.test(event.targetId),
    updateState: ({ state, event }) => ({
      ...state,
      links: { ...state.links, [event.sourceId.toUpperCase()]: event.targetId.toUpperCase() },
    }),
  },
  {
    id: "assault-evolved",
    eventKind: "StartsUsing",
    match: { abilityId: "B3CD", source: boss },
    condition: ({ state }) => !state.trophyActive,
    postRun: ({ state, event }) => {
      const durationMs = 15000;
      const source = event.sourceId.toUpperCase();
      const first = state.links[source];
      const second = first === undefined ? undefined : state.links[first];
      const third = second === undefined ? undefined : state.links[second];
      if (
        first === undefined ||
        second === undefined ||
        third === undefined ||
        new Set([source, first, second, third]).size !== 4
      ) {
        return { alerts: [callout("unknown", { durationMs })], diagnostic: "insufficientEvidence" };
      }
      return {
        alerts: [
          callout("combo", {
            durationMs,
            values: {
              first: state.models[first] ?? "unknown",
              second: state.models[second] ?? "unknown",
              third: state.models[third] ?? "unknown",
            },
          }),
        ],
      };
    },
  },
  {
    id: "ultimate-trophy",
    eventKind: "ActorControlExtra",
    match: { category: "0197", param1: weaponIds },
    condition: ({ state }) => state.trophyActive,
    delayMs: 2400,
    postRun: ({ event }) => {
      const weapon = weapons.get(event.param1);
      return { alerts: [callout(weapon === undefined ? "unknown" : `next.${weapon}`)] };
    },
  },
] satisfies EncounterTriggers<State>;

export const encounter = defineEncounter({
  id: "dt-raid-r11n",
  zoneId: "52C",
  initialState: () => ({ trophyActive: false, models: {}, links: {}, vertical: 0, horizontal: 0 }),
  resetOn: [{ eventKind: "ActorControl", match: { command: "4000000F" } }],
  triggers: [
    ...weaponTriggers,
    {
      id: "raidwide",
      eventKind: "StartsUsing",
      match: { abilityId: ["B3B6", "B3D1"], source: boss },
      response: responses.aoe(),
    },
    {
      id: "axe",
      eventKind: "StartsUsing",
      match: { abilityId: "B3BA", source: boss },
      alert: callout("axe", info),
    },
    {
      id: "scythe",
      eventKind: "StartsUsing",
      match: { abilityId: "B3BC", source: boss },
      alert: callout("global.getIn"),
    },
    {
      id: "sword",
      eventKind: "StartsUsing",
      match: { abilityId: "B3BE", source: boss },
      alert: callout("global.intercards"),
    },
    {
      id: "void-stardust",
      eventKind: "headMarker",
      match: { markerId: "0276" },
      condition: isYou,
      alert: callout("stardust", info),
    },
    {
      id: "domination-collect",
      eventKind: "StartsUsingExtra",
      match: { id: "B7B9" },
      updateState: ({ state, event }) => {
        const dir = direction8(headingBearingRadians(event.heading));
        return {
          ...state,
          vertical: state.vertical + Number(dir === "N" || dir === "S"),
          horizontal: state.horizontal + Number(dir === "E" || dir === "W"),
        };
      },
    },
    {
      id: "domination-call",
      eventKind: "StartsUsing",
      match: { abilityId: "B7B9", source: boss },
      delayMs: 500,
      suppressMs: 1000,
      postRun: ({ state }) => {
        let key = "unknownAvoid";
        if (state.vertical === 1) {
          key = "northSouth";
        } else if (state.horizontal === 1) {
          key = "eastWest";
        }
        return { alerts: [callout(key, info)] };
      },
    },
    {
      id: "raw-steel-buster",
      eventKind: "headMarker",
      match: { markerId: "0258" },
      condition: (context) => context.world.player.isRole("tank") || isYou(context),
      response: responses.sharedTankBuster(),
    },
    {
      id: "raw-steel-spread",
      eventKind: "headMarker",
      match: { markerId: "0137" },
      condition: isYou,
      response: responses.spread(),
    },
    {
      id: "charybdistopia",
      eventKind: "StartsUsing",
      match: { abilityId: "B3D7", source: boss },
      alert: callout("hpToOne", info),
    },
    {
      id: "one-and-only",
      eventKind: "StartsUsing",
      match: { abilityId: "B3DC", source: boss },
      delayMs: beforeCastEnds(5000),
      response: responses.aoe(),
    },
    {
      id: "cosmic-kiss",
      eventKind: "StartsUsing",
      match: { abilityId: "B3DE", source: "Comet" },
      suppressMs: 1000,
      alert: callout("global.getTowers", info),
    },
    {
      id: "foregone-fatality",
      eventKind: "Tether",
      match: { id: "0164" },
      suppressMs: 9000,
      postRun: ({ world }) => ({
        alerts: [
          callout("global.tankTethers", {
            severity: world.player.isRole("tank") ? "alert" : "info",
          }),
        ],
      }),
    },
    {
      id: "massive-meteor",
      eventKind: "headMarker",
      match: { markerId: "013E" },
      postRun: (context) =>
        responses
          .stack(!isYou(context) && context.world.player.isRole("tank") ? info : {})
          .evaluate(context),
    },
    {
      id: "double-tyrannhilation",
      eventKind: "StartsUsing",
      match: { abilityId: "B3E5", source: boss },
      alert: callout("hide"),
    },
    {
      id: "flatliner",
      eventKind: "StartsUsing",
      match: { abilityId: "B3E8", source: boss },
      alert: callout("flatliner", info),
    },
    {
      id: "majestic-meteor",
      eventKind: "StartsUsing",
      match: { abilityId: "B3E9", source: boss },
      alert: callout("puddles", info),
    },
    {
      id: "mammoth-meteor",
      eventKind: "StartsUsingExtra",
      match: { id: "B3EC" },
      suppressMs: 1000,
      postRun: ({ event }) => {
        if (event.x === 100 || event.y === 100) {
          return { diagnostic: "insufficientEvidence" };
        }
        const northeastSouthwest = event.x > 100 !== event.y > 100;
        return { alerts: [callout(northeastSouthwest ? "nwse" : "nesw", info)] };
      },
    },
    {
      id: "explosion",
      eventKind: "StartsUsing",
      match: { abilityId: "B3ED", source: boss },
      suppressMs: 1000,
      alert: callout("knockbackTowers"),
    },
    {
      id: "avalanche-west",
      eventKind: "StartsUsing",
      match: { abilityId: ["B3F3", "B3F5"], source: boss },
      alert: callout("westTower", info),
    },
    {
      id: "avalanche-east",
      eventKind: "StartsUsing",
      match: { abilityId: ["B3EF", "B3F1"], source: boss },
      alert: callout("eastTower", info),
    },
    {
      id: "avalanche-north",
      eventKind: "StartsUsing",
      match: { abilityId: ["B3F0", "B3F6"], source: boss },
      delayMs: beforeCastEnds(6000),
      alert: callout("north", info),
    },
    {
      id: "avalanche-south",
      eventKind: "StartsUsing",
      match: { abilityId: ["B3F2", "B3F4"], source: boss },
      delayMs: beforeCastEnds(6000),
      alert: callout("south", info),
    },
    {
      id: "heartbreak-kick",
      eventKind: "StartsUsing",
      match: { abilityId: "B3FF", source: boss },
      alert: callout("towerStack", { durationMs: 9000 }),
    },
    {
      id: "great-wall-of-fire",
      eventKind: "headMarker",
      match: { markerId: "0256" },
      response: responses.sharedTankBuster(),
    },
  ],
} satisfies EncounterDefinition<State>);
