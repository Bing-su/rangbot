import {
  type EncounterDefinition,
  type RuleContext,
  callout,
  defineEncounter,
  isYou,
  onCast,
  responses,
} from "$src/content/api";

const face = "Face";
const smallFace = "Relatively Small Face";
const frameworker = "Frameworker";
const bigCheese = "The Big Cheese";
const colors = ["ACB", "ACC"] as const;
const syncGraceMs = 2500;
// The source schedules Mixed Feelings 9.0–9.2s after its Lines of Fire.
const preparedColorLifetimeMs = 9200 + syncGraceMs;
// The shortest gaps across a missed use are 31.6s to preparation and 40.7s to impact.
const firstSkippedPreparationMs = 31600 - syncGraceMs;
const unpreparedColorLifetimeMs = 40700 - syncGraceMs;
// The delayed preparations after Mixed Feelings are 36.8s and 39.7s later.
const delayedPreparationStartMs = 36800 - syncGraceMs;
const delayedPreparationEndMs = 39700 + syncGraceMs;

type State = {
  firstMixUntilMs: number;
  color: {
    effectId: string;
    gainedAtMs: number;
    expiresAtMs: number;
    preparedUntilMs: number | null;
  } | null;
  pendingMixUntilMs: number;
};

const initialState = (): State => ({
  firstMixUntilMs: 0,
  color: null,
  pendingMixUntilMs: 0,
});

function mixedFeelings({ event, nowMs, state }: RuleContext<"StartsUsing", State>) {
  const { color } = state;
  let message = "checkFaceColor";
  if (
    color !== null &&
    nowMs < color.expiresAtMs &&
    (color.preparedUntilMs === null
      ? nowMs + event.castTimeMs < color.gainedAtMs + unpreparedColorLifetimeMs
      : nowMs < color.preparedUntilMs)
  ) {
    message = color.effectId === "ACB" ? "redFace" : "blueFace";
  } else if (nowMs < state.firstMixUntilMs) {
    message = "eitherFace";
  }
  return {
    state: {
      ...state,
      firstMixUntilMs: 0,
      color: null,
      // Allow the same late arrival as the ability's timeline sync.
      pendingMixUntilMs: nowMs + event.castTimeMs + syncGraceMs,
    },
    alerts: [callout(message, { severity: "info" })],
  };
}

export const encounter = defineEncounter({
  id: "ew-dungeon-smileton",
  zoneId: "3D0",
  initialState,
  triggers: [
    {
      id: "face-arena-seal",
      eventKind: "SystemLogMessage",
      match: { id: "7DC", param1: "EBE" },
      // The first Mixed Feelings resolves around +18.1s. The next Lines of Fire is at +23.2s.
      updateState: ({ nowMs }) => ({ ...initialState(), firstMixUntilMs: nowMs + 20_000 }),
    },
    onCast(
      "off-my-lawn",
      { abilityId: "673E", source: face },
      callout("oneRowKnockback", { severity: "info" }),
    ),
    onCast("tempers-flare", { abilityId: "6743", source: face }, responses.aoe()),
    onCast("heart-on-fire", { abilityId: "6742", source: face }, responses.tankBuster()),
    {
      id: "face-color-gain",
      eventKind: "GainsEffect",
      match: { effectId: colors, source: smallFace },
      condition: isYou,
      updateState: ({ event, nowMs, state }) => ({
        ...state,
        firstMixUntilMs: 0,
        color: {
          effectId: event.effectId,
          gainedAtMs: nowMs,
          expiresAtMs: nowMs + event.durationMs,
          preparedUntilMs: null,
        },
      }),
    },
    {
      id: "face-color-loss",
      eventKind: "LosesEffect",
      match: { effectId: colors, source: smallFace },
      condition: isYou,
      updateState: ({ event, state }) =>
        state.color?.effectId === event.effectId ? { ...state, color: null } : state,
    },
    {
      // Retire prepared evidence after that use even if its cast and impact are lost.
      id: "lines-of-fire",
      eventKind: "ActionEffect",
      match: { abilityId: "6735", source: face },
      updateState: ({ nowMs, state }) => {
        const { color } = state;
        if (color === null) {
          return state;
        }
        const ageMs = nowMs - color.gainedAtMs;
        const belongsToNextUse =
          ageMs < firstSkippedPreparationMs ||
          (ageMs >= delayedPreparationStartMs && ageMs < delayedPreparationEndMs);
        if (!belongsToNextUse) {
          return { ...state, color: null };
        }
        const preparedUntilMs = Math.min(
          color.preparedUntilMs ?? Infinity,
          nowMs + preparedColorLifetimeMs,
        );
        return {
          ...state,
          color: { ...color, preparedUntilMs },
        };
      },
    },
    {
      id: "mixed-feelings",
      eventKind: "StartsUsing",
      match: { abilityId: "6738", source: face },
      suppressMs: 1000,
      postRun: mixedFeelings,
    },
    {
      // A resolution without a cast invalidates prior color evidence. A late
      // target row for the same resolution must leave a fresh gain intact.
      id: "mixed-feelings-resolution",
      eventKind: "ActionExecution",
      match: { abilityId: "6738", source: face },
      updateState: ({ nowMs, state }) => ({
        ...state,
        firstMixUntilMs: 0,
        color: nowMs <= state.pendingMixUntilMs ? state.color : null,
        pendingMixUntilMs: 0,
      }),
    },
    onCast("circular-saw", { abilityId: "6745", source: frameworker }, responses.aoe()),
    onCast("steel-beam", { abilityId: "6744", source: frameworker }, responses.tankBuster()),
    onCast("violent-discharge", { abilityId: "6752", source: bigCheese }, responses.aoe()),
    onCast("disassembler-right", { abilityId: "674F", source: bigCheese }, responses.goRight()),
    onCast("disassembler-left", { abilityId: "6750", source: bigCheese }, responses.goLeft()),
    onCast("piercing-missile", { abilityId: "6751", source: bigCheese }, responses.tankBuster()),
    {
      id: "leveling-missile",
      eventKind: "StartsUsing",
      match: { abilityId: "6755", source: bigCheese },
      condition: isYou,
      response: responses.spread(),
    },
    onCast("electric-arc", { abilityId: "6753", source: bigCheese }, responses.stack()),
  ],
} satisfies EncounterDefinition<State>);
