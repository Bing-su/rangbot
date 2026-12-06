import {
  type ActorReference,
  type Direction8,
  type EncounterTrigger,
  type EncounterTriggers,
  actionExecutionKey,
  bearingRadians,
  beforeCastEnds,
  callout,
  direction8,
  isYou,
  onCast,
  positionLookup,
  responses,
} from "$src/content/api";
import { sortBy } from "es-toolkit";

import type { ActionId } from "./actions";
import type { State } from "./state";

type Puff = { effect: string; direction: Direction8; y: number };
type PuffCapture = { round: number; actor: ActorReference | null };

export type SilkieState = {
  suds: string | null;
  puffRound: number;
  puffs: Readonly<Record<string, Puff>>;
  pendingPuffs: Readonly<Record<string, string>>;
  soapRound: number;
  lastSoapAction: string | null;
  beaterRound: number;
  spreeRound: number;
  safeAfterBait: string | null;
};

export function initialSilkie(): SilkieState {
  return {
    suds: null,
    puffRound: 0,
    puffs: {},
    pendingPuffs: {},
    soapRound: 0,
    lastSoapAction: null,
    beaterRound: 0,
    spreeRound: 0,
    safeAfterBait: null,
  };
}

const silkie = "Silkie";
const silkenPuff = "Silken Puff";
const ewer = "Eastern Ewer";
const center = { x: -335, y: -155 };
const puffSuds = ["CE9", "CEA", "CEB"] as const;
const bossSuds = ["CE1", "CE2", "CE3"] as const;
const puffPosition = positionLookup({ maxAgeMs: 1000 }).withQuery({
  maxAgeMs: 750,
  timeoutMs: 750,
});

const collectPuff = {
  id: "silken-puff-gain",
  eventKind: "GainsEffect",
  match: { target: silkenPuff, effectId: puffSuds },
  condition: ({ state }) => state.silkie.puffRound < 4,
  delayMs: 200,
  updateState: ({ state, event }) => ({
    ...state,
    silkie: {
      ...state.silkie,
      pendingPuffs: { ...state.silkie.pendingPuffs, [event.targetId]: event.effectId },
    },
  }),
  capture: ({ state, event, world }) => ({
    round: state.silkie.puffRound,
    actor: world.actor(event.targetId).reference,
  }),
  guard: ({ state, capture, event }) =>
    state.silkie.puffRound === capture.round &&
    state.silkie.pendingPuffs[event.targetId] === event.effectId,
  request: ({ world, capture }) => puffPosition.request(world, capture.actor),
  postRun: ({ capture, world, query, state, event }) => {
    const point = puffPosition.sample(world, capture.actor, query);
    if (point === undefined) {
      return { diagnostic: "insufficientEvidence" };
    }
    const y = Math.floor(point.y);
    const bearing = bearingRadians(center, { x: Math.floor(point.x), y });
    if (bearing === undefined) {
      return { diagnostic: "insufficientEvidence" };
    }
    const puff = { y, direction: direction8(bearing), effect: event.effectId };
    return {
      state: {
        ...state,
        silkie: { ...state.silkie, puffs: { ...state.silkie.puffs, [event.targetId]: puff } },
      },
    };
  },
} satisfies EncounterTrigger<State, PuffCapture>;

function firstPuff(state: SilkieState, right: boolean) {
  const puffs = Object.values(state.puffs);
  const unaffected = puffs.find((puff) => puff.direction === (right ? "SW" : "SE"));
  if (puffs.length !== 3 || unaffected === undefined) {
    return callout("puffStackFallback", { durationMs: 8000 });
  }
  const mirrored = right ? "SE" : "SW";
  const first = unaffected.effect === "CEA" ? mirrored : "N";
  const second = first === "N" ? mirrored : "N";
  return callout("puffStack", { durationMs: 8000, values: { first, second } });
}

function thirdPuff(state: SilkieState) {
  const puffs = Object.values(state.puffs);
  const [first, second] = sortBy(puffs, ["effect"]);
  if (puffs.length !== 2 || first === undefined || second === undefined) {
    return callout("avoidPuffs", { durationMs: 6000 });
  }
  const dir = (first.effect === "CEA" ? second : first).y < center.y ? "N" : "S";
  const options = { durationMs: 6000, values: { dir } };
  if (first.effect === "CE9" && second.effect === "CEB") {
    return callout("underGreenPuff", options);
  }
  if (first.effect === "CEA" && second.effect === "CEB") {
    return callout("besideYellowPuff", options);
  }
  if (first.effect === "CEA" && second.effect === "CEA") {
    return callout("awayBluePuffs", { durationMs: 6000 });
  }
  if (first.effect === "CEB" && second.effect === "CEB") {
    return callout("betweenPuffs", { durationMs: 6000 });
  }
  return callout("avoidPuffs", { durationMs: 6000 });
}

export function silkieTriggers(action: ActionId): EncounterTriggers<State> {
  const cleanRight = action("7751");
  const cleanLeft = action("7752");
  return [
    onCast(
      "soaps-up",
      { abilityId: action("775A"), source: silkie },
      callout("soapCardinals", { severity: "info" }),
    ),
    onCast("dust-bluster", { abilityId: action("776C"), source: silkie }, responses.knockback()),
    {
      id: "fresh-puff",
      eventKind: "StartsUsing",
      match: { abilityId: action("7766"), source: silkie },
      updateState: ({ state }) => ({
        ...state,
        silkie: {
          ...state.silkie,
          puffRound: state.silkie.puffRound + 1,
          puffs: {},
          pendingPuffs: {},
          safeAfterBait: null,
        },
      }),
    },
    collectPuff,
    {
      id: "silken-puff-loss",
      eventKind: "LosesEffect",
      match: { target: silkenPuff, effectId: puffSuds },
      condition: ({ state }) => state.silkie.puffRound < 4,
      updateState: ({ state, event }) => {
        const { puffs, pendingPuffs } = state.silkie;
        const id = event.targetId;
        const active = puffs[id]?.effect === event.effectId;
        const pending = pendingPuffs[id] === event.effectId;
        if (!active && !pending) {
          return state;
        }
        return {
          ...state,
          silkie: {
            ...state.silkie,
            puffs: active
              ? Object.fromEntries(Object.entries(puffs).filter(([actor]) => actor !== id))
              : puffs,
            pendingPuffs: pending
              ? Object.fromEntries(Object.entries(pendingPuffs).filter(([actor]) => actor !== id))
              : pendingPuffs,
          },
        };
      },
    },
    onCast("squeaky-clean-right", { abilityId: cleanRight, source: silkie }, responses.goLeft()),
    onCast("squeaky-clean-left", { abilityId: cleanLeft, source: silkie }, responses.goRight()),
    {
      id: "silkie-suds-gain",
      eventKind: "GainsEffect",
      match: { effectId: bossSuds, target: silkie },
      updateState: ({ state, event }) => ({
        ...state,
        silkie: { ...state.silkie, suds: event.effectId },
      }),
    },
    {
      id: "silkie-suds-loss",
      eventKind: "LosesEffect",
      match: { effectId: bossSuds, target: silkie },
      condition: ({ state, event }) => state.silkie.suds === event.effectId,
      updateState: ({ state }) => ({ ...state, silkie: { ...state.silkie, suds: null } }),
    },
    {
      id: "first-puff",
      eventKind: "StartsUsing",
      match: { abilityId: [cleanRight, cleanLeft], source: silkie },
      condition: ({ state }) => state.silkie.puffRound === 1,
      guard: ({ state }) => state.silkie.puffRound === 1,
      delayMs: 9000,
      postRun: ({ state, event }) => ({
        alerts: [firstPuff(state.silkie, event.abilityId === cleanRight)],
      }),
    },
    {
      id: "slippery-soap-stack",
      eventKind: "ActionEffect",
      match: { abilityId: "79FB" },
      condition: ({ state, event }) => state.silkie.lastSoapAction !== actionExecutionKey(event),
      postRun: ({ state, event, world }) => {
        const soapRound = state.silkie.soapRound + 1;
        const next = {
          ...state,
          silkie: { ...state.silkie, soapRound, lastSoapAction: actionExecutionKey(event) },
        };
        if (!world.player.matches(event.targetId)) {
          const message = state.silkie.suds === "CE1" ? "frontOfStackKnockback" : "frontOfStack";
          return {
            state: next,
            alerts: [callout(message, { values: { player: event.target || "???" } })],
          };
        }
        if (state.silkie.suds === "CE1") {
          return { state: next, alerts: [callout("behindPartyKnockback")] };
        }
        let message = "behindParty";
        if (soapRound === 1) {
          message = "behindPuff";
        } else if (soapRound === 3) {
          message = "behindPuffs";
        }
        return { state: next, alerts: [callout(message)] };
      },
    },
    {
      id: "slippery-soap-ice",
      eventKind: "StartsUsing",
      match: { abilityId: action("775E"), source: silkie },
      condition: ({ state }) => state.silkie.suds === "CE2",
      delayMs: beforeCastEnds(1500),
      alert: callout("soapMoveAround", { severity: "info" }),
    },
    {
      id: "slippery-soap-after",
      eventKind: "ActionEffect",
      match: { abilityId: action("775E"), source: silkie },
      suppressMs: 1000,
      postRun: ({ state }) => {
        if (state.silkie.suds === "CE1") {
          return { alerts: [callout("global.getUnder", { severity: "info" })] };
        }
        if (state.silkie.suds === "CE2") {
          return { alerts: [callout("soapIntercards", { severity: "info" })] };
        }
        if (state.silkie.suds === "CE3") {
          return { alerts: [callout("soapSpreadCardinals", { severity: "info" })] };
        }
        return undefined;
      },
    },
    {
      id: "carpet-beater",
      eventKind: "StartsUsing",
      match: { abilityId: action("774F"), source: silkie },
      postRun: ({ state, event, world }) => {
        const beaterRound = state.silkie.beaterRound + 1;
        const next = { ...state, silkie: { ...state.silkie, beaterRound } };
        if (world.player.matches(event.targetId)) {
          const warning =
            beaterRound === 2
              ? callout("beaterPuffs")
              : callout("global.tankBusterOnYou", { severity: "info" });
          return { state: next, alerts: [warning] };
        }
        if (!world.player.isRole("tank") && !world.player.isRole("healer")) {
          return { state: next };
        }
        return {
          state: next,
          alerts: [
            callout("global.tankBusterOnPlayer", {
              severity: "info",
              values: { player: event.target || "???" },
            }),
          ],
        };
      },
    },
    {
      id: "soaping-spree",
      eventKind: "StartsUsing",
      match: { abilityId: action("7767"), source: silkie },
      postRun: ({ state }) => {
        const spreeRound = state.silkie.spreeRound + 1;
        const next = { ...state, silkie: { ...state.silkie, spreeRound } };
        if (spreeRound === 2 || spreeRound === 3) {
          return { state: next };
        }
        let message = spreeRound === 1 ? "underPuff" : "avoidPuffs";
        if (state.silkie.suds === "CE1") {
          message = "global.getUnder";
        }
        if (state.silkie.suds === "CE2") {
          message = "soapIntercards";
        }
        return { state: next, alerts: [callout(message, { severity: "info" })] };
      },
    },
    onCast(
      "total-wash",
      { abilityId: action("7750"), source: silkie },
      callout("global.bleedAoe", { severity: "info" }),
    ),
    {
      id: "second-puff-tether",
      eventKind: "Tether",
      match: { source: silkenPuff },
      condition: (context) => context.state.silkie.puffRound === 2 && isYou(context),
      postRun: ({ state, event }) => {
        const wind = state.silkie.suds === "CE1";
        if (!wind && state.silkie.suds !== "CE2") {
          return { alerts: [callout("baitPuff", { durationMs: 6000 })] };
        }
        const puff = state.silkie.puffs[event.sourceId];
        if (puff === undefined || puff.effect === "CE9") {
          return { diagnostic: "insufficientEvidence" };
        }
        return {
          state: {
            ...state,
            silkie: {
              ...state.silkie,
              safeAfterBait: wind ? "puffMiddleSafe" : "puffIntercardSafe",
            },
          },
          alerts: [
            callout("puffBaitPosition", {
              durationMs: 6000,
              values: {
                tail: wind ? "green" : "blue",
                dir: puff.direction,
                puff: puff.effect === "CEA" ? "blue" : "yellow",
              },
            }),
          ],
        };
      },
    },
    {
      id: "second-puff-safe",
      eventKind: "Tether",
      match: { source: silkenPuff },
      condition: (context) => context.state.silkie.puffRound === 2 && isYou(context),
      delayMs: 6500,
      postRun: ({ state }) => {
        const message = state.silkie.safeAfterBait;
        if (state.silkie.puffRound !== 2 || message === null) {
          return undefined;
        }
        return {
          state: { ...state, silkie: { ...state.silkie, safeAfterBait: null } },
          alerts: [callout(message)],
        };
      },
    },
    {
      id: "brim-over",
      eventKind: "ActionEffect",
      match: { abilityId: action("776E"), source: ewer },
      suppressMs: 1000,
      alert: callout("avoidEwers"),
    },
    {
      id: "third-puff",
      eventKind: "ActionEffect",
      match: { abilityId: action("776F"), source: ewer, target: silkenPuff },
      delayMs: 1100,
      suppressMs: 2000,
      postRun: ({ state }) => ({ alerts: [thirdPuff(state.silkie)] }),
    },
  ] satisfies EncounterTriggers<State>;
}
