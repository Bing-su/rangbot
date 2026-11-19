import {
  type EncounterDefinition,
  type EncounterTrigger,
  callout,
  defineEncounter,
  isYou,
  responses,
} from "$src/content/api";

const boss = "Queen Eternal";
type GazeTarget = { id: string; name: string };
type State = {
  gazeTargets: readonly GazeTarget[];
  seenFirstCastellation: boolean;
  floating: boolean;
};

const forceWarnings = [
  ["8F1E", "global.goRight"],
  ["8F1F", "global.rightThenLeft"],
  ["8F20", "global.goLeft"],
  ["8F21", "global.leftThenRight"],
] as const;

const coneWarnings = [
  ["04000100", "global.goRight"],
  ["08000100", "frontCorner"],
  ["10000100", "global.goLeft"],
] as const;

const gravityWarnings = [
  { id: "2940", floating: false, message: "falling" },
  { id: "2941", floating: true, message: "floating" },
] as const;

const collectGaze = {
  id: "authority-gaze-targets",
  eventKind: "GainsEffect",
  match: { effectId: "EE7" },
  postRun: (context) => {
    const { state, event } = context;
    if (state.gazeTargets.some(({ id }) => id === event.targetId)) {
      return {};
    }
    const target = { id: event.targetId, name: event.target };
    const next = { ...state, gazeTargets: [...state.gazeTargets, target] };
    return {
      state: next,
      alerts: isYou(context) ? [callout("gazeLater", { severity: "info" })] : [],
    };
  },
} satisfies EncounterTrigger<State>;

const authorityGaze = {
  id: "authority-gaze-look-away",
  eventKind: "GainsEffect",
  match: { effectId: "EE7" },
  delayMs: ({ event }) => Math.max(0, event.durationMs - 5000),
  suppressMs: 5000,
  postRun: ({ state, world }) => {
    const personal = state.gazeTargets.some(({ id }) => world.player.matches(id));
    const others = state.gazeTargets
      .filter(({ id, name }) => name !== "" && !world.player.matches(id))
      .map(({ name }) => name);
    const next = { ...state, gazeTargets: [] };
    const [first] = others;
    if (first === undefined) {
      return { state: next, alerts: [callout("lookAway", { severity: "alarm" })] };
    }
    const target = personal ? first : others.join(", ");
    return {
      state: next,
      alerts: [
        callout(personal ? "gazeOnYou" : "gazeFromOthers", {
          severity: "alarm",
          values: { target },
        }),
      ],
    };
  },
} satisfies EncounterTrigger<State>;

export const encounter = defineEncounter({
  id: "dt-trial-queen-eternal",
  zoneId: "4B2",
  initialState: (): State => ({ gazeTargets: [], seenFirstCastellation: false, floating: false }),
  triggers: [
    ...forceWarnings.map(
      ([abilityId, key]) =>
        ({
          id: "legitimate-force-" + abilityId.toLowerCase(),
          eventKind: "StartsUsing",
          match: { abilityId, source: boss },
          alert: callout(key),
        }) satisfies EncounterTrigger<State>,
    ),
    {
      id: "raidwide",
      eventKind: "StartsUsing",
      match: { abilityId: ["8EFE", "8EFF", "8F00", "9A6B"], source: boss },
      response: responses.aoe(),
    },
    {
      id: "aethertithe-raidwide",
      eventKind: "StartsUsing",
      match: { abilityId: "8EFC", source: boss },
      alert: callout("lightRepeatedAoe", { severity: "info", durationMs: 30000 }),
    },
    ...coneWarnings.map(
      ([flags, key]) =>
        ({
          id: "aethertithe-" + flags,
          eventKind: "MapEffect",
          match: { flags },
          alert: callout(key),
        }) satisfies EncounterTrigger<State>,
    ),
    {
      id: "prosecution-of-war",
      eventKind: "headMarker",
      match: { markerId: "00DA" },
      response: responses.tankBuster(),
    },
    {
      id: "ruthless-regalia",
      eventKind: "headMarker",
      match: { markerId: "0001" },
      condition: isYou,
      alert: callout("regaliaOnYou"),
    },
    {
      id: "knockback",
      eventKind: "StartsUsing",
      match: { abilityId: ["8F01", "8F03"], source: boss },
      response: responses.knockback(),
    },
    {
      id: "initial-levitation",
      eventKind: "GainsEffect",
      match: { effectId: "EE6" },
      condition: (context) => !context.state.seenFirstCastellation && isYou(context),
      updateState: ({ state }) => ({ ...state, floating: true }),
      alert: callout("floating", { severity: "info" }),
    },
    ...gravityWarnings.map(
      ({ id, floating, message }) =>
        ({
          id: "gravity-" + id,
          eventKind: "SystemLogMessage",
          match: { id },
          postRun: ({ state }) => ({
            state: { ...state, floating },
            alerts: state.seenFirstCastellation ? [callout(message, { severity: "info" })] : [],
          }),
        }) satisfies EncounterTrigger<State>,
    ),
    {
      id: "castellation",
      eventKind: "ActionEffect",
      match: { abilityId: "8F05" },
      postRun: ({ state }) => ({
        state: { ...state, seenFirstCastellation: true },
        alerts: [callout(state.floating ? "middleWindows" : "groundWindows")],
      }),
    },
    {
      id: "brutal-crown",
      eventKind: "StartsUsing",
      match: { abilityId: "8F19", source: boss },
      alert: callout("robotCircle"),
    },
    {
      id: "divide-and-conquer",
      eventKind: "headMarker",
      match: { markerId: "0209" },
      // This marker is aimed at the boss; its data word carries the player's ID.
      condition: ({ world, event }) => world.player.matches(event.data0),
      response: responses.spread(),
    },
    collectGaze,
    authorityGaze,
    {
      id: "authority-hold-preview",
      eventKind: "GainsEffect",
      match: { effectId: "1022" },
      condition: isYou,
      alert: callout("bombSoon", { severity: "info" }),
    },
    {
      id: "authority-hold-stop",
      eventKind: "GainsEffect",
      match: { effectId: "1022" },
      condition: isYou,
      delayMs: ({ event }) => Math.max(0, event.durationMs - 4000),
      alert: callout("stopEverything", { severity: "alarm" }),
    },
    {
      id: "authority-flare",
      eventKind: "headMarker",
      match: { markerId: "0147" },
      condition: isYou,
      alert: callout("flareOnYou"),
    },
    {
      id: "authority-dorito",
      eventKind: "headMarker",
      match: { markerId: "0037" },
      condition: isYou,
      alert: callout("doritoStack"),
    },
    {
      id: "dynastic-diadem",
      eventKind: "StartsUsing",
      match: { abilityId: "9C7A", source: boss },
      alert: callout("global.getUnder", { severity: "info" }),
    },
    {
      id: "royal-banishment",
      eventKind: "StartsUsing",
      match: { abilityId: "8F24", source: boss },
      alert: callout("fiveAoes", { severity: "info", durationMs: 30000 }),
    },
  ],
} satisfies EncounterDefinition<State>);
