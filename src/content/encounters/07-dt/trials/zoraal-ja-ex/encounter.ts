import {
  type EncounterDefinition,
  type EncounterTrigger,
  type RuleContext,
  type SharedState,
  callout,
  defineEncounter,
  isYou,
  responses,
} from "$src/content/api";
import {
  type Platform,
  type Position,
  type Tile,
  boardTile,
  platformAt,
  projectToMain,
  swordPosition,
} from "$src/content/encounters/07-dt/trials/zoraal-ja-board";

import { type TrackLayout, forgedTrackAdvice, observeTrackLayout } from "./forged-track";
import { type Quadrant, knockaroundMessage, observeKnockaroundSword } from "./knockaround";
import { type Settings, settings } from "./settings";
import { vollokMessage } from "./vollok";

const boss = "Zoraal Ja";
const fang = "Fang";
type Phase = "arena" | "swords" | "lines" | "knockaround";
type State = {
  phase: Phase;
  vollokUnsafe: readonly Tile[];
  trackLayout: TrackLayout;
  trackSwords: readonly Position[];
  drumTargets: readonly string[];
  drumFar: boolean | null;
  knockPlatform: Platform | null;
  unsafeQuadrants: readonly Quadrant[];
  cantTakeTornadoJump: boolean;
  halfCircuitSide: "left" | "right" | null;
  seenHalfCircuit: boolean;
};
type Groups = { phase: "StartsUsing" | "ActionEffect" };
type Definition = EncounterDefinition<State, Groups, Settings>;
type Trigger = EncounterTrigger<State, SharedState, Settings>;

const phases: Readonly<Record<string, Phase | undefined>> = {
  "9397": "swords",
  "938F": "knockaround",
  "938A": "lines",
  "93A2": "arena",
};

function observePhase({ event, state }: RuleContext<"StartsUsing" | "ActionEffect", State>): State {
  const phase = phases[event.abilityId];
  if (phase === undefined || phase === state.phase) {
    return state;
  }
  return { ...state, phase };
}

const forwardBackward = [
  { ids: ["937B", "999A"], front: true, message: "frontRight" },
  { ids: ["937C", "999B"], front: true, message: "frontLeft" },
  { ids: ["937D", "999C"], front: false, message: "backLeft" },
  { ids: ["937E", "999D"], front: false, message: "backRight" },
] as const;

function collectVollok({ state, event }: RuleContext<"StartsUsing", State>): State {
  const position = swordPosition(event);
  if (position === undefined) {
    return state;
  }
  const tile = boardTile(projectToMain(position, platformAt(position), 21.21));
  if (tile === undefined || state.vollokUnsafe.includes(tile)) {
    return state;
  }
  return { ...state, vollokUnsafe: [...state.vollokUnsafe, tile] };
}

const vollokHalfFull = {
  id: "vollok-half-full",
  eventKind: "StartsUsing",
  match: { abilityId: ["9368", "9369"], source: boss },
  condition: ({ state }) => state.phase === "swords" && !state.seenHalfCircuit,
  postRun: ({ state, event, context }) => {
    const side = event.abilityId === "9368" ? "west" : "east";
    const key = vollokMessage(state.vollokUnsafe, context.options.chasmVollokPriority, side);
    const next = { ...state, vollokUnsafe: [] };
    if (key === undefined) {
      return { state: next, diagnostic: "insufficientEvidence" };
    }
    const values = key.startsWith("lean") ? { side } : undefined;
    return { state: next, alerts: [callout(key, { values, durationMs: 6000 })] };
  },
} satisfies Trigger;

const vollokWithoutHalf = {
  id: "vollok-without-half-full",
  eventKind: "StartsUsing",
  match: { abilityId: "9399", source: fang },
  condition: ({ state }) => state.phase === "swords" && state.seenHalfCircuit,
  delayMs: 1000,
  suppressMs: 1000,
  postRun: ({ state, context }) => {
    const key = vollokMessage(state.vollokUnsafe, context.options.chasmVollokPriority);
    return {
      state: { ...state, vollokUnsafe: [] },
      ...(key === undefined
        ? { diagnostic: "insufficientEvidence" }
        : { alerts: [callout(key, { durationMs: 6000 })] }),
    };
  },
} satisfies Trigger;

const forgedTrack = {
  id: "forged-track",
  eventKind: "StartsUsing",
  match: { abilityId: "935F", source: boss },
  condition: ({ state }) => state.phase === "swords",
  delayMs: 600,
  postRun: ({ state }) => {
    const advice = forgedTrackAdvice(state.trackLayout, state.trackSwords);
    const next = { ...state, trackLayout: { fireWind: null, cross: null }, trackSwords: [] };
    const alert =
      advice === undefined
        ? callout("avoidSwords", { durationMs: 9000 })
        : callout("forgedTrack", { values: advice, durationMs: 9000 });
    return { state: next, alerts: [alert] };
  },
} satisfies EncounterTrigger<State>;

const bitterBuster = responses.tankBuster({ severity: "alert" });
const bitterWhirlwind = {
  id: "bitter-whirlwind",
  eventKind: "StartsUsing",
  match: { abilityId: "993E", source: boss },
  postRun: (context) => {
    if (context.world.player.isRole("tank") && !isYou(context)) {
      return { alerts: [callout("tankSwap", { severity: "alarm" })] };
    }
    return bitterBuster.evaluate(context);
  },
} satisfies EncounterTrigger<State>;

const drum = {
  id: "drum-of-vollok",
  eventKind: "StartsUsing",
  match: { abilityId: "938F", source: boss },
  delayMs: 300,
  suppressMs: 1000,
  postRun: ({ state, world }) => {
    const far = !state.drumTargets.some((id) => world.player.matches(id));
    return {
      state: { ...state, drumFar: far, drumTargets: [] },
      alerts: [callout(far ? "enumKnockback" : "enumOnYou")],
    };
  },
} satisfies EncounterTrigger<State>;

const collectKnockaround = {
  id: "collect-knockaround-swords",
  eventKind: "StartsUsing",
  match: { abilityId: "9393", source: fang },
  condition: ({ state }) => state.phase === "knockaround",
  updateState: ({ event, state }) => {
    const position = swordPosition(event);
    if (position === undefined) {
      return state;
    }
    const { platform, quadrant } = observeKnockaroundSword(position);
    return {
      ...state,
      knockPlatform: platform ?? state.knockPlatform,
      unsafeQuadrants: state.unsafeQuadrants.includes(quadrant)
        ? state.unsafeQuadrants
        : [...state.unsafeQuadrants, quadrant],
    };
  },
} satisfies EncounterTrigger<State>;

function halfCircuit(side: State["halfCircuitSide"], inwards: boolean): string {
  if (side === null) {
    return inwards ? "global.getIn" : "global.getOut";
  }
  if (side === "left") {
    return inwards ? "inLeft" : "outLeft";
  }
  return inwards ? "inRight" : "outRight";
}

export const encounter = defineEncounter({
  id: "dt-trial-zoraal-ja-ex",
  zoneId: "4B1",
  settings,
  initialState: (): State => ({
    phase: "arena",
    vollokUnsafe: [],
    trackLayout: { fireWind: null, cross: null },
    trackSwords: [],
    drumTargets: [],
    drumFar: null,
    knockPlatform: null,
    unsafeQuadrants: [],
    cantTakeTornadoJump: false,
    halfCircuitSide: null,
    seenHalfCircuit: false,
  }),
  triggers: [
    {
      id: "phase",
      eventGroup: "phase",
      match: { abilityId: ["9397", "938F", "938A", "93A2"], source: boss },
      events: {
        StartsUsing: { updateState: observePhase },
        ActionEffect: { updateState: observePhase },
      },
    },
    {
      id: "actualize",
      eventKind: "StartsUsing",
      match: { abilityId: "9398", source: boss },
      response: responses.aoe(),
    },
    ...forwardBackward.map(
      ({ ids, front, message }) =>
        ({
          id: message,
          eventKind: "StartsUsing",
          match: { abilityId: ids, source: boss },
          postRun: ({ state }) => {
            if (state.phase !== "knockaround" || state.drumFar === null) {
              return { alerts: [callout(message)] };
            }
            const movement = front === state.drumFar ? "goAcross" : "stay";
            return { alerts: [callout(message + "Knockaround", { values: { movement } })] };
          },
        }) satisfies EncounterTrigger<State>,
    ),
    {
      id: "regicidal-rage",
      eventKind: "StartsUsing",
      match: { abilityId: "993B", source: boss },
      postRun: ({ world }) => ({
        alerts: [
          world.player.isRole("tank")
            ? callout("global.tankTethers")
            : callout("avoidTankTethers", { severity: "info" }),
        ],
      }),
    },
    {
      id: "dawn-of-an-age",
      eventKind: "StartsUsing",
      match: { abilityId: "9397", source: boss },
      response: responses.aoe(),
    },
    {
      id: "collect-vollok-swords",
      eventKind: "StartsUsing",
      match: { abilityId: "9399", source: fang },
      updateState: collectVollok,
    },
    vollokHalfFull,
    {
      id: "swords-spread",
      eventKind: "headMarker",
      match: { markerId: "00B9" },
      condition: (context) => context.state.phase === "swords" && isYou(context),
      response: responses.spread({ severity: "alert" }),
    },
    {
      id: "forged-track-layout",
      eventKind: "MapEffect",
      match: { flags: ["00020001", "02000100"], location: ["02", "03", "05", "08"] },
      condition: ({ state }) => state.phase === "swords",
      updateState: ({ event, state }) => ({
        ...state,
        trackLayout: observeTrackLayout(state.trackLayout, event.location),
      }),
    },
    {
      id: "forged-track-swords",
      eventKind: "StartsUsing",
      match: { abilityId: "939C", source: fang },
      condition: ({ state }) => state.phase === "swords",
      updateState: ({ event, state }) => {
        const position = swordPosition(event);
        if (position === undefined || (position.y >= 85 && position.y <= 115)) {
          return state;
        }
        return { ...state, trackSwords: [...state.trackSwords, position] };
      },
    },
    forgedTrack,
    bitterWhirlwind,
    {
      id: "collect-drum-targets",
      eventKind: "StartsUsing",
      match: { abilityId: "938F", source: boss },
      updateState: ({ event, state }) => ({
        ...state,
        drumTargets: [...state.drumTargets, event.targetId],
      }),
    },
    drum,
    collectKnockaround,
    {
      id: "knockaround-spread",
      eventKind: "StartsUsing",
      match: { abilityId: "9393", source: fang },
      condition: ({ state }) => state.phase === "knockaround",
      delayMs: 200,
      suppressMs: 1000,
      postRun: ({ state }) => ({
        state: { ...state, unsafeQuadrants: [], knockPlatform: null },
        alerts: [
          callout(knockaroundMessage(state.unsafeQuadrants, state.knockPlatform, state.drumFar)),
        ],
      }),
    },
    {
      id: "tornado-resistance-gain",
      eventKind: "GainsEffect",
      match: { effectId: "830" },
      condition: (ctx) =>
        ctx.state.phase === "knockaround" && isYou(ctx) && ctx.event.durationMs > 10000,
      updateState: ({ state }) => ({ ...state, cantTakeTornadoJump: true }),
    },
    {
      id: "tornado-resistance-loss",
      eventKind: "LosesEffect",
      match: { effectId: "830" },
      condition: (ctx) => ctx.state.phase === "knockaround" && isYou(ctx),
      updateState: ({ state }) => ({ ...state, cantTakeTornadoJump: false }),
    },
    {
      id: "dutys-edge",
      eventKind: "StartsUsing",
      match: { abilityId: "9374", source: boss },
      alert: callout("global.stackMarker", { durationMs: 10000 }),
    },
    {
      id: "burning-chains",
      eventKind: "GainsEffect",
      match: { effectId: "301" },
      condition: isYou,
      postRun: ({ state }) => ({
        alerts: [callout(state.cantTakeTornadoJump ? "chainsStay" : "chainsGoAcross")],
      }),
    },
    {
      id: "collect-half-circuit",
      eventKind: "StartsUsing",
      match: { abilityId: ["936B", "936C"], source: boss },
      updateState: ({ event, state }) => ({
        ...state,
        halfCircuitSide: event.abilityId === "936B" ? "left" : "right",
      }),
    },
    {
      id: "half-circuit",
      eventKind: "StartsUsing",
      match: { abilityId: ["93A0", "93A1"], source: boss },
      delayMs: 300,
      postRun: ({ event, state }) => ({
        state: { ...state, seenHalfCircuit: true, halfCircuitSide: null },
        alerts: [callout(halfCircuit(state.halfCircuitSide, event.abilityId === "93A0"))],
      }),
    },
    {
      id: "might-of-vollok",
      eventKind: "StartsUsing",
      match: { abilityId: ["9368", "9369"], source: boss },
      condition: ({ state }) => state.phase === "lines" && state.seenHalfCircuit,
      postRun: ({ event }) => ({
        alerts: [callout(event.abilityId === "9368" ? "bossLeft" : "bossRight")],
      }),
    },
    {
      id: "half-circuit-recovery",
      eventKind: "ActionEffect",
      match: { abilityId: "939F", source: boss },
      updateState: ({ state }) => ({
        ...state,
        phase: "lines",
        seenHalfCircuit: true,
        halfCircuitSide: null,
      }),
    },
    vollokWithoutHalf,
  ],
} satisfies Definition);
