import {
  type EncounterDefinition,
  type EncounterTrigger,
  callout,
  defineEncounter,
  responses,
} from "$src/content/api";

const boss = "Yehehetoaua'pyo";
type Turn = "left" | "right";
type Side = "front" | "right" | "back" | "left" | "unknown";
type State = { windups: Turn[]; followup: { ability: string; side: Side } | null };
const cleaves: Readonly<Record<string, Record<Turn | "unknown", readonly [Side, Side]>>> = {
  "96E8": { left: ["back", "left"], right: ["back", "right"], unknown: ["back", "unknown"] },
  "96E9": { left: ["front", "right"], right: ["front", "left"], unknown: ["front", "unknown"] },
  "96EA": { left: ["right", "left"], right: ["left", "right"], unknown: ["unknown", "unknown"] },
  "96EB": { left: ["left", "right"], right: ["right", "left"], unknown: ["unknown", "unknown"] },
};
const cleaveMatch = { abilityId: ["96E8", "96E9", "96EA", "96EB"], source: boss } as const;

const followup = {
  id: "spit-tail-followup",
  eventKind: "ActionEffect",
  match: cleaveMatch,
  condition: ({ state, event }) =>
    state.followup !== null &&
    state.followup.ability === event.abilityId &&
    state.followup.side !== "unknown",
  suppressMs: 1000,
  capture: ({ state }) => ({ side: state.followup?.side ?? "unknown" }),
  delayMs: 1000,
  postRun: ({ capture }) => ({ alerts: [callout(`side.${capture.side}`)] }),
} satisfies EncounterTrigger<State, { side: Side }>;

export const encounter = defineEncounter({
  id: "dt-hunt-yehehetoauapyo",
  zoneId: "4A6",
  initialState: (): State => ({ windups: [], followup: null }),
  rootActor: (event) => {
    if (event.kind === "GainsEffect") {
      return event.targetId;
    }
    return event.kind === "StartsUsing" ||
      event.kind === "Ability" ||
      event.kind === "NetworkAOEAbility"
      ? event.sourceId
      : undefined;
  },
  triggers: [
    {
      id: "whirling-omen",
      eventKind: "StartsUsing",
      match: { abilityId: "9BC6", source: boss },
      response: responses.aoe(),
    },
    {
      id: "windup",
      eventKind: "GainsEffect",
      match: { effectId: ["FBD", "FBF", "FBE", "FC0"], target: boss },
      updateState: ({ state, event }) => ({
        ...state,
        windups: [
          ...state.windups,
          event.effectId === "FBD" || event.effectId === "FBF" ? "left" : "right",
        ],
      }),
    },
    {
      id: "spit-tail",
      eventKind: "StartsUsing",
      match: cleaveMatch,
      postRun: ({ state, event }) => {
        const ability = event.abilityId;
        const [turn, ...windups] = state.windups;
        const [first, second] = cleaves[ability]?.[turn ?? "unknown"] ?? ["unknown", "unknown"];
        return {
          state: { windups, followup: { ability, side: second } },
          alerts: [
            callout(first === "unknown" ? "side.unknown" : "cleave", {
              severity: "info",
              durationMs: 6000,
              values: { first, second },
            }),
          ],
        };
      },
    },
    followup,
  ],
} satisfies EncounterDefinition<State>);
