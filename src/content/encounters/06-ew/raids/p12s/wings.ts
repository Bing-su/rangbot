import { callout } from "$src/content/api";

import type { Trigger } from "./settings";
import { type Wing, type WingMove, type WingSide, athena, markerId, newWing } from "./state";

const firstCasts = ["82E7", "82E8", "82E1", "82E2"] as const;
const middleCasts = ["82E3", "82E4", "82E9", "82EA"] as const;
const finalCasts = ["82E5", "82E6", "82EB", "82EC"] as const;
const safeSide = (leftAttack: boolean): WingSide => (leftAttack ? "right" : "left");

function movement(previous: WingSide, next: WingSide, topDown: boolean): WingMove {
  return (previous === next) === topDown ? "stay" : "swap";
}

function collectWing(wing: Readonly<Wing>, mark: number | undefined): Wing | undefined {
  switch (mark) {
    case 0x01a7:
    case 0x01a8:
      return wing.second === null ? { ...wing, second: safeSide(mark === 0x01a7) } : undefined;
    case 0x01af:
    case 0x01b0:
    case 0x01b1:
    case 0x01b2:
      return wing.third === null
        ? { ...wing, third: safeSide(mark === 0x01af || mark === 0x01b1) }
        : undefined;
    case undefined:
    default:
      return undefined;
  }
}

export const wings = [
  {
    id: "wing-first",
    eventKind: "StartsUsing",
    match: { abilityId: firstCasts, source: athena },
    postRun: ({ state, event }) => {
      const side = safeSide(event.abilityId === "82E8" || event.abilityId === "82E2");
      const startsAbove = event.abilityId === "82E1" || event.abilityId === "82E2";
      const wing = { ...newWing(), first: side, startsAbove };
      const { twoA } = state.chain;
      const alert =
        state.phase === "superchain2a" && twoA !== null
          ? callout("wingTwoAFirst", {
              durationMs: 7000,
              values: {
                side,
                first: twoA.first,
                second: twoA.second,
                movement: twoA.first === twoA.second ? "back" : "through",
              },
            })
          : callout(`wingSide.${side}`, { durationMs: 7000 });
      return { state: { ...state, chain: { ...state.chain, wing } }, alerts: [alert] };
    },
  },
  {
    id: "wing-preview",
    eventKind: "headMarker",
    condition: ({ state }) => state.chain.wing.first !== null,
    postRun: ({ state, event }) => {
      const wing = collectWing(state.chain.wing, markerId(state, event.markerId));
      if (wing === undefined || wing.first === null) {
        return {};
      }
      const next = { ...state, chain: { ...state.chain, wing } };
      if (wing.second === null) {
        return { state: next };
      }
      const second = movement(wing.first, wing.second, wing.startsAbove);
      if (wing.third === null) {
        return {
          state: next,
          alerts: [
            callout("wingNext", {
              severity: "info",
              durationMs: 2000,
              values: { second },
            }),
          ],
        };
      }
      const third = movement(wing.second, wing.third, wing.startsAbove);
      return {
        state: next,
        alerts: [
          callout("wingAll", {
            severity: "info",
            durationMs: 7000,
            values: { first: wing.first, second, third },
          }),
        ],
      };
    },
  },
  {
    id: "wing-after-hit",
    eventKind: "ActionEffect",
    match: { abilityId: [...firstCasts, ...middleCasts], source: athena },
    postRun: ({ state, event }) => {
      const { wing, twoA } = state.chain;
      if (wing.casts.includes(event.abilityId)) {
        return {};
      }
      const next = {
        ...state,
        chain: { ...state.chain, wing: { ...wing, casts: [...wing.casts, event.abilityId] } },
      };
      const firstHit = firstCasts.some((id) => id === event.abilityId);
      const previous = firstHit ? wing.first : wing.second;
      const following = firstHit ? wing.second : wing.third;
      if (previous === null || following === null) {
        return { state: next };
      }
      const move = movement(previous, following, wing.startsAbove);
      let alert = callout(`wingMove.${move}`, { durationMs: 2500 });
      if (state.phase === "superchain2a" && twoA !== null) {
        alert = firstHit
          ? callout("wingTwoAMid", {
              durationMs: 2500,
              values: {
                move,
                direction: twoA.second,
                movement: twoA.first === twoA.second ? "back" : "through",
              },
            })
          : callout("wingTwoALast", {
              durationMs: 2500,
              values: { move, direction: twoA.second, party: twoA.formation },
            });
      }
      return { state: next, alerts: [alert] };
    },
  },
  {
    id: "wing-third-formation",
    eventKind: "ActionEffect",
    match: { abilityId: finalCasts, source: athena },
    condition: ({ state }) => state.phase === "superchain2a" && state.chain.twoA !== null,
    suppressMs: 1000,
    postRun: ({ state }) => {
      const formation = state.chain.twoA?.formation;
      return formation === undefined ? {} : { alerts: [callout(`formation.${formation}`)] };
    },
  },
] satisfies readonly Trigger[];
