import {
  type Direction8,
  type EncounterTriggers,
  type RuleContext,
  bearingRadians,
  callout,
  direction8,
  intercardinals,
  isCardinal,
  rotate8,
} from "$src/content/api";
import type { State } from "$src/content/encounters/07-dt/eureka/occult-crescent-south-horn/state";
import { hasCoordinate } from "$src/content/geometry";

export const starsCenter = { x: -800, y: 360 };
type Color = "red" | "blue";
type StackEvidence = { stacks: number; observedAt: number };

export type OozeState = {
  initial: boolean;
  status: StackEvidence | null;
  patterns: Record<Color, readonly Direction8[]>;
  tellActions: readonly string[];
  round: number | null;
  damage: { baseline: StackEvidence | null; colors: readonly Color[] } | null;
};

export function initialOoze(): OozeState {
  return {
    initial: true,
    status: null,
    patterns: { red: [], blue: [] },
    tellActions: [],
    round: null,
    damage: null,
  };
}

const effects = ["1159", "115A"] as const;
const hits = ["A5E3", "A5E4"] as const;
const hitColor = (id: string): Color => (id === "A5E3" ? "red" : "blue");
const colorSign = (color: Color): number => (color === "red" ? 1 : -1);
const soakColor = (stacks: number): Color => (stacks > 0 ? "blue" : "red");

function safeOozeSpots(red: Direction8 | undefined, blue: Direction8 | undefined): Direction8[] {
  if (
    red === undefined ||
    blue === undefined ||
    red === blue ||
    isCardinal(red) ||
    isCardinal(blue)
  ) {
    return [];
  }
  const open = intercardinals.filter((direction) => direction !== red && direction !== blue);
  const [first, second] = open;
  if (first === undefined || second === undefined) {
    return [];
  }
  if (rotate8(first, 2) === second) {
    return [rotate8(first, 1)];
  }
  if (rotate8(second, 2) === first) {
    return [rotate8(second, 1)];
  }
  return open;
}

function initialOozeCall(ooze: OozeState) {
  const [red] = ooze.patterns.red;
  const [blue] = ooze.patterns.blue;
  if (red === undefined || blue === undefined) {
    return undefined;
  }
  const stacks = ooze.status?.stacks;
  if (stacks === undefined || stacks === 0) {
    return callout("oozeFirstBoth", { severity: "info", values: { red, blue } });
  }
  return callout("oozeSoak", {
    severity: "info",
    values: { direction: soakColor(stacks) === "red" ? red : blue },
  });
}

function previewOozeRoute(ooze: OozeState, color: Color) {
  const stacks = ooze.status?.stacks;
  if (stacks === undefined || stacks === 0) {
    const [first, second, third, fourth] = ooze.patterns[color];
    if (
      fourth === undefined ||
      first === undefined ||
      second === undefined ||
      third === undefined
    ) {
      return undefined;
    }
    return {
      messageKey: "oozeColorRoute",
      severity: "info" as const,
      durationMs: 3000,
      values: { color, first, second, third, fourth },
    };
  }
  if (ooze.patterns.red.length !== 4 || ooze.patterns.blue.length !== 4 || Math.abs(stacks) > 3) {
    return undefined;
  }
  const route: Direction8[] = [];
  for (let index = 0; index < 4; index += 1) {
    const direction =
      index < Math.abs(stacks)
        ? ooze.patterns[soakColor(stacks)][index]
        : safeOozeSpots(ooze.patterns.red[index], ooze.patterns.blue[index])[0];
    if (direction === undefined) {
      return undefined;
    }
    route.push(direction);
  }
  const [first, second, third, fourth] = route;
  if (first === undefined || second === undefined || third === undefined || fourth === undefined) {
    return undefined;
  }
  return {
    messageKey: "oozeRoute",
    severity: "info" as const,
    durationMs: 3000,
    values: { first, second, third, fourth },
  };
}

function nextOozeCall(ooze: OozeState, hit: boolean) {
  const index = ooze.round;
  const damage = ooze.damage;
  if (index === null || index >= 4 || damage === null) {
    return undefined;
  }
  let stacks = ooze.status?.stacks;
  if (
    hit &&
    damage.baseline !== null &&
    ooze.status?.observedAt === damage.baseline.observedAt &&
    ooze.status.stacks === damage.baseline.stacks
  ) {
    stacks = damage.colors.reduce(
      (current, color) => current + colorSign(color),
      damage.baseline.stacks,
    );
  }
  if (stacks === undefined) {
    return undefined;
  }
  if (stacks !== 0) {
    const direction = ooze.patterns[soakColor(stacks)][index];
    return direction === undefined ? undefined : callout("oozeSoak", { values: { direction } });
  }
  const [first, second] = safeOozeSpots(ooze.patterns.red[index], ooze.patterns.blue[index]);
  if (first === undefined) {
    return undefined;
  }
  return second === undefined
    ? callout("oozeDirection." + first)
    : callout("oozeSafePair", { values: { first, second } });
}

function readOozeTell({ event, state }: RuleContext<"ActionEffect", State>) {
  const ooze = state.ooze;
  const color = event.abilityId === "A5DF" ? "red" : "blue";
  const key = event.sourceId + ":" + event.actionSequence;
  const { x, y } = event.sourceSnapshot;
  if (
    !hasCoordinate(x) ||
    !hasCoordinate(y) ||
    ooze.tellActions.includes(key) ||
    ooze.patterns[color].length >= 4
  ) {
    return undefined;
  }
  const bearing = bearingRadians(starsCenter, { x, y });
  if (bearing === undefined) {
    return undefined;
  }
  const direction = direction8(bearing);
  if (isCardinal(direction)) {
    return undefined;
  }
  const patterns = { ...ooze.patterns, [color]: [...ooze.patterns[color], direction] };
  const next: OozeState = { ...ooze, patterns, tellActions: [...ooze.tellActions, key] };
  if (patterns.red.length === 4 && patterns.blue.length === 4 && next.round === null) {
    next.round = 0;
  }
  const first = patterns.red.length === 1 && patterns.blue.length === 1;
  const alert = first ? initialOozeCall(next) : previewOozeRoute(next, color);
  return { state: { ...state, ooze: next }, alerts: alert === undefined ? [] : [alert] };
}

export const oozeTriggers = [
  {
    id: "dead-stars-frozen-fallout-start",
    eventKind: "StartsUsing",
    match: { source: "Phobos", abilityId: "A5DD" },
    updateState: ({ state }) => ({
      ...state,
      ooze: { ...initialOoze(), status: state.ooze.status, round: 0 },
    }),
  },
  {
    id: "dead-stars-ooze-gain",
    eventKind: "GainsEffect",
    match: { effectId: effects },
    condition: ({ event, world }) => world.player.matches(event.targetId),
    postRun: ({ event, nowMs, state }) => {
      const count = Number.parseInt(event.count, 16);
      if (!Number.isSafeInteger(count) || count < 1) {
        return undefined;
      }
      const color: Color = event.effectId === "1159" ? "red" : "blue";
      const status = { stacks: count * colorSign(color), observedAt: nowMs };
      const announce = state.ooze.initial && state.ooze.status === null && count <= 3;
      return {
        state: { ...state, ooze: { ...state.ooze, status } },
        alerts: announce
          ? [callout("oozeInitialStacks", { severity: "info", values: { color, count } })]
          : [],
      };
    },
  },
  {
    id: "dead-stars-ooze-loss",
    eventKind: "LosesEffect",
    match: { effectId: effects },
    condition: ({ event, world }) => world.player.matches(event.targetId),
    updateState: ({ event, nowMs, state }) => {
      const active = state.ooze.status?.stacks;
      const lost = event.effectId === "1159" ? 1 : -1;
      // A late removal of one color must not clear the replacement color.
      if (active !== undefined && active !== 0 && Math.sign(active) !== lost) {
        return state;
      }
      return { ...state, ooze: { ...state.ooze, status: { stacks: 0, observedAt: nowMs } } };
    },
  },
  {
    id: "dead-stars-ooze-tells",
    eventKind: "ActionEffect",
    match: { source: ["Phobos", "Triton"], abilityId: ["A5DF", "A5E0"] },
    postRun: readOozeTell,
  },
  {
    id: "dead-stars-ooze-next-jump",
    eventKind: "StartsUsing",
    match: { abilityId: hits },
    suppressMs: 1000,
    updateState: ({ state }) => {
      const round = state.ooze.round === null ? null : state.ooze.round + 1;
      return { ...state, ooze: { ...state.ooze, initial: false, round, damage: null } };
    },
  },
  {
    id: "dead-stars-ooze-observe-damage",
    eventKind: "ActionEffect",
    match: { abilityId: hits },
    updateState: ({ event, state, world }) => {
      const prior = state.ooze.damage;
      const color = hitColor(event.abilityId);
      const colors = prior?.colors ?? [];
      const hit = world.player.matches(event.targetId) && !colors.includes(color);
      return {
        ...state,
        ooze: {
          ...state.ooze,
          initial: false,
          damage: {
            baseline: prior === null ? state.ooze.status : prior.baseline,
            colors: hit ? [...colors, color] : colors,
          },
        },
      };
    },
  },
  {
    id: "dead-stars-ooze-after-hit",
    eventKind: "ActionEffect",
    match: { abilityId: hits },
    condition: ({ event, world }) => world.player.matches(event.targetId),
    delayMs: 100,
    suppressMs: 1000,
    postRun: ({ state }) => {
      const alert = nextOozeCall(state.ooze, true);
      return alert === undefined ? undefined : { alerts: [alert] };
    },
  },
  {
    id: "dead-stars-ooze-after-dodge",
    eventKind: "ActionEffect",
    match: { abilityId: hits },
    delayMs: 100,
    suppressMs: 1000,
    postRun: ({ state }) => {
      if (state.ooze.damage?.colors.length !== 0) {
        return undefined;
      }
      const alert = nextOozeCall(state.ooze, false);
      return alert === undefined ? undefined : { alerts: [alert] };
    },
  },
  {
    id: "dead-stars-ooze-clear",
    eventKind: "ActionEffect",
    match: { source: "Phobos", abilityId: "A5E6" },
    updateState: ({ state }) => ({ ...state, ooze: initialOoze() }),
  },
] satisfies EncounterTriggers<State>;
