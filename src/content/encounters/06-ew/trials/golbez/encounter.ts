import {
  type Direction8,
  type EncounterDefinition,
  callout,
  defineEncounter,
  matchTable,
  onCast,
  responses,
} from "$src/content/api";

type ShadowSet = { directions: Direction8[]; startedAtMs: number };
type State = { shadows: ShadowSet | null; recentShadowActions: string[] };
const source = "Golbez";
const shadowDirection = matchTable("abilityId", [
  ["844F", "N"],
  ["8450", "E"],
  ["8451", "W"],
  ["8452", "S"],
]);
const shadowHistoryLimit = shadowDirection.keys.length * 2;
// The source has 19.7s from the setup to its following sync, and 92.9s until the next setup.
const shadowSetWindowMs = 30_000;

export const encounter = defineEncounter({
  id: "ew-trial-golbez",
  zoneId: "474",
  initialState: (): State => ({ shadows: null, recentShadowActions: [] }),
  triggers: [
    {
      id: "terrastorm",
      eventKind: "ActionEffect",
      match: { abilityId: "8463", source },
      suppressMs: 1000,
      alert: callout("avoidMeteor", { severity: "info" }),
    },
    onCast("crescent-blade", { abilityId: "846B", source }, responses.getBehind()),
    onCast("void-meteor", { abilityId: "84AC", source }, responses.tankBuster()),
    onCast(
      "binding-cold",
      { abilityId: "84B2", source },
      callout("global.bleedAoe", { severity: "info" }),
    ),
    onCast("black-fang", { abilityId: "8471", source }, responses.bigAoe()),
    onCast(
      "shadow-crescent",
      { abilityId: "8487", source },
      callout("behindThenOut", { speechKey: "behindThenOutSpeech" }),
    ),
    {
      id: "gale-sphere",
      eventKind: "ActionEffect",
      match: { abilityId: "844D", source },
      suppressMs: 1000,
      updateState: ({ state }) => ({ ...state, shadows: null }),
    },
    {
      id: "gale-sphere-shadows",
      eventKind: "ActionEffect",
      match: { abilityId: shadowDirection.keys, source: "Golbez's Shadow" },
      postRun: ({ state, event, nowMs }) => {
        const direction = shadowDirection.get(event.abilityId);
        const action = `${event.sourceId}:${event.actionSequence}:${event.abilityId}`;
        if (direction === undefined || state.recentShadowActions.includes(action)) {
          return {};
        }
        // Remember the previous wave's actions while collecting its successor.
        const recentShadowActions = [...state.recentShadowActions, action].slice(
          -shadowHistoryLimit,
        );
        const current = state.shadows;
        const active =
          current !== null && nowMs - current.startedAtMs < shadowSetWindowMs ? current : null;
        if (active?.directions.includes(direction) === true) {
          return { state: { ...state, recentShadowActions } };
        }
        const directions = [...(active?.directions ?? []), direction];
        const [first, second, third, fourth] = directions;
        if (
          first === undefined ||
          second === undefined ||
          third === undefined ||
          fourth === undefined
        ) {
          return {
            state: {
              shadows: { directions, startedAtMs: active?.startedAtMs ?? nowMs },
              recentShadowActions,
            },
          };
        }
        return {
          state: { shadows: null, recentShadowActions },
          alerts: [
            callout("galeSphere", {
              severity: "info",
              speechKey: "galeSphereSpeech",
              values: { first, second, third, fourth },
            }),
          ],
        };
      },
    },
    onCast("eventide-fall", { abilityId: "8482", source }, callout("global.stackMarker")),
    {
      id: "immolating-shade",
      eventKind: "StartsUsing",
      match: { abilityId: "8495", source },
      alert: callout("immolatingShade", { speechKey: "immolatingShadeSpeech" }),
      resolve: ({ event }) => ({ player: event.target }),
    },
  ],
} satisfies EncounterDefinition<State>);
