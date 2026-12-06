import {
  type ActorReference,
  type EncounterTrigger,
  type EncounterTriggers,
  callout,
  isYou,
  onCast,
  positionEvidence,
} from "$src/content/api";

import { type State, hraesvelgr, nidhogg, timing } from "./state";

const glowing = ["6D33", "6D35"] as const;
const dragons = [nidhogg, hraesvelgr] as const;

const hallowed = {
  id: "hallowed-wings",
  eventKind: "StartsUsing",
  match: { abilityId: ["6D23", "6D24", "6D26", "6D27"], source: hraesvelgr },
  updateState: ({ state }) => ({ ...state, wings: state.wings + 1 }),
  capture: ({ state, nowMs }) => ({
    dragon: state.wings === 1 ? state.dragon : null,
    sampleFromMs: nowMs,
  }),
  request: ({ capture }) =>
    capture.dragon === null
      ? undefined
      : {
          actorIds: [capture.dragon.id],
          notBeforeMs: capture.sampleFromMs,
          ...timing,
        },
  guard: ({ state }) => state.phase === "dragons",
  postRun: ({ event, world, capture, query }) => {
    const left = event.abilityId === "6D23" || event.abilityId === "6D24";
    const headDown = event.abilityId === "6D23" || event.abilityId === "6D26";
    const tank = world.player.isRole("tank");
    const positioning = headDown
      ? { tank: "tanksNear", party: "partyFar" }
      : { tank: "tanksFar", party: "partyNear" };
    const head = tank ? positioning.tank : positioning.party;
    const wings = left ? "left" : "right";
    const sample = positionEvidence(
      world,
      capture.dragon,
      { ...timing, notBeforeMs: capture.sampleFromMs },
      query,
    );
    if (sample === undefined || sample.x === 100) {
      return {
        alerts: [callout("wings.wingsHead", { durationMs: 6000, values: { wings, head } })],
      };
    }
    const dive = sample.x < 100 ? "forward" : "backward";
    return {
      alerts: [callout("wings.wingsDiveHead", { durationMs: 6000, values: { wings, head, dive } })],
    };
  },
} satisfies EncounterTrigger<State, { dragon: ActorReference | null; sampleFromMs: number }>;

export const dragonTriggers: EncounterTriggers<State> = [
  {
    id: "great-wyrmsbreath-busters",
    eventKind: "StartsUsing",
    match: { abilityId: ["6D32", "6D34"], source: dragons },
    postRun: ({ event, world }) => {
      const nid = event.abilityId === "6D32";
      if (world.player.isRole("tank")) {
        return { alerts: [callout(nid ? "nidhogg.tanksApart" : "hraesvelgr.tanksApart")] };
      }
      return {
        alerts: [
          callout(nid ? "nidhogg.nidTankbuster" : "hraesvelgr.hraesvelgrTankbuster", {
            severity: "info",
          }),
        ],
      };
    },
  },
  {
    id: "great-wyrmsbreath-glow-collect",
    eventKind: "StartsUsing",
    match: { abilityId: glowing, source: dragons },
    condition: ({ state, event }) => !state.glows.includes(event.abilityId),
    updateState: ({ state, event }) => ({ ...state, glows: [...state.glows, event.abilityId] }),
  },
  {
    id: "great-wyrmsbreath-shared",
    eventKind: "StartsUsing",
    match: { abilityId: glowing, source: dragons },
    delayMs: 300,
    suppressMs: 1000,
    guard: ({ state }) => state.phase === "dragons",
    postRun: ({ state, world }) => ({
      state: { ...state, glows: [] },
      alerts:
        state.glows.length === 2
          ? [
              callout("bothBreaths.sharedBuster", {
                severity: world.player.isRole("tank") ? "alert" : "info",
              }),
            ]
          : [],
    }),
  },
  {
    id: "mortal-vow-holder",
    eventKind: "GainsEffect",
    match: { effectId: "B50" },
    suppressMs: 1000,
    updateState: ({ state, event }) => ({
      ...state,
      vow: { id: event.targetId, name: event.target },
    }),
  },
  {
    id: "akh-afah",
    eventKind: "StartsUsing",
    match: { abilityId: ["6D41", "6D43"], source: dragons },
    suppressMs: 2000,
    alert: callout("akhAfah.groups"),
  },
  {
    id: "nidhogg-actor",
    eventKind: "AddedCombatant",
    condition: ({ event }) => event.npcNameId === "3458" && event.npcBaseId === "12612",
    updateState: ({ state, event, world }) => ({
      ...state,
      dragon: world.actor(event.id).reference,
    }),
  },
  hallowed,
  onCast("hot-wing", { abilityId: "6D2B", source: nidhogg }, callout("hotWing.text")),
  onCast("hot-tail", { abilityId: "6D2D", source: nidhogg }, callout("hotTail.text")),
  {
    id: "boiling-freezing",
    eventKind: "GainsEffect",
    match: { effectId: ["B52", "B53"] },
    condition: isYou,
    delayMs: ({ event }) => Math.max(0, event.durationMs - 6000),
    postRun: ({ event }) => ({
      alerts: [
        callout(event.effectId === "B52" ? "wyrmsbreath.hraesvelgr" : "wyrmsbreath.nidhogg", {
          severity: "info",
        }),
      ],
    }),
  },
  {
    id: "pyretic",
    eventKind: "GainsEffect",
    match: { effectId: "B52" },
    condition: isYou,
    delayMs: ({ event }) => Math.max(0, event.durationMs - 1000),
    alert: callout("pyretic.text", { severity: "info", durationMs: 4000 }),
  },
  {
    id: "flame-assignments",
    eventKind: "GainsEffect",
    match: { effectId: ["AC6", "AC7"] },
    condition: ({ state }) => !state.flameCalled,
    postRun: ({ state, event, world }) => {
      const target = event.targetId;
      const spreads =
        event.effectId === "AC6" && !state.spreads.includes(target)
          ? [...state.spreads, target]
          : state.spreads;
      const stacks =
        event.effectId === "AC7" && !state.stacks.includes(target)
          ? [...state.stacks, target]
          : state.stacks;
      const flameCalled = spreads.length >= 4 && stacks.length >= 2;
      const next = { ...state, spreads, stacks, flameCalled };
      if (!flameCalled) {
        return { state: next };
      }
      let key = "flame.nodebuff";
      if (spreads.some((id) => world.player.matches(id))) {
        key = "flame.spread";
      } else if (stacks.some((id) => world.player.matches(id))) {
        key = "flame.stack";
      }
      return { state: next, alerts: [callout(key, { severity: "info" })] };
    },
  },
];
