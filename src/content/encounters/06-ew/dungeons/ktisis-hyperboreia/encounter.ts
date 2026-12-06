import {
  type EncounterDefinition,
  callout,
  defineEncounter,
  onCast,
  responses,
} from "$src/content/api";

const lyssa = "Lyssa";
const ladon = "Ladon Lord";
const hermes = "Hermes";
const centerHead = "AFC";
const rightHead = "AFD";
const leftHead = "AFE";
const headIds = [centerHead, rightHead, leftHead] as const;
const safeFromHead = {
  [centerHead]: "global.goFront",
  [rightHead]: "backLeft",
  [leftHead]: "backRight",
};
// Inhale precedes centering by about 6s. The next use is more than 25s later.
const breathEvidenceMs = 15_000;

type BreathEvidence = { heads: Record<string, number>; openingCenterAtMs: number | null };
type State = { breath: BreathEvidence; isHermes: boolean };
const emptyBreath = (): BreathEvidence => ({ heads: {}, openingCenterAtMs: null });

export const encounter = defineEncounter({
  id: "ew-dungeon-ktisis-hyperboreia",
  zoneId: "3CE",
  initialState: (): State => ({ breath: emptyBreath(), isHermes: false }),
  triggers: [
    onCast("skull-dasher", { abilityId: "625E", source: lyssa }, responses.tankBuster()),
    onCast("frigid-stomp", { abilityId: "625D", source: lyssa }, responses.aoe()),
    onCast("heavy-smash", { abilityId: "625C", source: lyssa }, responses.stack()),
    onCast("scratch", { abilityId: "648F", source: ladon }, responses.tankBuster()),
    onCast("intimidation", { abilityId: "648D", source: ladon }, responses.aoe()),
    onCast("pyric-blast", { abilityId: "648E", source: ladon }, responses.stack()),
    {
      id: "pyric-breath-heads",
      eventKind: "GainsEffect",
      match: { effectId: headIds },
      updateState: ({ event, nowMs, state }) => ({
        ...state,
        breath: { ...state.breath, heads: { ...state.breath.heads, [event.effectId]: nowMs } },
      }),
    },
    {
      id: "opening-centering",
      eventKind: "ActionEffect",
      match: { abilityId: "6485", source: ladon, phase: "ladon/first" },
      updateState: ({ nowMs, state }) => ({
        ...state,
        breath: { ...state.breath, openingCenterAtMs: nowMs },
      }),
    },
    {
      id: "pyric-breath",
      eventKind: "ActionEffect",
      match: { abilityId: "6485", source: ladon },
      delayMs: 2000,
      suppressMs: 5000,
      postRun: ({ nowMs, state }) => {
        const { heads, openingCenterAtMs } = state.breath;
        const activeHeads = Object.entries(heads)
          .filter(([, observedAtMs]) => nowMs - observedAtMs < breathEvidenceMs)
          .map(([head]) => head);
        const nextState = { ...state, breath: emptyBreath() };
        if (activeHeads.length === 2) {
          const safe = headIds.find((head) => !activeHeads.includes(head));
          if (safe !== undefined) {
            return { state: nextState, alerts: [callout(safeFromHead[safe])] };
          }
        }
        if (
          activeHeads.length === 1 &&
          activeHeads[0] === centerHead &&
          openingCenterAtMs !== null &&
          nowMs - openingCenterAtMs < breathEvidenceMs
        ) {
          return { state: nextState, alerts: [callout("global.awayFromFront")] };
        }
        return { state: nextState, diagnostic: "insufficientEvidence" };
      },
    },
    {
      id: "hermes-arena-seal",
      eventKind: "SystemLogMessage",
      match: { id: "7DC", param1: "EB8" },
      updateState: ({ state }) => ({ ...state, isHermes: true }),
    },
    {
      id: "trismegistos",
      eventKind: "StartsUsing",
      match: { abilityId: "651E", source: hermes },
      updateState: ({ state }) => ({ ...state, isHermes: true }),
      response: responses.aoe(),
    },
    {
      id: "true-tornado",
      eventKind: "headMarker",
      match: { markerId: "00DA" },
      condition: ({ state }) => state.isHermes,
      response: responses.tankCleave({ severity: "alert" }),
    },
    onCast("true-aero", { abilityId: "652B", source: hermes }, responses.spread()),
    onCast("true-bravery", { abilityId: "6533", source: hermes }, responses.interrupt()),
    {
      id: "cosmic-kiss",
      eventKind: "ActionEffect",
      match: { abilityId: "6523", source: "Meteor" },
      suppressMs: 5000,
      alert: callout("unbrokenMeteor", { severity: "info" }),
    },
  ],
} satisfies EncounterDefinition<State>);
