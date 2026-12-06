import {
  type Direction8,
  type EncounterDefinition,
  type RuleContext,
  beforeCastEnds,
  callout,
  cardinals,
  defineEncounter,
  intercardinals,
  isYou,
  matchTable,
  onCast,
  responses,
  rotate8,
} from "$src/content/api";

const ambujam = "Ambujam";
const chariot = "Armored Chariot";
const kapikulu = "Kapikulu";

type Cardinal = (typeof cardinals)[number];
type Intercardinal = (typeof intercardinals)[number];
type TentacleEffect = { location: string; flags: string; atMs: number };
type State = { effects: TentacleEffect[] };

const cyanLocation = "10";
const scarletLocation = "11";
const tentacleDirections = matchTable("flags", [
  ["00080004", { cyan: "S", scarlet: "NW" }],
  ["00200004", { cyan: "W", scarlet: "NE" }],
  ["00800004", { cyan: "N", scarlet: "SE" }],
  ["02000004", { cyan: "E", scarlet: "SW" }],
] as const);
type Wedges = Partial<Record<Intercardinal, readonly [Cardinal, Intercardinal]>>;
const safeWedges = {
  N: { SE: ["W", "SW"], SW: ["E", "SE"] },
  E: { NW: ["S", "SW"], SW: ["N", "NW"] },
  S: { NW: ["E", "NE"], NE: ["W", "NW"] },
  W: { NE: ["S", "SE"], SE: ["N", "NE"] },
} satisfies Record<Cardinal, Wedges>;
const digDelayMs = 2300;
// The closest authored Digs are 26.8s apart. Evidence cannot survive into the next Dig
// when the earlier effect and its delayed resolution are absent.
const tentacleEvidenceMs = 20_000;
const initialState = (): State => ({ effects: [] });

function safeDirections(
  abilityId: string,
  effects: readonly TentacleEffect[],
): readonly Direction8[] {
  const scarlet = effects.find(({ location }) => location === scarletLocation);
  const scarletDirection = scarlet && tentacleDirections.get(scarlet.flags)?.scarlet;
  if (scarletDirection === undefined) {
    return [];
  }
  if (abilityId === "6F55") {
    return effects.length === 1 ? [rotate8(scarletDirection, 4)] : [];
  }
  const cyan = effects.find(({ location }) => location === cyanLocation);
  const cyanDirection = cyan && tentacleDirections.get(cyan.flags)?.cyan;
  if (cyanDirection === undefined || effects.length !== 2) {
    return [];
  }
  const wedges: Wedges = safeWedges[cyanDirection];
  return wedges[scarletDirection] ?? [];
}

function tentacleDig({ event, nowMs, state }: RuleContext<"ActionExecution", State>) {
  const recent = state.effects.filter(({ atMs }) => nowMs - atMs < tentacleEvidenceMs);
  const [direction, otherDirection] = safeDirections(event.abilityId, recent);
  const severity = "info";
  const next = { ...state, effects: [] };
  if (direction === undefined) {
    return { state: next, alerts: [callout("avoidTentacleExplosions", { severity })] };
  }
  if (otherDirection === undefined) {
    return {
      state: next,
      alerts: [callout("safeDirection", { severity, values: { direction } })],
    };
  }
  return {
    state: next,
    alerts: [callout("safeWedge", { severity, values: { direction, otherDirection } })],
  };
}

export const encounter = defineEncounter({
  id: "ew-dungeon-alzadaals-legacy",
  zoneId: "41A",
  initialState,
  triggers: [
    onCast(
      "big-wave",
      { abilityId: "6F60", source: ambujam },
      callout("global.bleedAoe", { severity: "info" }),
    ),
    {
      id: "ambujam-seal",
      eventKind: "SystemLogMessage",
      match: { id: "7DC", param1: "103E" },
      updateState: initialState,
    },
    {
      id: "tentacle-path",
      eventKind: "MapEffect",
      match: { flags: tentacleDirections.keys, location: [cyanLocation, scarletLocation] },
      updateState: ({ state, event, nowMs }) => ({
        ...state,
        effects: [
          ...state.effects.filter(({ atMs }) => nowMs - atMs < tentacleEvidenceMs),
          { flags: event.flags, location: event.location, atMs: nowMs },
        ],
      }),
    },
    {
      id: "tentacle-dig",
      eventKind: "ActionExecution",
      match: { abilityId: ["6F55", "6F59"], source: ambujam },
      delayMs: digDelayMs,
      task: { cancelOn: { triggerId: "ambujam-seal" } },
      postRun: tentacleDig,
    },
    onCast(
      "fountain",
      { abilityId: "731A", source: ambujam },
      callout("dodgeFountains", { severity: "info" }),
    ),
    onCast("diffusion-ray", { abilityId: "6F1E", source: chariot }, responses.aoe()),
    onCast("rail-cannon", { abilityId: "6F1F", source: chariot }, responses.tankBuster()),
    {
      id: "articulated-bits",
      eventKind: "StartsUsing",
      match: { abilityId: "6F19", source: chariot },
      suppressMs: 5000,
      alert: callout("avoidBitLasers", { severity: "info" }),
    },
    {
      id: "graviton-cannon",
      eventKind: "StartsUsing",
      match: { abilityId: "7373", source: chariot },
      condition: isYou,
      delayMs: beforeCastEnds(4000),
      response: responses.spread(),
    },
    onCast("billowing-bolts", { abilityId: "6F70", source: kapikulu }, responses.aoe()),
    onCast(
      "spin-out",
      { abilityId: "6F63", source: kapikulu },
      callout("avoidSpikes", { severity: "info" }),
    ),
    onCast(
      "power-serge",
      { abilityId: "6F6A", source: kapikulu },
      callout("avoidTetheredColor", { severity: "info" }),
    ),
    {
      id: "magnitude-opus",
      eventKind: "headMarker",
      match: { markerId: "00A1" },
      response: responses.stack(),
    },
    {
      id: "rotary-gale",
      eventKind: "headMarker",
      match: { markerId: "0060" },
      condition: isYou,
      response: responses.spread(),
    },
    onCast("crewel-slice", { abilityId: "6F72", source: kapikulu }, responses.tankBuster()),
  ],
} satisfies EncounterDefinition<State>);
