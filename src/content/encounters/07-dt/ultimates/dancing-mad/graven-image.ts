import {
  type ActorReference,
  type EncounterTrigger,
  type EncounterTriggers,
  type RuleContext,
  beforeCastEnds,
  callout,
  isYou,
  responses,
} from "$src/content/api";

import { endKefkaPhase, image, inP1, kefka } from "./phase";
import { type ImageTether, type State, hasOnlyIceTell } from "./state";

function tetherKind(count: number, x: number | undefined): ImageTether {
  if (x === undefined) {
    return "unknown";
  }
  if (count === 1 && x > 99 && x < 101) {
    return "pulse";
  }
  if (count === 2 && x > 101 && x < 103) {
    return "gravitas";
  }
  if (count === 2 && x > 125) {
    return "vitrophyre";
  }
  if (count === 3 && x < 100) {
    return "indulgent";
  }
  return count === 3 && x > 106 && x < 108 ? "idyllic" : "unknown";
}

const tetherActions = {
  pulse: "BAA9",
  gravitas: "BAAC",
  vitrophyre: "BAB0",
  indulgent: "BAB5",
  idyllic: "BAB6",
} satisfies Record<Exclude<ImageTether, "unknown">, string>;

type TetherCapture = { actor: ActorReference | null; round: number };

function imageTetherRole({
  capture,
  state,
  world,
}: {
  capture: TetherCapture;
  state: State;
  world: RuleContext<"Tether", State>["world"];
}): ImageTether {
  const { actor, round } = capture;
  const placement = actor === null ? undefined : state.image.placements[actor.id];
  const current = world.actor(actor?.id);
  if (
    placement === undefined ||
    !current.matchesReference(actor) ||
    !current.matchesReference(placement.actor)
  ) {
    return "unknown";
  }
  return tetherKind(round, placement.x);
}

const tetherCallouts = {
  pulse: "global.knockback",
  gravitas: "imagePuddleMiddle",
  vitrophyre: "imagePuddleSpread",
  indulgent: "imageConfuseTether",
  idyllic: "imageSleepTether",
  unknown: "imageTetherOnYou",
} as const satisfies Record<ImageTether, string>;

function imageRound(state: State): number {
  return hasOnlyIceTell(state.magic) ? Math.max(2, state.image.count) : state.image.count;
}

function captureImageTether({ event, state, world }: RuleContext<"Tether", State>): TetherCapture {
  return {
    actor: world.actor(event.sourceId).reference,
    round: imageRound(state),
  };
}

const personalImageTether = {
  id: "graven-image-personal-tether",
  eventKind: "Tether",
  match: { id: "002D" },
  condition: (context) => inP1(context) && isYou(context),
  capture: captureImageTether,
  delayMs: 100,
  task: { cancelOn: endKefkaPhase },
  postRun: ({ capture, state, world }) => {
    if (capture.round !== imageRound(state)) {
      return undefined;
    }
    const tether = imageTetherRole({ capture, state, world });
    const next = { ...state, image: { ...state.image, tether } };
    if (capture.round !== 1 && capture.round !== 3) {
      return { state: next };
    }
    return {
      state: next,
      alerts: [
        callout(tetherCallouts[tether], {
          severity: "info",
          durationMs: capture.round === 1 ? 7000 : 5500,
        }),
      ],
    };
  },
} satisfies EncounterTrigger<State, TetherCapture>;

const iceImageTether = {
  id: "graven-image-ice-tether",
  eventKind: "Tether",
  match: { id: "002D" },
  condition: (context) =>
    inP1(context) &&
    isYou(context) &&
    imageRound(context.state) === 2 &&
    hasOnlyIceTell(context.state.magic),
  capture: captureImageTether,
  delayMs: 2000,
  task: { cancelOn: endKefkaPhase },
  postRun: (context) => ({
    alerts: [
      callout(tetherCallouts[imageTetherRole(context)], { severity: "info", durationMs: 6000 }),
    ],
  }),
} satisfies EncounterTrigger<State, TetherCapture>;

const imageTetherReminder = {
  id: "graven-image-tether-reminder",
  eventKind: "Tether",
  match: { id: "002D" },
  condition: (context) => inP1(context) && isYou(context) && context.state.image.count === 3,
  capture: captureImageTether,
  delayMs: 5600,
  task: { cancelOn: endKefkaPhase },
  postRun: (context) => ({
    alerts: [callout(tetherCallouts[imageTetherRole(context)], { durationMs: 4000 })],
  }),
} satisfies EncounterTrigger<State, TetherCapture>;

export const imageTriggers = [
  {
    id: "revolting-ruin-cleave",
    eventKind: "headMarker",
    match: { markerId: "00DA" },
    condition: inP1,
    postRun: ({ event, world }) => {
      if (world.player.matches(event.targetId)) {
        return { alerts: [callout("global.tankCleaveOnYou")] };
      }
      const role = world.player.role();
      if ((role === "tank" || role === "healer") && event.target !== "") {
        return { alerts: [callout("imageCleaveOnPlayer", { values: { player: event.target } })] };
      }
      return { alerts: [callout("global.avoidTankCleaves")] };
    },
  },
  {
    id: "graven-image-round",
    eventKind: "StartsUsing",
    match: { source: kefka, abilityId: "BCF2" },
    condition: inP1,
    updateState: ({ state }) => ({
      ...state,
      image: { ...state.image, count: state.image.count + 1 },
    }),
  },
  {
    id: "graven-image-second-round-recovery",
    eventKind: "StartsUsing",
    match: { source: kefka, abilityId: "BA95" },
    condition: ({ state }) => inP1({ state }) && state.image.count < 2,
    updateState: ({ state }) => ({ ...state, image: { ...state.image, count: 2 } }),
  },
  {
    id: "graven-image-placements",
    eventKind: "ActorSetPos",
    condition: ({ event, state }) => inP1({ state }) && event.id.startsWith("4"),
    updateState: ({ event, state, world }) => {
      const actor = world.actor(event.id).reference;
      if (actor === null) {
        return state;
      }
      return {
        ...state,
        image: {
          ...state.image,
          placements: { ...state.image.placements, [actor.id]: { actor, x: event.x } },
        },
      };
    },
  },
  personalImageTether,
  iceImageTether,
  imageTetherReminder,
  {
    id: "graven-image-tether-resolved",
    eventKind: "ActionEffect",
    match: { source: image, abilityId: ["BAA9", "BAAC", "BAB0", "BAB5", "BAB6"] },
    condition: inP1,
    updateState: ({ event, state }) => {
      const tether = state.image.tether;
      if (tether === "unknown" || (tether !== null && tetherActions[tether] === event.abilityId)) {
        return { ...state, image: { ...state.image, tether: null } };
      }
      return state;
    },
  },
  {
    id: "wave-cannon-targets",
    eventKind: "ActionEffect",
    match: { source: image, abilityId: "BAA8" },
    condition: inP1,
    updateState: ({ event, state, world }) => {
      const target = world.actor(event.targetId).id;
      if (target === undefined || state.image.cannonTargets.includes(target)) {
        return state;
      }
      return {
        ...state,
        image: { ...state.image, cannonTargets: [...state.image.cannonTargets, target] },
      };
    },
  },
  {
    id: "wave-cannon-towers",
    eventKind: "ActionEffect",
    match: { source: image, abilityId: "BAA8" },
    condition: inP1,
    delayMs: 100,
    suppressMs: 1000,
    task: { cancelOn: endKefkaPhase },
    postRun: ({ state, world }) => {
      const targets = state.image.cannonTargets;
      if (targets.some(world.player.matches)) {
        const alert =
          targets.length > 4
            ? callout("waveCannonExtraTower", { severity: "info" })
            : callout("waveCannonAvoidTowers");
        return { alerts: [alert] };
      }
      const key =
        world.player.id !== undefined && targets.length >= 4
          ? "global.getTowers"
          : "waveCannonCheckTowers";
      return { alerts: [callout(key)] };
    },
  },
  {
    id: "vitrophyre-movement",
    eventKind: "ActionEffect",
    match: { source: image, abilityId: "BAAC" },
    condition: inP1,
    suppressMs: 1000,
    postRun: ({ state }) => ({
      alerts: [
        callout(state.image.tether === "vitrophyre" ? "imageSpreadPuddles" : "imageAvoidTethers"),
      ],
    }),
  },
  {
    id: "light-of-judgment",
    eventKind: "StartsUsing",
    match: { source: kefka, abilityId: "C622" },
    response: responses.bigAoe(),
  },
  {
    id: "hyperdrive-tankbuster",
    eventKind: "StartsUsing",
    match: { source: kefka, abilityId: "C622" },
    delayMs: beforeCastEnds(2000),
    task: { cancelOn: endKefkaPhase },
    response: responses.tankBuster(),
  },
] satisfies EncounterTriggers<State>;
