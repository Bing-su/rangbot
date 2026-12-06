import { type EncounterTriggers, type RuleContext, callout, responses } from "$src/content/api";

import { type Color, type Concept, type Letter, type Splice, type State, source } from "./state";

const imperfect = new Map<string, Letter>([
  ["D02", "alpha"],
  ["D03", "beta"],
  ["D04", "gamma"],
]);
const perfected = new Map<string, Letter>([
  ["D05", "alpha"],
  ["D06", "beta"],
  ["D07", "gamma"],
]);
const splices = new Map<string, Splice>([
  ["D11", "solo"],
  ["D12", "multi"],
  ["D13", "super"],
]);
const assignmentEffects = ["D02", "D03", "D04", "D11", "D12", "D13"] as const;
const conceptEffects = [
  ...assignmentEffects,
  "D05",
  "D06",
  "D07",
  "D09",
  "D0A",
  "D0B",
  "D0C",
  "D0D",
  "D0E",
  "D0F",
  "D10",
] as const;
const colorLetters = new Map<Color, readonly Letter[]>([
  ["green", ["alpha", "beta"]],
  ["blue", ["alpha", "gamma"]],
  ["purple", ["beta", "gamma"]],
]);
const letters: readonly Letter[] = ["alpha", "beta", "gamma"];
const channel = { flags: "00020001" };

function isLetter(concept: Concept | undefined): concept is Letter {
  return concept === "alpha" || concept === "beta" || concept === "gamma";
}

function assignment(concept: Concept | undefined, splice: Splice | undefined) {
  if (concept?.startsWith("short-") === true) {
    return callout(`concept.${concept}`, { severity: "alarm" });
  }
  if (concept?.startsWith("long-") === true) {
    return splice === undefined
      ? callout(`concept.${concept}`)
      : callout("conceptSplice", { values: { concept, splice } });
  }
  if (splice !== undefined) {
    return callout(`splice.${splice}`, { severity: "info" });
  }
  if (concept === undefined) {
    return callout("noDebuff", { severity: "alarm" });
  }
  return undefined;
}

function towerColor(location: string) {
  const value = Number.parseInt(location, 16);
  if (value >= 0x1a && value <= 0x23) {
    return "purple";
  }
  if (value >= 0x24 && value <= 0x2d) {
    return "blue";
  }
  if (value >= 0x2e && value <= 0x37) {
    return "green";
  }
  return undefined;
}

function partnersOf(state: State, letter: Letter) {
  return Object.values(state.concepts)
    .filter(({ concept }) => concept === letter)
    .map(({ name }) => name);
}

function singleColor(state: State, color: Color, ownLetter: Letter) {
  const possible = colorLetters.get(color) ?? [];
  const other = possible.find((letter) => letter !== ownLetter);
  if (!possible.includes(ownLetter) || other === undefined) {
    return callout("avoidTower", { severity: "info", values: { color } });
  }
  const [player1, player2] = partnersOf(state, other);
  if (player1 === undefined) {
    return callout("colorTowerLetter", { values: { color, letter: other } });
  }
  if (player2 === undefined) {
    return callout("colorTowerPlayer", { values: { color, player: player1 } });
  }
  return callout("colorTowerPlayers", { values: { color, player1, player2 } });
}

function twoColors(state: State, ownLetter: Letter) {
  const doubledLetters = letters.filter((letter) => partnersOf(state, letter).length === 2);
  const [doubled] = doubledLetters;
  if (doubled === undefined || doubledLetters.length !== 1) {
    return undefined;
  }
  if (doubled !== ownLetter) {
    const color = state.colors.find(
      (entry) => colorLetters.get(entry)?.includes(ownLetter) === true,
    );
    if (color === undefined) {
      return undefined;
    }
    const [player1, player2] = partnersOf(state, doubled);
    if (player1 === undefined || player2 === undefined) {
      return callout("colorTowerLetter", { values: { color, letter: doubled } });
    }
    return callout("colorTowerPlayers", { values: { color, player1, player2 } });
  }
  const [letter1, letter2] = letters.filter((letter) => letter !== ownLetter);
  if (letter1 === undefined || letter2 === undefined) {
    return undefined;
  }
  const [player1] = partnersOf(state, letter1);
  const [player2] = partnersOf(state, letter2);
  return player1 === undefined || player2 === undefined
    ? callout("towerLetters", { values: { letter1, letter2 } })
    : callout("towerPlayers", { values: { player1, player2 } });
}

function towerAssignment({ state, world }: RuleContext<"MapEffect", State>) {
  const [color, second] = state.colors;
  const id = world.player.id;
  if (color === undefined || id === undefined) {
    return undefined;
  }
  const concept = state.concepts[id]?.concept;
  if (isLetter(concept)) {
    return second === undefined ? singleColor(state, color, concept) : twoColors(state, concept);
  }
  if (state.channel !== 3) {
    return callout("avoidTower", { severity: "info", values: { color } });
  }
  return second !== undefined && concept === "primal" ? callout("cloneTether") : undefined;
}

export const conceptTriggers: EncounterTriggers<State> = [
  {
    id: "high-concept",
    eventKind: "StartsUsing",
    match: { abilityId: "79AC", source },
    response: responses.bigAoe(),
    updateState: ({ state }) => ({ ...state, concepts: {}, colors: [] }),
  },
  {
    id: "concept-collect",
    eventKind: "GainsEffect",
    match: { effectId: conceptEffects },
    updateState: ({ state, event }) => {
      const { effectId, targetId, target, durationMs } = event;
      const letter = imperfect.get(effectId);
      const splice = splices.get(effectId);
      const previous = state.concepts[targetId];
      if (splice !== undefined) {
        return {
          ...state,
          concepts: { ...state.concepts, [targetId]: { ...previous, name: target, splice } },
        };
      }
      const concept: Concept =
        letter === undefined
          ? (perfected.get(effectId) ?? "primal")
          : `${durationMs > 10000 ? "long" : "short"}-${letter}`;
      return {
        ...state,
        concepts: { ...state.concepts, [targetId]: { ...previous, name: target, concept } },
      };
    },
  },
  {
    id: "concept-assignment",
    eventKind: "GainsEffect",
    match: { effectId: assignmentEffects },
    delayMs: 500,
    suppressMs: 1000,
    postRun: ({ state, world }) => {
      const own = world.player.id === undefined ? undefined : state.concepts[world.player.id];
      const alert = assignment(own?.concept, own?.splice);
      return { alerts: alert === undefined ? [] : [alert] };
    },
  },
  {
    id: "arcane-channel-collect",
    eventKind: "MapEffect",
    match: channel,
    condition: ({ state }) => state.final,
    updateState: ({ state, event }) => {
      const color = towerColor(event.location);
      return color === undefined || state.colors.includes(color)
        ? state
        : { ...state, colors: [...state.colors, color] };
    },
  },
  {
    id: "arcane-channel",
    eventKind: "MapEffect",
    match: channel,
    condition: ({ state }) => state.colors.length > 0,
    delayMs: 100,
    suppressMs: 1000,
    postRun: (context) => {
      const alert = towerAssignment(context);
      return {
        state: { ...context.state, colors: [], channel: context.state.channel + 1 },
        alerts: alert === undefined ? [] : [alert],
      };
    },
  },
];
