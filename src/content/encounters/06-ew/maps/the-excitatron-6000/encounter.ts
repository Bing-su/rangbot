import {
  type EncounterDefinition,
  type EncounterHandler,
  type EncounterTrigger,
  type SharedState,
  beforeCastEnds,
  callout,
  defineEncounter,
  isYou,
  onCast,
  responses,
} from "$src/content/api";
import { z } from "zod";

const face = "Lucky Face";
const sphinx = "Lucky Sphinx";
const frostWarningLeadMs = 2000;
const freezingUpDurationMs = 3000;
const frostCastTask = "cast-warning";
// Trigger IDs already use their canonical spelling. Reject IDs outside the 32-bit actor range.
const frostCasterId = z.string().length(8);
const rareSpawns = [
  { id: "rainbow-golem", npcNameId: "10834" },
  { id: "golden-supporter", npcNameId: "10833" },
].map(({ id, npcNameId }): EncounterTrigger => ({
  id,
  eventKind: "AddedCombatant",
  scope: "territory",
  match: { npcNameId },
  suppressMs: 1000,
  alert: callout("rareSpawn", { severity: "info" }),
  resolve: ({ event }) => ({ name: event.name }),
}));

export const encounter = defineEncounter({
  id: "ew-map-the-excitatron-6000",
  zoneId: "3E8",
  resetOn: [
    { combatTransition: "changed" },
    { eventKind: "ActorControl", match: { command: ["4000000F", "40000010"] } },
  ],
  triggers: [
    ...rareSpawns,
    {
      id: "exciting-mandragoras",
      eventKind: "AddedCombatant",
      scope: "territory",
      match: { npcNameId: ["10835", "10836", "10837", "10838", "10839"] },
      suppressMs: 1000,
      alert: callout("mandragorasSpawn", { severity: "info" }),
    },
    // The reversed casts use distinct IDs even when the Revolutionary gain is missing.
    onCast("face-left-safe", { abilityId: ["6D57", "6D59"], source: face }, responses.goLeft()),
    onCast("face-right-safe", { abilityId: ["6D55", "6D5B"], source: face }, responses.goRight()),
    onCast("face-in", { abilityId: ["6D5F", "6DBA"], source: face }, callout("global.getIn")),
    onCast("face-out", { abilityId: ["6D5D", "6DBB"], source: face }, callout("global.getOut")),
    onCast("heart-on-fire-iv", { abilityId: "6D4D", source: face }, responses.tankBuster()),
    {
      id: "heart-on-fire-iii",
      eventKind: "StartsUsing",
      match: { abilityId: "6D62", source: face },
      condition: isYou,
      response: responses.spread(),
    },
    onCast("tempers-flare", { abilityId: "6D4E", source: face }, responses.aoe()),
    onCast("icewind-twister", { abilityId: "6D69", source: sphinx }, callout("global.getIn")),
    {
      id: "riddle-of-frost",
      eventGroup: "frost",
      match: { source: sphinx },
      events: {
        StartsUsing: {
          match: { abilityId: "6D65" },
          instance: ({ sourceId }) => frostCasterId.parse(sourceId),
          capture: ({ event, nowMs }) => ({
            // The Frost cast applies Freezing Up for three seconds at completion.
            freezingUpEndsMs: nowMs + event.castTimeMs + freezingUpDurationMs,
          }),
          delayMs: beforeCastEnds(frostWarningLeadMs),
          task: { key: () => frostCastTask },
          alert: callout("moveAround", { durationMs: frostWarningLeadMs + freezingUpDurationMs }),
          postRun: ({ capture }) => ({ localState: { warnedUntilMs: capture.freezingUpEndsMs } }),
        } satisfies EncounterHandler<SharedState, "StartsUsing", { freezingUpEndsMs: number }>,
        GainsEffect: {
          match: { effectId: "9EC" },
          instance: ({ sourceId }) => frostCasterId.parse(sourceId),
          condition: (context) => context.event.durationMs > 0 && isYou(context),
          guard: ({ localState, nowMs }) => nowMs >= Number(localState.warnedUntilMs ?? 0),
          postRun: ({ event, nowMs }) => ({
            alerts: [callout("moveAround", { durationMs: event.durationMs })],
            localState: { warnedUntilMs: nowMs + event.durationMs },
            cancelTasks: [frostCastTask],
          }),
        },
      },
    },
    onCast("icebomb-burst", { abilityId: "6D67", source: sphinx }, callout("global.getOut")),
  ],
} satisfies EncounterDefinition<SharedState, { frost: "StartsUsing" | "GainsEffect" }>);
