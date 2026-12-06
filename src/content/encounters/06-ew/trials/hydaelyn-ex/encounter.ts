import {
  type EncounterDefinition,
  type EncounterTriggers,
  callout,
  defineEncounter,
  hasCoordinate,
  isYou,
  matchTable,
  onCast,
  responses,
} from "$src/content/api";

type Crystal = "spread" | "groups" | "stack";
type InitialMove =
  | "getIn"
  | "getOut"
  | "sides"
  | "frontBack"
  | "stack"
  | "intercards"
  | "avoidLineEnds";
type State = {
  crystal: Crystal | null;
  parhelion: boolean;
  brightSpectrumOnYou: boolean;
};

const source = "Hydaelyn";
const crystals = matchTable<Crystal>("abilityId", [
  ["659A", "groups"],
  ["6ED5", "groups"],
  ["659C", "spread"],
  ["659D", "spread"],
  ["659B", "stack"],
  ["659E", "stack"],
]);
const equinoxRows = [
  "opening/pull/first-mantle/highest-holy/equinox-2258",
  "opening/third-crystallize/equinox-3256",
  "final/exodus/second-mantle/parhelion/equinox-17838",
  "final/exodus/second-mantle/parhelic-circle/equinox-20749",
  "final/lightwaves/equinox-23595",
] as const;

function callCombination(move: InitialMove, crystal: Crystal | null, durationMs: number) {
  return crystal === null
    ? callout(`move.${move}`, { durationMs })
    : callout("combo", {
        durationMs,
        speechKey: "comboSpeech",
        values: { move, crystal },
      });
}

function resolveCrystal(
  state: Readonly<State>,
  move: InitialMove,
  plainDuration = 3000,
  comboDuration = plainDuration,
) {
  return {
    state: { ...state, crystal: null },
    alerts: [
      callCombination(move, state.crystal, state.crystal === null ? plainDuration : comboDuration),
    ],
  };
}

// Timeline cues give the preview before the effect. The observed effect consumes the stored crystal.
const equinoxCues: EncounterTriggers<State> = ([null, "spread", "groups", "stack"] as const).map(
  (crystal) =>
    ({
      id: `equinox-${crystal ?? "plain"}`,
      on: { kind: "timelineCue", eventId: equinoxRows, beforeMs: 3500 },
      condition: ({ state }) => state.crystal === crystal,
      alert:
        crystal === null
          ? callout("move.intercards", { durationMs: 3500 })
          : callout(`equinox.${crystal}`, {
              durationMs: 6500,
              speechKey: `equinoxSpeech.${crystal}`,
            }),
    }) satisfies EncounterTriggers<State>[number],
);

export const encounter = defineEncounter({
  id: "ew-trial-hydaelyn-ex",
  zoneId: "3E4",
  initialState: (): State => ({
    crystal: null,
    parhelion: false,
    brightSpectrumOnYou: false,
  }),
  triggers: [
    ...equinoxCues,
    onCast("raidwide", { abilityId: ["65C1", "65C2", "65A5", "6B54"], source }, responses.aoe()),
    {
      id: "shining-saber",
      eventKind: "StartsUsing",
      match: { abilityId: "68C8", source },
      postRun: ({ state }) => resolveCrystal(state, "stack", 4000, 7000),
    },
    {
      id: "parhelion",
      eventKind: "StartsUsing",
      match: { abilityId: "65B0", source },
      updateState: ({ state }) => ({ ...state, parhelion: true }),
    },
    {
      id: "crystallize",
      eventKind: "ActionExecution",
      match: { abilityId: crystals.keys, source },
      postRun: ({ state, event }) => {
        const crystal = crystals.get(event.abilityId);
        if (crystal === undefined) {
          return {};
        }
        return {
          state: { ...state, crystal },
          alerts: [callout("crystallize", { severity: "info", values: { crystal } })],
        };
      },
    },
    {
      id: "parhelion-water",
      eventKind: "ActionExecution",
      match: { abilityId: ["659A", "6ED5"], source },
      condition: ({ state }) => state.parhelion,
      delayMs: 5000,
      task: { policy: "keepPending" },
      postRun: ({ state }) => ({
        state: {
          ...state,
          crystal: state.crystal === "groups" ? null : state.crystal,
          parhelion: false,
        },
        alerts: [callout("global.healerGroups")],
      }),
    },
    {
      id: "holy-marker",
      eventKind: "GainsEffect",
      match: { effectId: "8E1", source, count: ["1B4", "1B5"] },
      delayMs: 2500,
      task: { policy: "replacePending" },
      postRun: ({ state, event }) =>
        resolveCrystal(state, event.count === "1B5" ? "getIn" : "getOut", 3500, 6500),
    },
    {
      id: "aureole",
      eventKind: "StartsUsing",
      match: { abilityId: ["6C91", "6F11", "65C5", "6F13"], source },
      postRun: ({ state, event }) =>
        resolveCrystal(
          state,
          event.abilityId === "6C91" || event.abilityId === "6F11" ? "sides" : "frontBack",
        ),
    },
    onCast("mousas-scorn", { abilityId: "65C0", source }, responses.sharedTankBuster()),
    {
      id: "crystal-of-light",
      eventKind: "ActionEffect",
      match: { abilityId: "65BE", source: "Crystal of Light" },
      condition: ({ event }) => hasCoordinate(event.sourceSnapshot.y),
      suppressMs: 60000,
      postRun: ({ event, world }) => {
        const y = event.sourceSnapshot.y;
        if (!hasCoordinate(y)) {
          return {};
        }
        const south = y > 100;
        const tank = world.player.isRole("tank");
        return {
          alerts: [
            callout(tank ? "moveEchoes" : "crystalsFirst", {
              severity: "info",
              values: { side: tank === south ? "N" : "S" },
            }),
          ],
        };
      },
    },
    {
      id: "exodus",
      eventKind: "ActionEffect",
      match: { abilityId: "6B55", source },
      delayMs: 5000,
      task: { policy: "keepPending" },
      response: responses.aoe(),
    },
    onCast(
      "heros-sundering",
      { abilityId: "65BF", source },
      responses.tankCleave({ severity: "alert" }),
    ),
    onCast(
      "infralateral-arc",
      { abilityId: "6669", source },
      callout("global.rolePositions", { severity: "info", durationMs: 4000 }),
    ),
    onCast("heros-glory", { abilityId: "65A8", source }, responses.getBehind()),
    {
      id: "parhelic-circle",
      eventKind: "StartsUsing",
      match: { abilityId: "65AC", source },
      updateState: ({ state }) => ({ ...state, crystal: null }),
      alert: callout("parhelicSpread", { durationMs: 9000, speechKey: "parhelicSpreadSpeech" }),
    },
    onCast("echoes", { abilityId: "65B5", source }, callout("echoes", { severity: "info" })),
    {
      id: "bright-spectrum",
      eventKind: "StartsUsing",
      match: { abilityId: "65B9", source },
      condition: isYou,
      updateState: ({ state }) => ({ ...state, brightSpectrumOnYou: true }),
      response: responses.spread(),
    },
    {
      id: "dichroic-spectrum",
      eventKind: "StartsUsing",
      match: { abilityId: "65B8", source },
      postRun: ({ state, event, world }) => ({
        state: { ...state, brightSpectrumOnYou: false },
        alerts:
          !state.brightSpectrumOnYou &&
          (world.player.matches(event.targetId) || world.player.isRole("tank"))
            ? [callout("global.sharedTankBuster", { severity: "info" })]
            : [],
      }),
    },
    {
      id: "equinox-resolution",
      eventKind: "ActionEffect",
      match: { abilityId: "65C3", source },
      updateState: ({ state }) => ({ ...state, crystal: null }),
    },
  ],
} satisfies EncounterDefinition<State>);
