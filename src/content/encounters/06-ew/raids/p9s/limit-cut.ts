import {
  type Direction8,
  type EncounterTrigger,
  actionExecutionKey,
  bearingRadians,
  callout,
  direction8,
  hasCoordinate,
  isYou,
  rotate8,
} from "$src/content/api";

export const boss = "Kokytos";
export const firstMarker = 0x01d4;

type Orb = { dir: Direction8; order: number | null };
type LimitCut = {
  chimeric: boolean;
  number: number | null;
  players: readonly string[];
  orbs: Readonly<Record<string, Orb>>;
  dashIndex: number;
  towerIndex: number;
  scrambleAction: string | null;
};

export type State = {
  offset: number | null;
  busterOnYou: boolean;
  dualspell: "partners" | "protean" | null;
  combination: "front" | "rear" | null;
  limitCut: LimitCut;
};

const stages = [
  { dash: 2, soak: 6 },
  { dash: 4, soak: 8 },
  { dash: 6, soak: 2 },
  { dash: 8, soak: 4 },
];
const firstAssignments = new Map([
  [2, "firstDash"],
  [4, "secondDash"],
  [6, "firstTower"],
  [8, "secondTower"],
]);

export function newLimitCut(chimeric = false): LimitCut {
  return {
    chimeric,
    number: null,
    players: [],
    orbs: {},
    dashIndex: 0,
    towerIndex: 0,
    scrambleAction: null,
  };
}

export function markerNumber(state: Readonly<State>, raw: string): number {
  return Number.parseInt(raw, 16) - (state.offset ?? 0);
}

function assignmentNumber(state: Readonly<State>, raw: string) {
  const number = markerNumber(state, raw) - 0x004e;
  return number >= 1 && number <= 8 ? number : undefined;
}

function dashCall(number: number | null, dashIndex: number) {
  const stage = stages[dashIndex];
  if (stage === undefined || number === null) {
    return undefined;
  }
  if (number === stage.dash) {
    return "baitDash";
  }
  return number === stage.soak ? "soakTower" : undefined;
}

const nextDash = {
  id: "next-dash",
  eventKind: "ActionExecution",
  match: { abilityId: "8180", source: boss },
  condition: ({ state }) => !state.limitCut.chimeric,
  updateState: ({ state }) => ({
    ...state,
    limitCut: {
      ...state.limitCut,
      dashIndex: state.limitCut.dashIndex + 1,
    },
  }),
  capture: ({ state }) => ({
    message: dashCall(state.limitCut.number, state.limitCut.dashIndex) ?? null,
  }),
  delayMs: ({ capture }) => (capture.message === "soakTower" ? 1000 : 0),
  task: { policy: "replacePending", cancelOn: { triggerId: "chimeric" } },
  postRun: ({ capture }) => ({
    alerts: capture.message === null ? [] : [callout(capture.message)],
  }),
} satisfies EncounterTrigger<State, { message: string | null }>;

const sharedRules = [
  {
    id: "limit-cut-orb",
    eventKind: "AddedCombatant",
    match: { name: "Ball of Levin", level: "5A" },
    updateState: ({ state, event, world }) => {
      const id = world.actor(event.id).id;
      const { x, y } = event;
      if (id === undefined || !hasCoordinate(x) || !hasCoordinate(y)) {
        return state;
      }
      const bearing = bearingRadians({ x: 100, y: 100 }, { x, y });
      if (bearing === undefined) {
        return state;
      }
      const { limitCut } = state;
      const orbs = { ...limitCut.orbs, [id]: { dir: direction8(bearing), order: null } };
      return { ...state, limitCut: { ...limitCut, orbs } };
    },
  },
  {
    id: "limit-cut-marker",
    eventKind: "headMarker",
    condition: ({ state, event }) =>
      !state.limitCut.chimeric && assignmentNumber(state, event.markerId) !== undefined,
    postRun: ({ state, event, world }) => {
      const { limitCut } = state;
      const number = assignmentNumber(state, event.markerId);
      const id = world.actor(event.targetId).id;
      if (id === undefined || number === undefined) {
        return {};
      }
      const orb = limitCut.orbs[id];
      if (orb !== undefined && number % 2 === 1) {
        const orbs = { ...limitCut.orbs, [id]: { ...orb, order: number } };
        return { state: { ...state, limitCut: { ...limitCut, orbs } } };
      }
      const message = firstAssignments.get(number);
      if (message === undefined || limitCut.players.includes(id)) {
        return {};
      }
      const players = [...limitCut.players, id];
      const onYou = world.player.matches(id);
      const next = { ...limitCut, players, number: onYou ? number : limitCut.number };
      const alerts = [];
      if (onYou) {
        alerts.push(
          callout(message, {
            severity: "info",
            durationMs: 30000,
            speechKey: "limitCutNumber",
            values: { number },
          }),
        );
      } else if (players.length === 4 && next.number === null) {
        alerts.push(callout("defamationLater", { severity: "info" }));
      }
      return { state: { ...state, limitCut: next }, alerts };
    },
  },
  {
    id: "limit-cut-rotation",
    eventKind: "StartsUsing",
    match: { abilityId: "817D", source: boss },
    delayMs: 1500,
    task: { policy: "replacePending", cancelOn: { triggerId: "chimeric" } },
    postRun: ({ state }) => {
      const orbs = Object.values(state.limitCut.orbs);
      const first = orbs.find(({ order }) => order === 1);
      const second = orbs.find(({ order }) => order === 3);
      if (first === undefined || second === undefined) {
        return { diagnostic: "insufficientEvidence" };
      }
      const clockwise = rotate8(first.dir, 2) === second.dir;
      if (!clockwise && rotate8(first.dir, -2) !== second.dir) {
        return { diagnostic: "insufficientEvidence" };
      }
      return {
        alerts: [
          callout("orbRotation", {
            severity: "info",
            values: { dir: first.dir, rotation: clockwise ? "cw" : "ccw" },
          }),
        ],
      };
    },
  },
  {
    id: "limit-cut-tower",
    eventKind: "ActionExecution",
    match: { abilityId: ["8181", "8182"], source: boss },
    condition: ({ state }) => !state.limitCut.chimeric,
    suppressMs: 1000,
    postRun: ({ state }) => {
      const { limitCut } = state;
      // Each Firemeld is followed by this tower resolution, including when nobody soaks.
      const towerIndex = Math.max(limitCut.towerIndex + 1, limitCut.dashIndex);
      const message =
        towerIndex > limitCut.dashIndex ? dashCall(limitCut.number, towerIndex) : undefined;
      return {
        state: {
          ...state,
          limitCut: {
            ...limitCut,
            towerIndex,
            dashIndex: towerIndex,
          },
        },
        alerts: message === undefined ? [] : [callout(message)],
      };
    },
  },
  {
    id: "first-dash",
    eventKind: "ActionEffect",
    match: { abilityId: "817D", source: boss },
    condition: ({ state, event }) =>
      !state.limitCut.chimeric &&
      state.limitCut.dashIndex === 0 &&
      state.limitCut.scrambleAction !== actionExecutionKey(event),
    postRun: ({ state, event }) => {
      const message = dashCall(state.limitCut.number, 0);
      return {
        state: {
          ...state,
          limitCut: { ...state.limitCut, scrambleAction: actionExecutionKey(event) },
        },
        alerts: message === undefined ? [] : [callout(message)],
      };
    },
  },
  {
    id: "chimeric",
    eventKind: "StartsUsing",
    match: { abilityId: "81BB", source: boss },
    updateState: ({ state }) => ({ ...state, limitCut: newLimitCut(true) }),
  },
  {
    id: "chimeric-number",
    eventKind: "headMarker",
    condition: (context) => {
      const { state, event } = context;
      const number = assignmentNumber(state, event.markerId);
      return state.limitCut.chimeric && isYou(context) && number !== undefined && number <= 4;
    },
    postRun: ({ state, event }) => {
      const number = assignmentNumber(state, event.markerId);
      return number === undefined
        ? {}
        : {
            alerts: [
              callout("limitCutNumber", {
                severity: "info",
                durationMs: 20000,
                values: { number },
              }),
            ],
          };
    },
  },
  {
    id: "chimeric-defamation",
    eventKind: "headMarker",
    condition: (context) => {
      const { state, event } = context;
      const number = assignmentNumber(state, event.markerId);
      return state.limitCut.chimeric && isYou(context) && number !== undefined && number <= 4;
    },
    delayMs: ({ state, event }) => 1000 + 3000 * (assignmentNumber(state, event.markerId) ?? 1),
    task: { policy: "replacePending", cancelOn: { triggerId: "chimeric" } },
    alert: callout("defamation", { severity: "alarm" }),
  },
  {
    id: "defamation-marker",
    eventKind: "headMarker",
    condition: (context) =>
      isYou(context) && markerNumber(context.state, context.event.markerId) === 0x014a,
    alert: callout("defamation", { severity: "alarm" }),
  },
] satisfies readonly EncounterTrigger<State>[];

export const limitCutTriggers = [...sharedRules, nextDash] as const;
