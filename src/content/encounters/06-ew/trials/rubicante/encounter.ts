import {
  type Direction8,
  type EncounterDefinition,
  callout,
  defineEncounter,
  isYou,
  matchTable,
  onCast,
  responses,
  rotate8,
} from "$src/content/api";

const source = "Rubicante";
const purgation = { abilityId: ["7CC4", "80E8"], source } as const;
const impactAllowanceMs = 2500;
const lineDirection = matchTable("location", [
  ["05", "N"],
  ["06", "NE"],
  ["07", "E"],
  ["08", "SE"],
  ["09", "S"],
  ["0A", "SW"],
  ["0B", "W"],
  ["0C", "NW"],
]);
const lineOffsets = matchTable("flags", [
  ["00010004", 0],
  ["00020004", 1],
  ["00080004", -1],
]);
const ringOffsets = matchTable("flags", [
  ["00020001", -1],
  ["00200010", 1],
]);

type State = {
  line: { direction: Direction8; offset: number } | null;
  ringOffset: number | null;
  purgationCast: { abilityId: string; impactDeadlineMs: number } | null;
  dualfireOnPlayer: boolean;
};

export const encounter = defineEncounter({
  id: "ew-trial-rubicante",
  zoneId: "447",
  initialState: (): State => ({
    line: null,
    ringOffset: null,
    purgationCast: null,
    dualfireOnPlayer: false,
  }),
  triggers: [
    onCast("inferno-raidwide", { abilityId: "7CEA", source }, responses.aoe()),
    {
      id: "purgation-line",
      eventKind: "MapEffect",
      match: { flags: lineOffsets.keys, location: lineDirection.keys },
      updateState: ({ event, state }) => {
        const direction = lineDirection.get(event.location);
        const offset = lineOffsets.get(event.flags);
        return direction === undefined || offset === undefined
          ? state
          : { ...state, line: { direction, offset } };
      },
    },
    {
      id: "purgation-rotation",
      eventKind: "MapEffect",
      match: { flags: ringOffsets.keys, location: "02" },
      updateState: ({ event, state }) => ({
        ...state,
        ringOffset: ringOffsets.get(event.flags) ?? null,
      }),
    },
    {
      id: "ordeal-of-purgation",
      eventKind: "StartsUsing",
      match: purgation,
      updateState: ({ nowMs, event, state }) => ({
        ...state,
        purgationCast: {
          abilityId: event.abilityId,
          impactDeadlineMs: nowMs + event.castTimeMs + impactAllowanceMs,
        },
      }),
      delayMs: 200,
      postRun: ({ event, state }) => {
        const { line, ringOffset } = state;
        // The two unrotated turns are distinguished by the line flag. The later cast
        // rotates the cone in the direction opposite the middle ring arrows.
        const offset = event.abilityId === "80E8" ? ringOffset : line?.offset;
        const direction =
          line === null || offset === null || offset === undefined
            ? "unknown"
            : rotate8(line.direction, offset);
        return {
          state: { ...state, line: null, ringOffset: null },
          alerts: [callout("avoidCone", { durationMs: 8000, values: { direction } })],
        };
      },
    },
    {
      id: "ordeal-impact",
      eventKind: "ActionExecution",
      match: purgation,
      updateState: ({ nowMs, event, state }) => {
        const cast = state.purgationCast;
        const observedCast = cast?.abilityId === event.abilityId && nowMs < cast.impactDeadlineMs;
        // A paired cast already consumed its line and rotation at the warning.
        return {
          ...state,
          line: observedCast ? state.line : null,
          ringOffset: observedCast ? state.ringOffset : null,
          purgationCast: null,
        };
      },
    },
    onCast("shattering-heat", { abilityId: "7CEB", source }, responses.tankBuster()),
    {
      id: "blazing-rapture",
      eventKind: "StartsUsing",
      match: { abilityId: "7CD2", source },
      delayMs: 5000,
      response: responses.bigAoe(),
    },
    {
      id: "inferno-spread",
      eventKind: "StartsUsing",
      match: { abilityId: "7CDA", source },
      condition: isYou,
      response: responses.spread(),
    },
    {
      id: "flamerake",
      eventKind: "StartsUsing",
      match: { abilityId: "7CDD", source },
      delayMs: 3000,
      alert: callout("flamerake"),
    },
    {
      id: "soulscald",
      eventKind: "ActionEffect",
      match: { abilityId: "7CE8", source: "Rubicante Mirage" },
      suppressMs: 500,
      response: responses.moveAway({ severity: "alert" }),
    },
    {
      id: "dualfire-marker",
      eventKind: "headMarker",
      match: { markerId: "00E6" },
      condition: isYou,
      updateState: ({ state }) => ({ ...state, dualfireOnPlayer: true }),
      alert: callout("global.tankCleaveOnYou"),
    },
    {
      id: "dualfire",
      eventKind: "StartsUsing",
      match: { abilityId: "7D95", source },
      delayMs: 500,
      postRun: ({ world, state }) => ({
        state: { ...state, dualfireOnPlayer: false },
        alerts: state.dualfireOnPlayer
          ? []
          : [
              callout(
                world.player.isRole("healer") ? "global.tankCleave" : "global.avoidTankCleave",
                { severity: "info" },
              ),
            ],
      }),
    },
    onCast(
      "sweeping-immolation",
      { abilityId: "7CE3", source },
      callout("stackBehind", { severity: "info" }),
    ),
  ],
} satisfies EncounterDefinition<State>);
