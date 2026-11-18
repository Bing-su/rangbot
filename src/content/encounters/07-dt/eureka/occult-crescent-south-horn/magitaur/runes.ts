import { type EncounterTriggers, callout, isYou, produce } from "$src/content/api";
import type { State } from "$src/content/encounters/07-dt/eureka/occult-crescent-south-horn/state";
import type { Immutable } from "immer";

type RuneTarget = { id: string; name: string };
type RuneSize = "big" | "small";

export type RuneAxe = {
  startedAtMs: number;
  firstPrey: RuneSize | null;
  secondPrey: RuneSize | null;
  firstBig: RuneTarget | null;
  firstSmall: readonly RuneTarget[];
  secondBig: RuneTarget | null;
  secondSmall: readonly RuneTarget[];
  anticipatedLanceblow: boolean;
  firstSmallHitAtMs: number | null;
  localSmallHit: boolean;
  followupShown: boolean;
};

const bigMark = "023D";
const smallMark = "0159";

// The first big hit is at +10.1s, just before the second marks at +13.9s.
// The later hit is at +21.9s. Leave room for packet skew between the two rounds.
const secondMarksFromMs = 12000;
export const secondHitFromMs = 18000;
const preyCalls = {
  first: { big: "runeBigWall", small: "runeFirstSmall" },
  second: { big: "runeBigLater", small: "runeSmallLater" },
};
const inThen = { big: "runeInThenWall", small: "runeInThenSolo" };

function updateRune(state: Immutable<State>, rune: RuneAxe): Immutable<State> {
  return { ...state, rune };
}

function collectRune(rune: RuneAxe, target: RuneTarget, size: RuneSize, second: boolean): RuneAxe {
  if (size === "big") {
    const slot = second ? "secondBig" : "firstBig";
    return rune[slot] === null ? { ...rune, [slot]: target } : rune;
  }
  const targets = second ? rune.secondSmall : rune.firstSmall;
  if (targets.length >= (second ? 2 : 3) || targets.some(({ id }) => id === target.id)) {
    return rune;
  }
  return second
    ? { ...rune, secondSmall: [...targets, target] }
    : { ...rune, firstSmall: [...targets, target] };
}

function secondRunePrey(rune: RuneAxe, matches: (id: string) => boolean): RuneSize | null {
  if (rune.secondBig !== null && matches(rune.secondBig.id)) {
    return "big";
  }
  if (rune.secondSmall.some(({ id }) => matches(id))) {
    return "small";
  }
  return rune.secondPrey;
}

function isFirstSmall(rune: RuneAxe, matches: (id: string) => boolean): boolean {
  return rune.firstPrey === "small" || rune.firstSmall.some(({ id }) => matches(id));
}

function markedTargets(rune: RuneAxe, secondRound: boolean, matches: (id: string) => boolean) {
  const first = secondRound ? (rune.secondBig ?? undefined) : rune.firstSmall.at(0);
  const second = secondRound ? rune.secondSmall.at(0) : rune.firstSmall.at(1);
  const third = secondRound ? rune.secondSmall.at(1) : rune.firstSmall.at(2);
  if (first === undefined || second === undefined || third === undefined) {
    return [];
  }
  const alreadyNotified = secondRound
    ? isFirstSmall(rune, matches) || secondRunePrey(rune, matches) !== null
    : rune.firstPrey !== null || rune.secondPrey !== null || isFirstSmall(rune, matches);
  if (alreadyNotified) {
    return [];
  }
  return [
    callout(secondRound ? "runeSecondTargets" : "runeFirstSmallTargets", {
      severity: "info",
      values: { first: first.name, second: second.name, third: third.name },
    }),
  ];
}

export const runeTriggers: EncounterTriggers<State> = [
  {
    id: "magitaur-rune-axe",
    eventKind: "ActionEffect",
    match: { source: "Magitaur", abilityId: "A24F" },
    suppressMs: 1000,
    updateState: ({ state, nowMs }) =>
      updateRune(state, {
        startedAtMs: nowMs,
        firstPrey: null,
        secondPrey: null,
        firstBig: null,
        firstSmall: [],
        secondBig: null,
        secondSmall: [],
        anticipatedLanceblow: false,
        firstSmallHitAtMs: null,
        localSmallHit: false,
        followupShown: false,
      }),
  },
  {
    id: "magitaur-rune-prey",
    eventKind: "GainsEffect",
    match: { effectId: ["10F0", "10F1"] },
    condition: isYou,
    postRun: ({ event, state }) => {
      const size: RuneSize = event.effectId === "10F1" ? "big" : "small";
      const first = event.durationMs < 15000;
      const key = preyCalls[first ? "first" : "second"][size];
      const rune = state.rune;
      const next =
        rune === null
          ? state
          : updateRune(
              state,
              produce(rune, (draft) => {
                if (first) {
                  draft.firstPrey = size;
                } else {
                  draft.secondPrey = size;
                }
              }),
            );
      return {
        state: next,
        alerts: [callout(key, { severity: first && size === "big" ? "alarm" : "info" })],
      };
    },
  },
  {
    id: "magitaur-ruinous-rune-marks",
    eventKind: "headMarker",
    match: { markerId: [bigMark, smallMark] },
    postRun: ({ event, state, nowMs, world }) => {
      const rune = state.rune;
      if (rune === null || nowMs - rune.startedAtMs >= secondHitFromMs) {
        return undefined;
      }
      const target = { id: event.targetId, name: event.target };
      const size = event.markerId === bigMark ? "big" : "small";
      const second = nowMs - rune.startedAtMs >= secondMarksFromMs;
      const next = collectRune(rune, target, size, second);
      if (rune === next) {
        return undefined;
      }

      const change = { state: updateRune(state, next) };
      if (!second && size === "big") {
        if (rune.firstPrey !== null || rune.secondPrey !== null) {
          return change;
        }
        const alert = world.player.matches(target.id)
          ? callout("runeBigWall", { severity: "alarm" })
          : callout("runeFirstBigTarget", { severity: "info", values: { player: target.name } });
        return { ...change, alerts: [alert] };
      }
      return { ...change, alerts: markedTargets(next, second, world.player.matches) };
    },
  },
  {
    id: "magitaur-rune-lanceblow-preview",
    eventKind: "ActionEffect",
    match: { source: "Magitaur", abilityId: "A251" },
    suppressMs: 1000,
    postRun: ({ state, nowMs, world }) => {
      const rune = state.rune;
      if (rune === null || nowMs - rune.startedAtMs >= secondMarksFromMs) {
        return undefined;
      }
      const small = isFirstSmall(rune, world.player.matches);
      return {
        state: updateRune(state, { ...rune, anticipatedLanceblow: true }),
        alerts: [callout(small ? "runeStayThenIn" : "magitaurIn")],
      };
    },
  },
  {
    id: "magitaur-rune-small-hits",
    eventKind: "ActionEffect",
    match: { source: "Magitaur", abilityId: "A250" },
    postRun: ({ event, state, nowMs, world }) => {
      const rune = state.rune;
      if (rune === null || nowMs - rune.startedAtMs >= secondHitFromMs || rune.followupShown) {
        return undefined;
      }
      const firstHitAtMs = rune.firstSmallHitAtMs ?? nowMs;
      const local = world.player.matches(event.targetId);
      if (rune.localSmallHit || nowMs - firstHitAtMs >= 1000) {
        return undefined;
      }
      const next = updateRune(state, {
        ...rune,
        firstSmallHitAtMs: firstHitAtMs,
        localSmallHit: local,
      });
      if (!local) {
        return { state: next };
      }
      const prey = secondRunePrey(rune, world.player.matches);
      const complete = rune.secondBig !== null && rune.secondSmall.length === 2;
      const unmarked = complete ? "runeInThenSquare" : "magitaurIn";
      const key = prey === null ? unmarked : inThen[prey];
      return { state: next, alerts: [callout(key)] };
    },
  },
  {
    id: "magitaur-rune-second-reminder",
    eventKind: "ActionEffect",
    match: { source: "Magitaur", abilityId: ["A24D", "A24E"] },
    postRun: ({ state, nowMs, world }) => {
      const rune = state.rune;
      if (rune === null || rune.followupShown || nowMs - rune.startedAtMs >= secondHitFromMs) {
        return undefined;
      }
      const [first, second] = rune.secondSmall;
      if (
        nowMs - (rune.firstSmallHitAtMs ?? rune.startedAtMs) < 1000 ||
        nowMs - rune.startedAtMs < secondMarksFromMs
      ) {
        return undefined;
      }
      const prey = secondRunePrey(rune, world.player.matches);
      const next = updateRune(state, { ...rune, followupShown: true });
      if (prey !== null) {
        return { state: next, alerts: [callout(prey === "big" ? "runeBigWall" : "runeSmallSolo")] };
      }
      if (first === undefined || second === undefined || rune.secondBig === null) {
        return { state: next };
      }
      return {
        state: next,
        alerts: [
          callout("runeAvoidSmallTargets", { values: { first: first.name, second: second.name } }),
        ],
      };
    },
  },
];
