import {
  type ActorReference,
  type EncounterDefinition,
  type EncounterTrigger,
  callout,
  defineEncounter,
  direction8,
  headingBearingRadians,
  isYou,
  missingPositionRequest,
  positionEvidence,
  responses,
  rotate8,
} from "$src/content/api";

type MoveAfter = "laser" | "orb";
type State = {
  turrets: string[];
  tethers: Record<string, ActorReference | null>;
  orbs: string[];
  moveAfter: MoveAfter | null;
};

const gargant = "Gargant";
const soldier = "Soldier S0";
const valia = "Valia Pira";
const turret = "Coordinate Turret";
const mapFlags = "00020001";
const turretLocations = ["1F", "21", "23", "25"] as const;
const orbLocations = [
  "0D",
  "0E",
  "10",
  "11",
  "12",
  "13",
  "14",
  "15",
  "16",
  "17",
  "18",
  "19",
  "1A",
  "1C",
] as const;
const safeTurretQuadrants: Partial<Record<string, string>> = {
  "21,23": "SW",
  "1F,23": "SE",
  "21,25": "NW",
  "1F,25": "NE",
};
const marchPatterns: Partial<
  Record<string, { first: string; second: string; moveAfter: MoveAfter | null }>
> = {
  "16,1A": { first: "SE", second: "NE", moveAfter: null },
  "0E,17": { first: "NW", second: "NE", moveAfter: null },
  "15,16": { first: "NW", second: "NE", moveAfter: null },
  "13,15": { first: "SW", second: "NW", moveAfter: null },
  "0E,10,19": { first: "SE", second: "NE", moveAfter: "laser" },
  "11,16,18": { first: "NE", second: "SE", moveAfter: "orb" },
  "12,14,15": { first: "SE", second: "NE", moveAfter: "orb" },
  "0D,1A,1C": { first: "NE", second: "SE", moveAfter: "laser" },
};
const info = { severity: "info" } as const;
const headingEvidence = { required: "heading", maxAgeMs: 1000 } as const;

const sectorBisector = {
  id: "sector-bisector",
  eventKind: "ActionEffect",
  match: { abilityId: ["A89B", "A89C"], source: soldier },
  suppressMs: 8000,
  capture: ({ event, state }) => ({ clone: state.tethers[event.sourceId] ?? null }),
  request: ({ world, capture }) =>
    capture.clone === null
      ? undefined
      : missingPositionRequest(world, [capture.clone], headingEvidence, {
          maxAgeMs: 1000,
          timeoutMs: 1000,
        }),
  postRun: ({ event, world, state, capture, query }) => {
    const next = { ...state, tethers: {} };
    const clone = capture.clone;
    if (clone === null) {
      return { state: next, diagnostic: "insufficientEvidence" };
    }
    const sample = positionEvidence(
      world,
      clone.id,
      { ...headingEvidence, generation: clone.generation },
      query,
    );
    if (sample === undefined) {
      return { state: next, diagnostic: "insufficientEvidence" };
    }
    const facing = direction8(headingBearingRadians(sample.heading));
    const safe = rotate8(facing, event.abilityId === "A89B" ? 2 : -2);
    return { state: next, alerts: [callout("safeHalf", { values: { direction: safe } })] };
  },
} satisfies EncounterTrigger<State, { clone: ActorReference | null }>;

export const encounter = defineEncounter({
  id: "dt-dungeon-the-underkeep",
  zoneId: "4F2",
  initialState: (): State => ({ turrets: [], tethers: {}, orbs: [], moveAfter: null }),
  triggers: [
    {
      id: "chilling-chirp",
      eventKind: "StartsUsing",
      match: { abilityId: "A633", source: gargant },
      response: responses.aoe(),
    },
    {
      id: "almighty-racket",
      eventKind: "StartsUsing",
      match: { abilityId: "A632", source: gargant },
      response: responses.getBehind(),
    },
    {
      id: "aerial-ambush",
      eventKind: "ActorControlExtra",
      match: { category: "003F", param1: "1C" },
      alert: callout("watchForDash", info),
    },
    {
      id: "sedimentary-debris",
      eventKind: "StartsUsing",
      match: { abilityId: "A898", source: gargant },
      condition: isYou,
      response: responses.spread(),
    },
    {
      id: "trap-jaws",
      eventKind: "StartsUsing",
      match: { abilityId: "A634", source: gargant },
      response: responses.tankBuster(),
    },
    {
      id: "field-of-scorn",
      eventKind: "StartsUsing",
      match: { abilityId: "A653", source: soldier },
      response: responses.aoe(),
    },
    {
      id: "thunderous-slash",
      eventKind: "StartsUsing",
      match: { abilityId: "A880", source: soldier },
      response: responses.tankBuster(),
    },
    {
      id: "collect-turrets",
      eventKind: "MapEffect",
      match: { flags: mapFlags, location: turretLocations },
      condition: ({ event, state }) => !state.turrets.includes(event.location),
      updateState: ({ event, state }) => ({
        ...state,
        turrets: [...state.turrets, event.location],
      }),
    },
    {
      id: "ordered-fire",
      eventKind: "StartsUsing",
      match: { abilityId: "A64C", source: soldier },
      delayMs: 500,
      postRun: ({ state }) => {
        const layout = turretLocations.filter((location) => state.turrets.includes(location));
        const direction = safeTurretQuadrants[layout.join(",")];
        return {
          state: { ...state, turrets: [] },
          alerts: [
            direction === undefined
              ? callout("global.spread", { severity: "alert" })
              : callout("spreadQuadrant", { values: { direction } }),
          ],
        };
      },
    },
    {
      id: "collect-clone-tether",
      eventKind: "Tether",
      match: { id: "0147", target: soldier },
      updateState: ({ event, state, world }) => ({
        ...state,
        tethers: { ...state.tethers, [event.sourceId]: world.actor(event.targetId).reference },
      }),
    },
    sectorBisector,
    {
      id: "entropic-sphere",
      eventKind: "StartsUsing",
      match: { abilityId: "A61D", source: valia },
      updateState: ({ state }) => ({ ...state, orbs: [], moveAfter: null }),
      response: responses.aoe(),
    },
    {
      id: "electray",
      eventKind: "StartsUsing",
      match: { abilityId: "A87A", source: turret },
      condition: ({ state }) => state.moveAfter === null,
      suppressMs: 2000,
      alert: callout("dodgeWallTurrets", info),
    },
    {
      id: "electric-field",
      eventKind: "StartsUsing",
      match: { abilityId: "A617", source: valia },
      alert: callout("spreadExpandingCones", info),
    },
    {
      id: "neutralize-front-lines",
      eventKind: "StartsUsing",
      match: { abilityId: "A6F2", source: valia },
      alert: callout("behindAndSpread"),
    },
    {
      id: "deterrent-pulse",
      eventKind: "StartsUsing",
      match: { abilityId: "A62C", source: valia },
      condition: (context) => context.event.target !== "" && !isYou(context),
      alert: callout("lineStackOn", info),
      resolve: ({ event }) => ({ player: event.target }),
    },
    {
      id: "collect-coordinate-orbs",
      eventKind: "MapEffect",
      match: { flags: mapFlags, location: orbLocations },
      condition: ({ event, state }) => !state.orbs.includes(event.location),
      updateState: ({ event, state }) => ({ ...state, orbs: [...state.orbs, event.location] }),
    },
    {
      id: "coordinate-march",
      eventKind: "StartsUsing",
      match: { abilityId: "A611", source: valia },
      delayMs: 500,
      postRun: ({ state }) => {
        const layout = orbLocations.filter((location) => state.orbs.includes(location));
        const pattern = marchPatterns[layout.join(",")];
        const next = { ...state, orbs: [], moveAfter: pattern?.moveAfter ?? null };
        if (pattern === undefined) {
          const count = state.orbs.length;
          return {
            state: next,
            diagnostic: "insufficientEvidence",
            alerts:
              count === 2 || count === 3
                ? [callout("global.dirUnknown", { durationMs: 9000 })]
                : [],
          };
        }
        const { first, second, moveAfter } = pattern;
        const timing = { durationMs: 9000 };
        return {
          state: next,
          alerts: [
            moveAfter === null
              ? callout("marchRoute", { ...timing, values: { first, second } })
              : callout("marchRouteThenMove", {
                  ...timing,
                  values: { first, second, move: moveAfter },
                }),
          ],
        };
      },
    },
    {
      id: "move-after-wall-laser",
      eventKind: "ActionEffect",
      match: { abilityId: "A87A", source: turret },
      condition: ({ state }) => state.moveAfter === "laser",
      updateState: ({ state }) => ({ ...state, moveAfter: null }),
      alert: callout("global.move", info),
    },
    {
      id: "move-after-orb",
      eventKind: "ActionEffect",
      match: { abilityId: "A6F1", source: "Coordinate Bit" },
      condition: ({ state }) => state.moveAfter === "orb",
      updateState: ({ state }) => ({ ...state, moveAfter: null }),
      alert: callout("global.move", info),
    },
  ],
} satisfies EncounterDefinition<State>);
