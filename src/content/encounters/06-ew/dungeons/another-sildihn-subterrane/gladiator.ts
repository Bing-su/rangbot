import {
  type EncounterTrigger,
  beforeEffectExpires,
  callout,
  direction4,
  hasCoordinate,
  headingBearingRadians,
  isYou,
  onCast,
  responses,
} from "$src/content/api";

import type { ActionId } from "./actions";
import type { State } from "./state";

type Mirage = { line: number; x: number; y: number };
type Fate = { gold: number; silver: number };
type Beams = Partial<Record<keyof Fate, readonly number[]>>;
type DebuffTarget = { id: string; name: string };
export type GladiatorState = {
  mirage: Mirage | null;
  lingering: boolean;
  spreadFirst: boolean | null;
  echo: DebuffTarget | null;
  accursedVisage: boolean;
  fate: Fate;
  beams: Readonly<Record<string, Beams>>;
  scream: Readonly<Record<string, { effect: string; name: string }>>;
};

const emptyFate = (): Fate => ({ gold: 0, silver: 0 });
export function initialGladiator(): GladiatorState {
  return {
    mirage: null,
    lingering: false,
    spreadFirst: null,
    echo: null,
    accursedVisage: false,
    fate: emptyFate(),
    beams: {},
    scream: {},
  };
}

const gladiator = "Gladiator of Sil'dih";
const visage = "Hateful Visage";
const fateSquares = [
  "outsideNW",
  "outsideNNW",
  "outsideNNE",
  "outsideNE",
  "outsideWNW",
  "insideNW",
  "insideNE",
  "outsideENE",
  "outsideWSW",
  "insideSW",
  "insideSE",
  "outsideESE",
  "outsideSW",
  "outsideSSW",
  "outsideSSE",
  "outsideSE",
];

function rushRoute(first: Mirage, second: Mirage): string | undefined {
  const firstOnLeft = first.y < -268 === first.x > second.x;
  const [left, right] = firstOnLeft ? [first.line, second.line] : [second.line, first.line];
  if (left === right || first.x === second.x) {
    return undefined;
  }
  if (left === 3) {
    return right === 1 ? "rushLeft3Line" : "rushLeft3Right2";
  }
  if (right === 3) {
    return left === 1 ? "rushRight3Line" : "rushRight3Left2";
  }
  return left === 2 ? "rushLeft2Line" : "rushRight2Line";
}

function struckSquares(x: number, y: number, heading: number, silver: boolean) {
  const direction = direction4(headingBearingRadians(heading) + (silver ? Math.PI : 0));
  if (x === -35) {
    const row = Math.round((y + 286) / 10);
    if (row < 0 || row > 3) {
      return [];
    }
    if (direction === "W") {
      return [row * 4, row * 4 + 1];
    }
    if (direction === "E") {
      return [row * 4 + 2, row * 4 + 3];
    }
  }
  if (y === -271) {
    const col = Math.round((x + 50) / 10);
    if (col < 0 || col > 3) {
      return [];
    }
    if (direction === "N") {
      return [col, col + 4];
    }
    if (direction === "S") {
      return [col + 8, col + 12];
    }
  }
  return [];
}

function visageGrid(beams: GladiatorState["beams"]) {
  const casters = Object.values(beams);
  // Each of the four faces casts a gold and a silver beam. An absent beam can make a covered tile look safe.
  if (casters.length !== 4) {
    return undefined;
  }
  const grid: Record<number, Fate> = {};
  for (const { gold, silver } of casters) {
    if (gold === undefined || silver === undefined) {
      return undefined;
    }
    for (const cell of gold) {
      (grid[cell] ??= emptyFate()).gold += 1;
    }
    for (const cell of silver) {
      (grid[cell] ??= emptyFate()).silver += 1;
    }
  }
  return grid;
}

function cursePreview(state: GladiatorState, spreadFirst: boolean, playerId: string | undefined) {
  const echo = state.echo;
  let key = spreadFirst ? "curseSpreadThenStack" : "curseStackThenSpread";
  if (state.lingering) {
    key = spreadFirst ? "curseSpreadThenBait" : "curseBaitThenSpread";
  } else if (echo !== null && echo.id === playerId) {
    key = spreadFirst ? "curseSpreadThenSelf" : "curseSelfThenSpread";
  } else if (echo !== null) {
    key = spreadFirst ? "curseSpreadThenPlayer" : "cursePlayerThenSpread";
    return callout(key, { severity: "info", durationMs: 10000, values: { player: echo.name } });
  }
  return callout(key, { severity: "info", durationMs: 10000 });
}

export function gladiatorTriggers(action: ActionId): readonly EncounterTrigger<State>[] {
  const firstRush = [action("7658"), action("7659"), action("765A")] as const;
  const rings = [action("7660"), action("7661"), action("7662")] as const;
  const ringMessages = ["outsideInner", "outsideMiddle", "outsideOuter"];
  const faces = [action("766F"), action("7670")] as const;
  const accursedVisage = action("768D");
  const screamOrder = ["BBC", "BBD"] as const;
  return [
    onCast("flash-of-steel", { abilityId: action("7671"), source: gladiator }, responses.aoe()),
    {
      id: "rush-of-might",
      eventKind: "StartsUsing",
      match: { abilityId: firstRush },
      postRun: ({ state, event }) => {
        const { x, y } = event;
        const line = firstRush.indexOf(event.abilityId) + 1;
        if (!hasCoordinate(x) || !hasCoordinate(y) || line === 0) {
          return {
            state: { ...state, gladiator: { ...state.gladiator, mirage: null } },
            diagnostic: "insufficientEvidence",
          };
        }
        const previous = state.gladiator.mirage;
        const mirage = { line, x, y };
        if (previous === null) {
          return { state: { ...state, gladiator: { ...state.gladiator, mirage } } };
        }
        const message = rushRoute(previous, mirage);
        return {
          state: { ...state, gladiator: { ...state.gladiator, mirage: null } },
          alerts: message === undefined ? [] : [callout(message, { severity: "info" })],
        };
      },
    },
    {
      id: "rush-of-might-through",
      eventKind: "ActionEffect",
      match: { abilityId: action("765B"), source: gladiator },
      suppressMs: 1000,
      updateState: ({ state }) => ({ ...state, gladiator: { ...state.gladiator, mirage: null } }),
      alert: callout("rushThrough", { severity: "info" }),
    },
    {
      id: "sculptor-passion",
      eventKind: "ActionEffect",
      match: { abilityId: "6854", source: gladiator },
      postRun: (context) => ({
        alerts: [
          isYou(context)
            ? callout("chargeOnYou")
            : callout("chargeOn", { values: { player: context.event.target || "???" } }),
        ],
      }),
    },
    onCast(
      "mighty-smite",
      { abilityId: action("7672"), source: gladiator },
      responses.tankBuster(),
    ),
    {
      id: "lingering-echoes",
      eventKind: "GainsEffect",
      match: { effectId: "CDC" },
      condition: isYou,
      updateState: ({ state }) => ({
        ...state,
        gladiator: { ...state.gladiator, lingering: true },
      }),
      delayMs: beforeEffectExpires(2000),
      alert: callout("curseMoveAway", { severity: "info" }),
    },
    {
      id: "thunderous-echo",
      eventKind: "GainsEffect",
      match: { effectId: "CDD" },
      updateState: ({ state, event }) => ({
        ...state,
        gladiator: {
          ...state.gladiator,
          echo: { id: event.targetId, name: event.target || "???" },
        },
      }),
    },
    {
      id: "curse-of-the-fallen",
      eventKind: "GainsEffect",
      match: { effectId: "CDA" },
      condition: isYou,
      delayMs: 100,
      postRun: ({ state, world, event }) => {
        const spreadFirst = event.durationMs < 16000;
        return {
          state: { ...state, gladiator: { ...state.gladiator, spreadFirst } },
          alerts: [cursePreview(state.gladiator, spreadFirst, world.player.id)],
        };
      },
    },
    {
      id: "ring-of-might",
      eventKind: "StartsUsing",
      match: { abilityId: rings, source: gladiator },
      postRun: ({ event }) => {
        const message = ringMessages[rings.indexOf(event.abilityId)];
        return message === undefined
          ? undefined
          : { alerts: [callout(message, { severity: "info" })] };
      },
    },
    {
      id: "curse-reminder",
      eventKind: "ActionEffect",
      match: { abilityId: rings, source: gladiator },
      suppressMs: 1000,
      postRun: ({ state, world }) => {
        const { spreadFirst, lingering, echo } = state.gladiator;
        const next = {
          ...state,
          gladiator: { ...state.gladiator, spreadFirst: null, lingering: false, echo: null },
        };
        if (spreadFirst !== true) {
          return { state: next, alerts: [callout("global.spread", { severity: "info" })] };
        }
        if (lingering) {
          return { state: next, alerts: [callout("curseBaitPuddle", { severity: "info" })] };
        }
        if (echo === null) {
          return { state: next, alerts: [callout("global.stackMarker", { severity: "info" })] };
        }
        const key = world.player.matches(echo.id) ? "global.stackOnYou" : "global.stackOnPlayer";
        return {
          state: next,
          alerts: [callout(key, { severity: "info", values: { player: echo.name } })],
        };
      },
    },
    {
      ...onCast(
        "nothing-beside-remains",
        { abilityId: action("768C"), source: gladiator },
        responses.spread(),
      ),
      suppressMs: 1000,
    },
    {
      id: "accursed-visage",
      eventKind: "GainsEffect",
      match: { effectId: ["CDF", "CE0"] },
      condition: isYou,
      updateState: ({ state, event }) => {
        const color = event.effectId === "CDF" ? "gold" : "silver";
        const count = Number.parseInt(event.count, 16);
        if (!Number.isFinite(count)) {
          return state;
        }
        return {
          ...state,
          gladiator: { ...state.gladiator, fate: { ...state.gladiator.fate, [color]: count } },
        };
      },
    },
    {
      id: "visage-opening",
      eventKind: "StartsUsing",
      match: { abilityId: [action("766E"), accursedVisage], source: gladiator },
      updateState: ({ state, event }) => ({
        ...state,
        gladiator: {
          ...state.gladiator,
          accursedVisage: event.abilityId === accursedVisage,
          beams: {},
        },
      }),
    },
    {
      id: "accursed-visage-impact",
      eventKind: "ActionEffect",
      match: { abilityId: accursedVisage, source: gladiator },
      condition: ({ state }) => !state.gladiator.accursedVisage,
      updateState: ({ state }) => ({
        ...state,
        gladiator: { ...state.gladiator, accursedVisage: true },
      }),
    },
    {
      id: "visage-grid",
      eventKind: "StartsUsing",
      match: { abilityId: faces, source: visage },
      updateState: ({ state, event }) => {
        const { x, y, heading } = event;
        if (!hasCoordinate(x) || !hasCoordinate(y) || !hasCoordinate(heading)) {
          return state;
        }
        const silver = event.abilityId === faces[1];
        const color = silver ? "silver" : "gold";
        const cells = struckSquares(Math.round(x), Math.round(y), heading, silver);
        if (cells.length === 0) {
          return state;
        }
        const beams = { ...state.gladiator.beams };
        beams[event.sourceId] = { ...beams[event.sourceId], [color]: cells };
        return { ...state, gladiator: { ...state.gladiator, beams } };
      },
    },
    {
      id: "visage-dodge",
      eventKind: "StartsUsing",
      match: { abilityId: faces, source: visage },
      suppressMs: 1000,
      delayMs: 300,
      task: { cancelOn: { triggerId: "visage-opening" } },
      postRun: ({ state }) => {
        const { fate, beams } = state.gladiator;
        const next = {
          ...state,
          gladiator: { ...state.gladiator, beams: {}, fate: emptyFate() },
        };
        const fateCount = fate.gold + fate.silver;
        if (fateCount === 0 ? state.gladiator.accursedVisage : fateCount !== 2) {
          return { state: next, diagnostic: "insufficientEvidence" };
        }
        const grid = visageGrid(beams);
        const squares = fateCount === 0 ? [5, 6, 9, 10] : fateSquares.keys();
        let loc = "unknown";
        if (grid !== undefined) {
          for (const cell of squares) {
            const hits = grid[cell] ?? emptyFate();
            if (hits.gold === fate.silver && hits.silver === fate.gold) {
              loc = fateSquares[cell] ?? "unknown";
              break;
            }
          }
        }
        let key = "neitherFate";
        if (fate.gold > 0) {
          key = fate.silver > 0 ? "bothFates" : "gildedFate";
        } else if (fate.silver > 0) {
          key = "silveredFate";
        }
        return {
          state: next,
          alerts: [callout(key, { severity: "info", values: { loc } })],
        };
      },
    },
    onCast(
      "sundered-remains",
      { abilityId: action("7666"), source: gladiator },
      callout("middleShivaCircles", { severity: "info" }),
    ),
    {
      id: "curse-of-monument",
      eventKind: "ActionEffect",
      match: { abilityId: action("7666"), source: gladiator },
      suppressMs: 1000,
      alert: callout("breakChains", { severity: "info" }),
    },
    {
      id: "scream-assignment",
      eventKind: "GainsEffect",
      match: { effectId: screamOrder },
      updateState: ({ state, event }) => ({
        ...state,
        gladiator: {
          ...state.gladiator,
          scream: {
            ...state.gladiator.scream,
            [event.targetId]: { name: event.target, effect: event.effectId },
          },
        },
      }),
    },
    {
      id: "scream-preview",
      eventKind: "GainsEffect",
      match: { effectId: screamOrder },
      delayMs: 8000,
      suppressMs: 1000,
      postRun: ({ state, world }) => {
        const mine = world.player.id;
        const effect = mine === undefined ? undefined : state.gladiator.scream[mine]?.effect;
        if (effect === undefined) {
          return undefined;
        }
        const partner =
          Object.entries(state.gladiator.scream).find(
            ([id, assignment]) => id !== mine && assignment.effect === effect,
          )?.[1].name ?? "???";
        const key = effect === "BBC" ? "screamSpreadFirst" : "screamSoakFirst";
        return {
          alerts: [
            callout(key, { severity: "info", durationMs: 4000, values: { player: partner } }),
          ],
        };
      },
    },
    {
      id: "scream-soak-second",
      eventKind: "ActionEffect",
      match: { abilityId: action("7678"), source: gladiator },
      condition: (context) =>
        isYou(context) && context.state.gladiator.scream[context.event.targetId]?.effect === "BBC",
      suppressMs: 1000,
      alert: callout("screamSoakSecond", { severity: "info" }),
    },
    {
      id: "scream-spread-second",
      eventKind: "ActionEffect",
      match: { abilityId: action("766A"), source: gladiator },
      condition: (context) =>
        isYou(context) && context.state.gladiator.scream[context.event.targetId]?.effect === "BBD",
      suppressMs: 1000,
      response: responses.spread(),
    },
  ] satisfies readonly EncounterTrigger<State>[];
}
