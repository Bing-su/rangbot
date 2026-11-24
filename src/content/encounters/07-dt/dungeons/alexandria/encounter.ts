import {
  type EncounterDefinition,
  type EncounterTrigger,
  callout,
  defineEncounter,
  isYou,
  onCast,
  responses,
} from "$src/content/api";

type PurgeStep = { actorId: string; instruction: "in" | "avoid" };
type Marker = "tankbuster" | "spread" | null;
type State = { interferons: PurgeStep[]; markedForDisinfection: boolean; marker00DA: Marker };

const antivirus = "Antivirus X";
const amalgam = "Amalgam";
const eliminator = "Eliminator";

// Either a seal or a cast from the arena boss identifies which mechanic uses 00DA.
const arenaEvidence = [
  { source: antivirus, room: "1104", marker: null },
  { source: amalgam, room: "118F", marker: "tankbuster" },
  { source: eliminator, room: "1193", marker: "spread" },
] as const;
const markerEvidence = arenaEvidence.flatMap(
  ({ source, room, marker }): EncounterTrigger<State>[] => [
    {
      id: `marker-arena-${room}`,
      eventKind: "SystemLogMessage",
      match: { id: ["7DC", "7DD"], param1: room },
      updateState: ({ state }) => ({ ...state, marker00DA: marker }),
    },
    {
      id: `marker-boss-${room}`,
      eventKind: "StartsUsing",
      match: { source },
      condition: ({ state }) => state.marker00DA !== marker,
      updateState: ({ state }) => ({ ...state, marker00DA: marker }),
    },
  ],
);

export const encounter = defineEncounter({
  id: "dt-dungeon-alexandria",
  zoneId: "4AF",
  initialState: (): State => ({ interferons: [], markedForDisinfection: false, marker00DA: null }),
  triggers: [
    ...markerEvidence,
    {
      id: "immune-response-front",
      eventKind: "StartsUsing",
      match: { abilityId: "8E1A", source: antivirus },
      alert: callout("global.sides"),
    },
    {
      id: "immune-response-sides",
      eventKind: "StartsUsing",
      match: { abilityId: "8E1C", source: antivirus },
      alert: callout("goFront"),
    },
    {
      id: "interferon-order",
      eventKind: "AddedCombatant",
      match: { npcNameId: ["12842", "12843"] },
      condition: ({ event, state }) =>
        !state.interferons.some(({ actorId }) => actorId === event.id),
      updateState: ({ event, state }) => ({
        ...state,
        interferons: [
          ...state.interferons,
          { actorId: event.id, instruction: event.npcNameId === "12843" ? "avoid" : "in" },
        ],
      }),
      delayMs: 500,
      postRun: ({ state }) => {
        const [first, second, third, fourth, fifth] = state.interferons;
        if (state.interferons.length !== 5 || !first || !second || !third || !fourth || !fifth) {
          return undefined;
        }
        return {
          state: { ...state, interferons: [] },
          alerts: [
            callout("interferonOrder", {
              severity: "info",
              durationMs: 15000,
              values: {
                first: first.instruction,
                second: second.instruction,
                third: third.instruction,
                fourth: fourth.instruction,
                fifth: fifth.instruction,
              },
            }),
          ],
        };
      },
    },
    {
      id: "purge-resolved",
      eventKind: "ActionEffect",
      match: { abilityId: ["8E1E", "8E1F"], source: ["Interferon R", "Interferon C"] },
      updateState: ({ state }) => ({ ...state, interferons: [] }),
    },
    {
      id: "disinfection",
      eventKind: "headMarker",
      match: { markerId: "0158" },
      updateState: (context) => ({ ...context.state, markedForDisinfection: isYou(context) }),
      postRun: (context) =>
        isYou(context) ? { alerts: [callout("avoidStackWithCleave")] } : undefined,
    },
    {
      id: "quarantine",
      eventKind: "headMarker",
      match: { markerId: "003E" },
      delayMs: 500,
      guard: ({ state }) => !state.markedForDisinfection,
      response: responses.stack(),
    },
    {
      id: "disinfection-resolved",
      eventKind: "ActionEffect",
      match: { abilityId: "8E21", source: antivirus },
      updateState: ({ state }) => ({ ...state, markedForDisinfection: false }),
    },
    onCast("cytolysis", { abilityId: "8E23", source: antivirus }, responses.aoe()),
    onCast("amalgam-raidwide", { abilityId: ["8DF1", "8DE3"], source: amalgam }, responses.aoe()),
    {
      id: "supercell-matrix-triangle",
      eventKind: "StartsUsing",
      match: { abilityId: "98E0", source: amalgam },
      alert: callout("outsideLightningTriangle"),
    },
    {
      id: "supercell-matrix-lasers",
      eventKind: "StartsUsing",
      match: { abilityId: "98E2", source: amalgam },
      suppressMs: 1000,
      alert: callout("avoidWallLasers"),
    },
    {
      id: "centralized-current",
      eventKind: "StartsUsing",
      match: { abilityId: "8DE7", source: amalgam },
      alert: callout("global.sides"),
    },
    {
      id: "split-current",
      eventKind: "StartsUsing",
      match: { abilityId: "8DEB", source: amalgam },
      alert: callout("getMiddle"),
    },
    {
      id: "static-spark",
      eventKind: "headMarker",
      match: { markerId: "008B" },
      condition: isYou,
      response: responses.spread(),
    },
    {
      id: "amalgamight",
      eventKind: "headMarker",
      match: { markerId: "00DA" },
      condition: ({ state }) => state.marker00DA === "tankbuster",
      response: responses.tankBuster(),
    },
    {
      id: "superbolt",
      eventKind: "headMarker",
      match: { markerId: "00A1" },
      response: responses.stack(),
    },
    {
      id: "ternary-charge",
      eventKind: "StartsUsing",
      match: { abilityId: "9955", source: amalgam },
      alert: callout("outThenIn", { severity: "info" }),
    },
    onCast("disruption", { abilityId: "8F9D", source: eliminator }, responses.aoe()),
    onCast("partition-left", { abilityId: "9951", source: eliminator }, responses.goRight()),
    onCast(
      "partition-right",
      { abilityId: ["985F", "9946"], source: eliminator },
      responses.goLeft(),
    ),
    {
      id: "terminate",
      eventKind: "StartsUsing",
      match: { abilityId: "9ABF", source: eliminator },
      alert: callout("avoidHandLaser"),
    },
    {
      id: "halo-of-destruction",
      eventKind: "StartsUsing",
      match: { abilityId: "9AC0", source: eliminator },
      suppressMs: 1000,
      alert: callout("underElimbit"),
    },
    {
      id: "electray",
      eventKind: "headMarker",
      match: { markerId: "00DA" },
      condition: (context) => context.state.marker00DA === "spread" && isYou(context),
      response: responses.spread(),
    },
    {
      id: "eliminator-stack",
      eventKind: "ActionEffect",
      match: { abilityId: ["8FAA", "8FB2"], source: eliminator },
      response: responses.stack(),
    },
    {
      id: "holo-ark",
      eventKind: "ActionEffect",
      match: { abilityId: "8FB5", source: eliminator },
      updateState: ({ state }) => ({ ...state, marker00DA: "spread" }),
      delayMs: 5000,
      response: responses.aoe(),
    },
    onCast("impact", { abilityId: "8FBA", source: eliminator }, responses.knockback()),
    {
      id: "light-of-salvation",
      eventKind: "headMarker",
      match: { markerId: "0216" },
      condition: isYou,
      response: responses.spread(),
    },
    {
      id: "elimination",
      eventKind: "StartsUsing",
      match: { abilityId: "8FBB", source: eliminator },
      alert: callout("avoidMultipleLasers"),
    },
  ],
} satisfies EncounterDefinition<State>);
