import {
  type EncounterDefinition,
  type EncounterTrigger,
  type RuleContext,
  callout,
  defineEncounter,
  onCast,
} from "$src/content/api";
import { sortBy } from "es-toolkit";

const boss = "Themis";
type Phase = "messengers" | "darkLight" | "letter";
type Color = "dark" | "light";
type Tether = { sourceId: string; targetId: string; name: string };
type Bond = { buddyId: string; buddyName: string; name: string; range: "Near" | "Far" };
type State = {
  offset: number | null;
  phase: Phase | null;
  upheld: readonly Tether[];
  divisive: Color | null;
  colors: Readonly<Record<string, Color>>;
  bonds: Readonly<Record<string, Bond>>;
  darkLightCalled: boolean;
  cylinders: Readonly<Record<string, 0 | 1>>;
  styx: number;
  dike: { atMs: number; abilityId: string; onYou: boolean; called: boolean } | null;
};
const phaseByCast = new Map<string, Phase>([
  ["8219", "messengers"],
  ["81FE", "darkLight"],
  ["87D2", "letter"],
]);
const directionByPattern = new Map([
  ["001", "NW"],
  ["010", "E"],
  ["011", "NE"],
  ["100", "SW"],
  ["101", "W"],
  ["110", "SE"],
]);
const firstMarker = 0x01db;
const darkLightTethers = ["00EC", "00ED", "00EE", "00EF", "00F0", "00F1"] as const;

function dike({ event, state, world, nowMs }: RuleContext<"StartsUsing", State>) {
  const first = state.dike;
  const isYou = world.player.matches(event.targetId);
  if (first === null || nowMs - first.atMs >= 1000) {
    return {
      state: {
        ...state,
        dike: { atMs: nowMs, abilityId: event.abilityId, onYou: isYou, called: false },
      },
    };
  }
  if (first.called || first.abilityId === event.abilityId) {
    return {};
  }
  let alert = callout("tankBusters", { severity: "info" });
  if (first.onYou || isYou) {
    alert = world.player.isRole("tank")
      ? callout("tankBusterAndSwap")
      : callout("global.tankBusterOnYou", { severity: "alarm" });
  }
  return { state: { ...state, dike: { ...first, called: true } }, alerts: [alert] };
}

function upheldDark({ state, world }: RuleContext<"StartsUsing", State>) {
  const [first] = state.upheld;
  let alert = callout("upheldGeneric", { durationMs: 6000 });
  if (first !== undefined && state.upheld.length === 1) {
    alert = world.player.matches(first.targetId)
      ? callout("upheldPersonal", { durationMs: 6000, severity: "alarm" })
      : callout("upheldNamed", { durationMs: 6000, values: { player: first.name } });
  }
  return { state: { ...state, upheld: [] }, alerts: [alert] };
}

function upheldAdd({ state, event, world }: RuleContext<"StartsUsing", State>) {
  const tether = state.upheld.find(({ sourceId }) => world.actor(sourceId).matches(event.sourceId));
  let alert = callout("partyStack");
  if (tether !== undefined) {
    alert = world.player.matches(tether.targetId)
      ? callout("tankTether", { severity: "alarm" })
      : callout("partyStackNamed", { values: { player: tether.name } });
  }
  return { state: { ...state, upheld: [] }, alerts: [alert] };
}

function darkLight({ state, world }: RuleContext<"Tether", State>) {
  const me = world.player.id;
  if (me === undefined) {
    return { diagnostic: "insufficientEvidence" as const };
  }
  const bond = state.bonds[me];
  const color = state.colors[me];
  if (bond === undefined || color === undefined) {
    return { diagnostic: "insufficientEvidence" as const };
  }
  const role = world.actor(bond.buddyId).role() ?? "unknown";
  const alerts = [
    callout(`${color}${bond.range}`, {
      durationMs: 6000,
      values: { player: bond.buddyName, role },
    }),
  ];
  const others = Object.entries(state.bonds).filter(
    ([id, other]) => id !== me && id !== bond.buddyId && other.range === bond.range,
  );
  const [first, second] = sortBy(others, [([, other]) => other.name]);
  if (first !== undefined && second !== undefined) {
    alerts.push(
      callout(`other${bond.range}`, {
        severity: "info",
        durationMs: 6000,
        speechKey: undefined,
        values: { player1: first[1].name, player2: second[1].name },
      }),
    );
  }
  return { state: { ...state, darkLightCalled: true }, alerts };
}

const ordinaryCasts = [
  ["jury-light", "81E6", "proteanHealers", 6000],
  ["jury-dark", "81E7", "proteanPartners", 6000],
  ["messenger-light", "87B3", "healersOut", 8000],
  ["messenger-dark", "87B4", "partnersIn", 8000],
  ["dismissal-light", "8784", "knockbackHealers", 6000],
  ["dismissal-dark", "8785", "knockbackPartners", 6000],
  ["dark-portals", "820D", "darkPortals", 3000],
  ["light-portals", "820E", "lightPortals", 3000],
  ["dark-orbs", "820F", "darkOrbs", 6000],
  ["light-orbs", "8210", "lightOrbs", 6000],
  ["twofold-dark", "8211", "twofoldDark", 3000],
  ["twofold-light", "8212", "twofoldLight", 3000],
] as const;
const followups = [
  ["jury-light-followup", ["81E8"], "healerStacks"],
  ["jury-dark-followup", ["81E9"], "partners"],
  ["upheld-light-followup", ["81F2"], "outHealers"],
  ["upheld-dark-followup", ["81F3"], "inPartners"],
  ["dismissal-dark-followup", ["8785"], "inPartners"],
  ["dismissal-light-followup", ["8784"], "healersOut"],
] as const;
const followupRules = followups.map(([id, abilityId, key]): EncounterTrigger<State> => ({
  id,
  eventKind: "ActionEffect",
  match: { abilityId },
  suppressMs: 5000,
  alert: callout(key, { severity: "info", durationMs: 4000 }),
}));

export const encounter = defineEncounter({
  id: "ew-raid-p11s",
  zoneId: "480",
  initialState: (): State => ({
    offset: null,
    phase: null,
    upheld: [],
    divisive: null,
    colors: {},
    bonds: {},
    darkLightCalled: false,
    cylinders: {},
    styx: 4,
    dike: null,
  }),
  triggers: [
    {
      id: "marker-offset",
      eventKind: "headMarker",
      condition: ({ state }) => state.offset === null,
      updateState: ({ state, event }) => ({
        ...state,
        offset: Number.parseInt(event.markerId, 16) - firstMarker,
      }),
    },
    {
      id: "phase",
      eventKind: "StartsUsing",
      match: { abilityId: ["8219", "81FE", "87D2"], source: boss },
      updateState: ({ state, event }) => ({
        ...state,
        phase: phaseByCast.get(event.abilityId) ?? null,
        upheld: [],
        colors: {},
        bonds: {},
        darkLightCalled: false,
      }),
    },
    onCast(
      "eunomia",
      { abilityId: "822B", source: boss },
      callout("global.bleedAoe", { severity: "info" }),
    ),
    { id: "dike", eventKind: "StartsUsing", match: { abilityId: ["8230", "822F"] }, postRun: dike },
    ...ordinaryCasts.map(([id, abilityId, key, durationMs]) =>
      onCast(id, { abilityId, source: boss }, callout(key, { durationMs })),
    ),
    ...followupRules,
    {
      id: "record-upheld-tether",
      eventKind: "Tether",
      match: { id: "00F9" },
      updateState: ({ state, event, world }) => {
        const sourceId = world.actor(event.sourceId).id;
        const targetId = world.actor(event.targetId).id;
        if (sourceId === undefined || targetId === undefined) {
          return state;
        }
        const next = state.upheld.filter((tether) => tether.sourceId !== sourceId);
        return { ...state, upheld: [...next, { sourceId, targetId, name: event.target || "???" }] };
      },
    },
    {
      id: "upheld-light",
      eventKind: "StartsUsing",
      match: { abilityId: "87D3", source: boss },
      updateState: ({ state }) => ({ ...state, upheld: [] }),
      alert: callout("partyInOutHealers", { durationMs: 6000 }),
    },
    {
      id: "upheld-dark",
      eventKind: "StartsUsing",
      match: { abilityId: "87D4", source: boss },
      postRun: upheldDark,
    },
    {
      id: "upheld-add",
      eventKind: "StartsUsing",
      match: { abilityId: "87D1" },
      delayMs: ({ state }) => (state.phase === "messengers" ? 5700 : 0),
      task: { policy: "replacePending", cancelOn: { triggerId: "phase" } },
      postRun: upheldAdd,
    },
    {
      id: "upheld-add-followup",
      eventKind: "ActionEffect",
      match: { abilityId: "8221" },
      suppressMs: 5000,
      alert: callout("donut", { severity: "info" }),
    },
    {
      id: "perimeter-towers",
      eventKind: "ActionEffect",
      match: { abilityId: "8225" },
      condition: ({ state }) => state.phase === "letter",
      suppressMs: 5000,
      alert: callout("global.getTowers"),
    },
    {
      id: "divisive",
      eventKind: "StartsUsing",
      match: { abilityId: ["81EC", "81ED"], source: boss },
      postRun: ({ state, event }) => {
        const light = event.abilityId === "81EC";
        return {
          state: { ...state, divisive: light ? "light" : "dark" },
          alerts: [callout(light ? "sidesHealers" : "sidesPartners", { durationMs: 6000 })],
        };
      },
    },
    {
      id: "divisive-followup",
      eventKind: "ActionEffect",
      match: { abilityId: "81EE" },
      suppressMs: 5000,
      postRun: ({ state }) => {
        const { divisive } = state;
        if (divisive === null) {
          return {};
        }
        const alert = callout(divisive === "light" ? "healersOut" : "inPartners", {
          severity: "info",
          durationMs: 4000,
        });
        return { state: { ...state, divisive: null }, alerts: [alert] };
      },
    },
    {
      id: "dark-light-color",
      eventKind: "GainsEffect",
      match: { effectId: ["DE1", "DE2", "DE3", "DE4"] },
      updateState: ({ state, event, world }) => {
        const id = world.actor(event.targetId).id;
        const light = event.effectId === "DE1" || event.effectId === "DE3";
        return id === undefined
          ? state
          : { ...state, colors: { ...state.colors, [id]: light ? "light" : "dark" } };
      },
    },
    {
      id: "dark-light-pair",
      eventKind: "Tether",
      match: { id: darkLightTethers },
      condition: ({ state }) => !state.darkLightCalled,
      updateState: ({ state, event, world }) => {
        const left = world.actor(event.sourceId).id;
        const right = world.actor(event.targetId).id;
        if (left === undefined || right === undefined) {
          return state;
        }
        const range = event.id === "00F0" || event.id === "00F1" ? "Near" : "Far";
        return {
          ...state,
          bonds: {
            ...state.bonds,
            [left]: {
              buddyId: right,
              buddyName: event.target || "???",
              name: event.source || "???",
              range,
            },
            [right]: {
              buddyId: left,
              buddyName: event.source || "???",
              name: event.target || "???",
              range,
            },
          },
        };
      },
      delayMs: 500,
      task: { policy: "keepPending", cancelOn: { triggerId: "phase" } },
      postRun: darkLight,
    },
    {
      id: "lightstream",
      eventKind: "headMarker",
      match: { target: "Arcane Cylinder" },
      postRun: ({ state, event, world }) => {
        const id = world.actor(event.targetId).id;
        const marker = Number.parseInt(event.markerId, 16) - (state.offset ?? 0);
        if (id === undefined || (marker !== 0x009c && marker !== 0x009d)) {
          return {};
        }
        const bit = marker === 0x009d ? 1 : 0;
        const cylinders = { ...state.cylinders, [id]: bit } satisfies Record<string, 0 | 1>;
        const ordered = sortBy(Object.entries(cylinders), [([actorId]) => actorId]);
        if (ordered.length < 3) {
          return { state: { ...state, cylinders } };
        }
        const pattern = ordered.map(([, value]) => value).join("");
        const direction = directionByPattern.get(pattern);
        return {
          state: { ...state, cylinders: {} },
          alerts: direction === undefined ? [] : [callout(`global.direction.${direction}`)],
        };
      },
    },
    {
      id: "lightstream-resolve",
      eventKind: "ActionEffect",
      match: { abilityId: "8207", source: "Arcane Cylinder" },
      condition: ({ state }) => Object.keys(state.cylinders).length > 0,
      updateState: ({ state }) => ({ ...state, cylinders: {} }),
    },
    {
      id: "styx",
      eventKind: "StartsUsing",
      match: { abilityId: "8217", source: boss },
      postRun: ({ state }) => {
        const styx = state.styx + 1;
        return {
          state: { ...state, styx },
          alerts: [callout("styx", { severity: "info", values: { num: styx } })],
        };
      },
    },
  ],
} satisfies EncounterDefinition<State>);
