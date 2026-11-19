import {
  type EncounterDefinition,
  callout,
  canInterrupt,
  defineEncounter,
  responses,
} from "$src/content/api";

const boss = "Nechuciho";
type WhisperStart = "behind" | "right" | "front";
type State = { nextWhisper: WhisperStart | null; activeWhisper: WhisperStart | null };
const initialState = (): State => ({ nextWhisper: null, activeWhisper: null });
const whisperStarts: Readonly<Record<string, WhisperStart>> = {
  "9A45": "behind",
  "9A46": "right",
  "9A47": "front",
};

export const encounter = defineEncounter({
  id: "dt-hunt-nechuciho",
  zoneId: "4A3",
  initialState,
  rootActor: (event) =>
    event.kind === "StartsUsing" || event.kind === "Ability" || event.kind === "NetworkAOEAbility"
      ? event.sourceId
      : undefined,
  triggers: [
    {
      id: "word-of-the-wood",
      eventKind: "StartsUsing",
      match: { abilityId: "9BC0", source: boss },
      response: responses.getBehind(),
    },
    {
      id: "whisper-order",
      eventKind: "StartsUsing",
      match: { abilityId: ["9A45", "9A46", "9A47"], source: boss },
      updateState: ({ event, state }) => ({
        ...state,
        nextWhisper: whisperStarts[event.abilityId] ?? null,
      }),
    },
    {
      id: "whisper-combo",
      eventKind: "StartsUsing",
      match: { abilityId: "9A48", source: boss },
      postRun: ({ state }) => ({
        state: { nextWhisper: null, activeWhisper: state.nextWhisper },
        alerts: [
          callout(`whisper.${state.nextWhisper ?? "unknown"}`, {
            severity: "info",
            durationMs: 14000,
          }),
        ],
      }),
    },
    {
      id: "whisper-go-front",
      eventKind: "ActionEffect",
      match: { abilityId: "9A48", source: boss },
      condition: ({ state }) => (state.nextWhisper ?? state.activeWhisper) === "behind",
      suppressMs: 4100,
      delayMs: 4100,
      alert: callout("global.goFront"),
    },
    {
      id: "whisper-left-then-front",
      eventKind: "ActionEffect",
      match: { abilityId: "9A48", source: boss },
      condition: ({ state }) => (state.nextWhisper ?? state.activeWhisper) === "right",
      suppressMs: 4100,
      delayMs: 2100,
      alert: callout("whisper.leftThenFront"),
    },
    {
      id: "clear-whisper",
      eventKind: "ActionEffect",
      match: { abilityId: "9A48", source: boss },
      condition: ({ state }) => state.nextWhisper !== null || state.activeWhisper !== null,
      updateState: initialState,
    },
    {
      id: "level-five-death",
      eventKind: "StartsUsing",
      match: { abilityId: "9A44", source: boss },
      condition: canInterrupt,
      response: responses.stunOrInterrupt(),
    },
    {
      id: "sentinel-roar",
      eventKind: "StartsUsing",
      match: { abilityId: "9A43", source: boss },
      response: responses.aoe(),
    },
  ],
} satisfies EncounterDefinition<State>);
