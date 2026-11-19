import {
  type EncounterDefinition,
  type EncounterTrigger,
  callout,
  defineEncounter,
  responses,
} from "$src/content/api";

import {
  type Corner,
  type InnerTile,
  safeTrackTile,
  safeVollokCorner,
  trackUnsafeTiles,
  vollokCorner,
} from "./swords";

const boss = "Zoraal Ja";
const fang = "Fang";
type Target = { id: string; name: string };
type State = {
  reapingTargets: readonly Target[];
  seenSync: boolean;
  vollokUnsafe: readonly Corner[];
  trackUnsafe: readonly InnerTile[];
  circuitSide: "left" | "right" | null;
};

const collectReaping = {
  id: "collect-bitter-reaping",
  eventKind: "StartsUsing",
  match: { abilityId: "937A", source: boss },
  updateState: ({ event, state }) => {
    if (state.reapingTargets.some(({ id }) => id === event.targetId)) {
      return state;
    }
    return {
      ...state,
      reapingTargets: [...state.reapingTargets, { id: event.targetId, name: event.target }],
    };
  },
} satisfies EncounterTrigger<State>;

const bitterReaping = {
  id: "bitter-reaping",
  eventKind: "StartsUsing",
  match: { abilityId: "937A", source: boss },
  delayMs: 200,
  suppressMs: 1000,
  postRun: ({ state, world }) => {
    const next = { ...state, reapingTargets: [] };
    if (state.reapingTargets.some(({ id }) => world.player.matches(id))) {
      return {
        state: next,
        alerts: [callout("global.tankBusterOnYou", { severity: "info" })],
      };
    }
    const names = state.reapingTargets.map(({ name }) => name).filter((name) => name !== "");
    const buster =
      names.length === 0
        ? callout("global.tankBuster", { severity: "info" })
        : callout("global.tankBusterOnPlayer", {
            severity: "info",
            values: { player: names.join(" + ") },
          });
    return { state: next, alerts: [buster] };
  },
} satisfies EncounterTrigger<State>;

const collectVollok = {
  id: "vollok-sword-positions",
  eventKind: "StartsUsing",
  match: { abilityId: "9358", source: fang },
  updateState: ({ event, state }) => {
    const corner = vollokCorner(event, state.seenSync);
    if (corner === undefined || state.vollokUnsafe.includes(corner)) {
      return state;
    }
    return { ...state, vollokUnsafe: [...state.vollokUnsafe, corner] };
  },
} satisfies EncounterTrigger<State>;

const chasmOfVollok = {
  id: "chasm-of-vollok",
  eventKind: "StartsUsing",
  match: { abilityId: "9358", source: fang },
  delayMs: 200,
  suppressMs: 1000,
  postRun: ({ state }) => {
    const safe = safeVollokCorner(state.vollokUnsafe);
    return {
      state: { ...state, vollokUnsafe: [] },
      ...(safe === undefined
        ? { diagnostic: "insufficientEvidence" }
        : { alerts: [callout(safe)] }),
    };
  },
} satisfies EncounterTrigger<State>;

const collectTracks = {
  id: "track-sword-positions",
  eventKind: "StartsUsing",
  match: { abilityId: "9361", source: fang },
  updateState: ({ event, state }) => {
    const unsafe = trackUnsafeTiles(event).filter((tile) => !state.trackUnsafe.includes(tile));
    return unsafe.length === 0
      ? state
      : { ...state, trackUnsafe: [...state.trackUnsafe, ...unsafe] };
  },
} satisfies EncounterTrigger<State>;

const forgedTrack = {
  id: "forged-track",
  eventKind: "StartsUsing",
  match: { abilityId: "9361", source: fang },
  delayMs: 2000,
  suppressMs: 1000,
  postRun: ({ state }) => ({
    state: { ...state, trackUnsafe: [] },
    alerts: [
      callout(safeTrackTile(state.trackUnsafe) ?? "avoidLineCleaves", { durationMs: 10500 }),
    ],
  }),
} satisfies EncounterTrigger<State>;

function halfCircuitMessage(side: State["circuitSide"], abilityId: string): string {
  const under = abilityId === "936E";
  if (side === null) {
    return under ? "global.getUnder" : "global.getOut";
  }
  if (side === "left") {
    return under ? "underLeft" : "outLeft";
  }
  return under ? "underRight" : "outRight";
}

export const encounter = defineEncounter({
  id: "dt-trial-zoraal-ja",
  zoneId: "4B0",
  initialState: (): State => ({
    reapingTargets: [],
    seenSync: false,
    vollokUnsafe: [],
    trackUnsafe: [],
    circuitSide: null,
  }),
  triggers: [
    {
      id: "raidwide",
      eventKind: "StartsUsing",
      match: { abilityId: ["934B", "934C", "9354", "9356"], source: boss },
      response: responses.aoe(),
    },
    {
      id: "patricidal-pique",
      eventKind: "StartsUsing",
      match: { abilityId: "9353", source: boss },
      response: responses.tankBuster(),
    },
    {
      id: "double-edged-swords",
      eventKind: "StartsUsingExtra",
      match: { id: "9352" },
      suppressMs: 4000,
      postRun: ({ event }) => {
        // ACT headings use south as zero. The first sword's facing fixes the order.
        const north = Math.round(2 - (2 * event.heading) / Math.PI) % 4 === 0;
        return {
          alerts: [callout(north ? "backThenFront" : "frontThenBack", { durationMs: 7300 })],
        };
      },
    },
    {
      id: "shadow-burst",
      eventKind: "StartsUsing",
      match: { abilityId: "934D", source: "Shadow Of Tural" },
      delayMs: 3000,
      suppressMs: 1000,
      alert: callout("awayFromAdds", { severity: "info" }),
    },
    {
      id: "vorpal-contracting",
      eventKind: "StartsUsing",
      match: { abilityId: "934E", source: boss },
      alert: callout("contracting", { severity: "info", durationMs: 9500 }),
    },
    {
      id: "vorpal-expanding",
      eventKind: "StartsUsing",
      match: { abilityId: "934E", source: boss },
      delayMs: 11500,
      alert: callout("expanding", { severity: "info", durationMs: 9500 }),
    },
    {
      id: "intermission-raidwide",
      eventKind: "StartsUsing",
      match: { abilityId: "9370", source: boss },
      response: responses.bigAoe({ severity: "alert" }),
    },
    {
      id: "smiting-circuit-under",
      eventKind: "StartsUsing",
      match: { abilityId: "9366", source: boss },
      alert: callout("global.getUnder"),
    },
    {
      id: "smiting-circuit-out",
      eventKind: "StartsUsing",
      match: { abilityId: "9367", source: boss },
      alert: callout("global.getOut"),
    },
    collectReaping,
    bitterReaping,
    {
      id: "observe-sync",
      eventKind: "StartsUsing",
      match: { abilityId: "9359", source: boss },
      updateState: ({ state }) => ({ ...state, seenSync: true }),
    },
    collectVollok,
    chasmOfVollok,
    collectTracks,
    forgedTrack,
    {
      id: "dutys-edge",
      eventKind: "ActionEffect",
      match: { abilityId: "8AEF", source: boss },
      response: responses.stack(),
    },
    {
      id: "half-full",
      eventKind: "StartsUsing",
      match: { abilityId: ["9368", "9369"], source: boss },
      postRun: ({ event }) => ({
        alerts: [callout(event.abilityId === "9368" ? "global.goLeft" : "global.goRight")],
      }),
    },
    {
      id: "collect-half-circuit",
      eventKind: "StartsUsing",
      match: { abilityId: ["936B", "936C"], source: boss },
      updateState: ({ event, state }) => ({
        ...state,
        circuitSide: event.abilityId === "936B" ? "left" : "right",
      }),
    },
    {
      id: "half-circuit",
      eventKind: "StartsUsing",
      match: { abilityId: ["936E", "936F"], source: boss },
      delayMs: 300,
      postRun: ({ event, state }) => ({
        state: { ...state, circuitSide: null },
        alerts: [callout(halfCircuitMessage(state.circuitSide, event.abilityId))],
      }),
    },
  ],
} satisfies EncounterDefinition<State>);
