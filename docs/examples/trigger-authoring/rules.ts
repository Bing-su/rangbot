// Durations and lead times are authored milliseconds.
import { profile as sdk } from "./profile";
import type { Rule } from "./profile";

type State = ReturnType<typeof initialState>;
type SnapshotRule = Rule<"StartsUsing", State, { capture: { round: number } }>;
type PositionRule = Rule<
  "StartsUsing",
  State,
  {
    queries: { positions: "combatantsById" };
    requestCapture: { revision: number; targetIds: readonly string[] };
  }
>;

// Author triggers directly in the array; no per-trigger variables or registration list are needed.
const { text } = sdk,
  { initialState, rule } = sdk.mechanic(() => ({ count: 0, targets: [] as string[] })),
  encounter = {
    initialState,
    outputDefaults: { durationMs: 5000, speech: true },
    triggers: [
      rule({
        alert: text("raidwide"),
        id: "raidwide",
        on: { abilityId: ["BB14", "C24A"], kind: "StartsUsing" },
      }),
      rule({
        delayMs: ({ event }) => event.durationMs - 8750,
        id: "tether-reminder",
        on: { effectId: ["D71", "DAF"], kind: "GainsEffect" },
        preRun: ({ state }) => ({ state: { ...state, count: state.count + 1 } }),
        resolve: ({ event, state }) => ({
          ...text("personal", { action: event.targetId, order: state.count }),
          durationMs: event.durationMs,
        }),
      }),
      {
        delayMs: 500,
        guard: ({ capture, state }) => capture.round === state.count,
        id: "round-snapshot",
        on: { kind: "StartsUsing" },
        preRun: ({ state }) => ({ capture: { round: state.count } }),
        resolve: ({ capture, event }) =>
          text("personal", { action: event.targetId, order: capture.round }),
      } satisfies SnapshotRule,
      {
        id: "position-assignment",
        on: { abilityId: "A001", kind: "StartsUsing" },
        postRun: ({ outcome, state }) => {
          if (outcome.kind === "none") {
            return {};
          }
          return { state: { ...state, count: state.count + 1 } };
        },
        request: ({ event, state }) => ({
          capture: { revision: state.count, targetIds: [event.targetId] },
          queries: {
            positions: {
              query: { ids: [event.targetId], kind: "combatantsById" },
              timeoutMs: 1000,
            },
          },
        }),
        resolve: ({ requestCapture, results }) => {
          if (results.positions.kind !== "available") {
            return { kind: "unknown", reason: results.positions.reason };
          }
          const [first] = results.positions.value;
          if (
            first === undefined ||
            first.id !== requestCapture.targetIds[0] ||
            results.positions.value.length !== requestCapture.targetIds.length
          ) {
            return { kind: "unknown", reason: "Requested position coverage unavailable" };
          }
          return text("personal", { action: first.id, order: requestCapture.revision });
        },
      } satisfies PositionRule,
      rule({
        id: "effect-change",
        on: { effectId: ["D65", "DC6"], kind: ["GainsEffect", "LosesEffect"] },
        resolve: ({ event }) => {
          if (event.kind === "GainsEffect") {
            return { ...text("spread"), durationMs: event.durationMs };
          }
          return { kind: "none" };
        },
      }),
      rule({
        id: "several-families",
        on: [
          { effectId: "DC9", kind: "GainsEffect" },
          { abilityId: "7B6F", kind: "StartsUsing" },
        ],
        resolve: ({ event }) => {
          if (event.kind === "StartsUsing") {
            return text("personal", { action: event.abilityId, order: event.castTimeMs });
          }
          return text("personal", { action: event.effectId, order: event.durationMs });
        },
      }),
      rule({
        alert: text("helloWorld"),
        beforeMs: 3000,
        id: "timeline",
        on: { eventId: ["latent1", "latent4"], kind: "timelineCue", visible: [false, true] },
      }),
    ] as const,
  };

export { encounter };
