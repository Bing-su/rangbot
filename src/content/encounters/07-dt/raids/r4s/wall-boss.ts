import { type EncounterTriggers, type RuleContext, callout, responses } from "$src/content/api";

import { type Phase, type State, initialSunrise } from "./state";

const phases: Record<string, Phase> = {
  "95F2": "crosstail",
  "9623": "twilight",
  "9AB9": "midnight",
  "9622": "sunrise",
};
const phaseOrder: readonly Phase[] = ["door", "crosstail", "twilight", "midnight", "sunrise"];
function advancesPhase({ state, event }: RuleContext<"StartsUsing" | "ActionEffect", State>) {
  const phase = phases[event.abilityId];
  return phase !== undefined && phaseOrder.indexOf(phase) > phaseOrder.indexOf(state.phase);
}
function observePhase({ state, event }: RuleContext<"StartsUsing" | "ActionEffect", State>) {
  return {
    ...state,
    phase: phases[event.abilityId] ?? state.phase,
    sunrise: initialSunrise(),
    sabbathSequence: state.sabbathSequence + 1,
    twilightCleaves: [],
    twilightResolved: false,
    twilightSecond: null,
    midnightCardinalsFirst: null,
    midnightFirst: null,
    midnightSecond: null,
  };
}
const conversions: Record<string, NonNullable<State["aetherial"]>> = {
  "9602": "fireLeft",
  "9603": "iceLeft",
  "9604": "fireRight",
  "9605": "iceRight",
};
const swordSafe: Record<string, string> = {
  "95F9": "swordSidesBack",
  "95FA": "swordFrontBack",
  "95FB": "swordFrontSides",
};

export const wallBoss = [
  {
    id: "wall-phase",
    eventKind: "StartsUsing",
    match: { abilityId: ["95F2", "9623", "9AB9", "9622"], source: "Wicked Thunder" },
    condition: advancesPhase,
    updateState: observePhase,
  },
  {
    id: "wall-phase-recovery",
    eventKind: "ActionEffect",
    match: { abilityId: ["95F2", "9623", "9AB9", "9622"], source: "Wicked Thunder" },
    condition: advancesPhase,
    updateState: observePhase,
  },
  {
    id: "azure-thunder",
    eventKind: "StartsUsing",
    match: { abilityId: "962F", source: "Wicked Thunder" },
    response: responses.aoe(),
  },
  {
    id: "wicked-thunder",
    eventKind: "StartsUsing",
    match: { abilityId: "949B", source: "Wicked Thunder" },
    response: responses.bigAoe(),
  },
  {
    id: "mustard-initial",
    eventKind: "StartsUsing",
    match: { abilityId: "961E", source: "Wicked Thunder" },
    postRun: ({ state, world }) => {
      const next = { ...state, mustardTargets: [], kindlingTargets: [] };
      const role = world.player.role();
      if (role === undefined) {
        return { state: next, diagnostic: "insufficientEvidence" };
      }
      return {
        state: next,
        alerts: [
          callout(role === "tank" ? "mustardTethers" : "global.spread", { severity: "info" }),
        ],
      };
    },
  },
  {
    id: "mustard-collect",
    eventKind: "ActionEffect",
    match: { abilityId: ["961F", "9620"], source: "Wicked Thunder" },
    updateState: ({ state, event, world }) => {
      const id = world.actor(event.targetId).id;
      const key = event.abilityId === "961F" ? "mustardTargets" : "kindlingTargets";
      if (id === undefined || state[key].includes(id)) {
        return state;
      }
      return { ...state, [key]: [...state[key], id] };
    },
  },
  {
    id: "mustard-followup",
    eventKind: "ActionEffect",
    match: { abilityId: "961F", source: "Wicked Thunder" },
    delayMs: 200,
    suppressMs: 1000,
    postRun: ({ state, world }) => {
      const next = { ...state, mustardTargets: [], kindlingTargets: [] };
      // Six distinct hits establish the two eligible receivers; a missing hit must not nominate a player.
      if (
        world.player.id === undefined ||
        state.mustardTargets.length !== 2 ||
        state.kindlingTargets.length !== 4 ||
        new Set([...state.mustardTargets, ...state.kindlingTargets]).size !== 6
      ) {
        return { state: next, diagnostic: "insufficientEvidence" };
      }
      if (state.kindlingTargets.some((id) => world.player.matches(id))) {
        return { state: next };
      }
      if (!state.mustardTargets.some((id) => world.player.matches(id))) {
        return { state: next, alerts: [callout("mustardGet", { severity: "info" })] };
      }
      const party = world.partyRoster()?.event.party;
      if (party?.length !== 8 || new Set(party.map(({ id }) => world.actor(id).id)).size !== 8) {
        return { state: next, diagnostic: "insufficientEvidence" };
      }
      const receivers = party.filter(
        ({ id }) =>
          ![...state.mustardTargets, ...state.kindlingTargets].some((target) =>
            world.actor(id).matches(target),
          ),
      );
      if (receivers.length !== 2 || receivers.some(({ name }) => name === null || name === "")) {
        return { state: next, diagnostic: "insufficientEvidence" };
      }
      return {
        state: next,
        alerts: [
          callout("mustardPass", {
            severity: "info",
            values: { to: receivers.map(({ name }) => name).join(", ") },
          }),
        ],
      };
    },
  },
  {
    id: "wicked-special",
    eventKind: "StartsUsing",
    match: { abilityId: ["9610", "9612"], source: "Wicked Thunder" },
    postRun: ({ state, event }) => {
      const safe = event.abilityId === "9610" ? "Sides" : "Middle";
      const alert =
        state.twilightSecond === null
          ? callout(`special${safe}`)
          : callout("twilightSpecial", { values: { dir: state.twilightSecond, safe } });
      return {
        state: { ...state, twilightSecond: null, twilightResolved: true, twilightCleaves: [] },
        alerts: [alert],
      };
    },
  },
  {
    id: "aetherial-conversion",
    eventKind: "StartsUsing",
    match: { abilityId: ["9602", "9603", "9604", "9605"], source: "Wicked Thunder" },
    postRun: ({ state, event }) => {
      const effect = conversions[event.abilityId];
      if (effect === undefined) {
        return { diagnostic: "insufficientEvidence" };
      }
      return {
        state: { ...state, aetherial: effect },
        alerts:
          state.aetherial === null
            ? []
            : [
                callout("aetherialStored", {
                  severity: "info",
                  durationMs: 7000,
                  values: { effect },
                }),
              ],
      };
    },
  },
  {
    id: "tail-thrust",
    eventKind: "StartsUsing",
    match: { abilityId: ["9606", "9607", "9608", "9609"], source: "Wicked Thunder" },
    postRun: ({ state }) =>
      state.aetherial === null
        ? { diagnostic: "insufficientEvidence" }
        : { alerts: [callout(`tail.${state.aetherial}`)] },
  },
  {
    id: "cross-tail-tank",
    eventKind: "StartsUsing",
    match: { abilityId: "95F2", source: "Wicked Thunder" },
    condition: ({ world }) => {
      return world.player.isRole("tank");
    },
    delayMs: 3000,
    alert: callout("tankLimitBreak", { severity: "alarm" }),
  },
  {
    id: "cross-tail-party",
    eventKind: "StartsUsing",
    match: { abilityId: "95F2", source: "Wicked Thunder" },
    condition: ({ world }) => {
      const job = world.player.job();
      return (
        job.kind === "available" &&
        (job.definition?.combatRole === "healer" || job.definition?.combatRole === "dps")
      );
    },
    delayMs: 1000,
    response: responses.bigAoe(),
  },
  {
    id: "wicked-blaze",
    eventKind: "headMarker",
    match: { markerId: "013C" },
    condition: ({ state }) => state.phase === "crosstail",
    suppressMs: 1000,
    alert: callout("global.healerGroups", { severity: "info" }),
  },
  {
    id: "flame-slash",
    eventKind: "StartsUsing",
    match: { abilityId: "9614", source: "Wicked Thunder" },
    alert: callout("global.sides"),
  },
  {
    id: "raining-swords-towers",
    eventKind: "ActionEffect",
    match: { abilityId: "9614", source: "Wicked Thunder" },
    alert: callout("swordTowers"),
  },
  {
    id: "sword-quiver-raidwide",
    eventKind: "StartsUsing",
    match: { abilityId: ["95F9", "95FA", "95FB"], source: "Wicked Thunder" },
    response: responses.bigAoe(),
  },
  {
    id: "sword-quiver-safe",
    eventKind: "ActionEffect",
    match: { abilityId: ["95F9", "95FA", "95FB"], source: "Wicked Thunder" },
    postRun: ({ event }) => {
      const safe = swordSafe[event.abilityId];
      return safe === undefined
        ? { diagnostic: "insufficientEvidence" }
        : { alerts: [callout(safe)] };
    },
  },
] satisfies EncounterTriggers<State>;
