import type { EncounterTriggers } from "$src/content/authoring";
import { callout, isYou, responses } from "$src/content/global/responses";

import type { State } from "./state";
const directions = ["N", "NE", "E", "SE", "S", "SW", "W", "NW"];
export const fafnirTriggers = [
  {
    id: "fafnir-dark-matter-blast",
    eventKind: "StartsUsing",
    match: { source: "Fafnir The Forgotten", abilityId: "9F96" },
    response: responses.aoe({ durationMs: 3000 }),
  },
  {
    id: "fafnir-spike-flail",
    eventKind: "StartsUsing",
    match: { source: "Fafnir The Forgotten", abilityId: "A09A" },
    alert: callout("common.goFront", { severity: "alert", durationMs: 7000 }),
  },
  {
    id: "fafnir-dragon-breath-call",
    eventKind: "StartsUsing",
    match: { source: "Fafnir The Forgotten", abilityId: "9F6E" },
    alert: callout("common.getUnder", { severity: "info", durationMs: 7000 }),
  },
  {
    id: "fafnir-dragon-breath-store",
    eventKind: "ActionEffect",
    match: { source: "Fafnir The Forgotten", abilityId: "9F6E" },
    postRun: ({ state, event }) => {
      // StartsUsing can retain an old heading; use the snapshot from the action itself.
      const heading = event.sourceSnapshot.heading;
      if (heading === "") {
        return {
          state: { ...state, dragonBreathDirection: null },
          diagnostic: "insufficientEvidence",
        };
      }
      const index = ((Math.round(4 - (4 * heading) / Math.PI) % 8) + 8) % 8;
      return { state: { ...state, dragonBreathDirection: directions[index] ?? null } };
    },
  },
  {
    id: "fafnir-touchdown",
    eventKind: "StartsUsing",
    match: { source: "Fafnir The Forgotten", abilityId: "A09C" },
    postRun: ({ state }) => {
      return {
        alerts: [
          state.dragonBreathDirection === null
            ? callout("fafnir-touchdown.getOut", { severity: "alert", durationMs: 7000 })
            : callout("fafnir-touchdown.outAtDirection", {
                severity: "alert",
                durationMs: 7000,
                values: { safeDir: state.dragonBreathDirection },
              }),
        ],
      };
    },
  },
  {
    id: "fafnir-baleful-breath",
    eventKind: "StartsUsing",
    match: { source: "Fafnir The Forgotten", abilityId: "9BF2" },
    alert: callout("common.stackMarker", { severity: "alert", durationMs: 7000 }),
  },
  {
    id: "fafnir-sharp-spike-collect",
    eventKind: "headMarker",
    match: { markerId: "0156" },
    updateState: ({ state, event }) => ({
      ...state,
      spikeTargets: [...state.spikeTargets, event.targetId],
    }),
  },
  {
    id: "fafnir-sharp-spike-call",
    eventKind: "StartsUsing",
    match: { source: "Fafnir The Forgotten", abilityId: "9F97" },
    delayMs: 500,
    postRun: ({ state, world }) => ({
      alerts: [
        state.spikeTargets.some((id) => world.player.matches(id))
          ? callout("fafnir-sharp-spike-call.cleaveOnYou", { severity: "alert", durationMs: 6500 })
          : callout("fafnir-sharp-spike-call.avoidCleave", { severity: "alert", durationMs: 6500 }),
      ],
      state: { ...state, spikeTargets: [], dragonBreathDirection: null },
    }),
  },
  {
    id: "fafnir-horrid-roar-spread",
    eventKind: "headMarker",
    match: { markerId: "01F3" },
    condition: isYou,
    response: responses.spread({ durationMs: 3000 }),
  },
  {
    id: "fafnir-absolute-terror",
    eventKind: "StartsUsing",
    match: { source: "Fafnir The Forgotten", abilityId: "9F8D" },
    alert: callout("common.sides", { severity: "alert", durationMs: 5000 }),
  },
  {
    id: "fafnir-winged-terror",
    eventKind: "StartsUsing",
    match: { source: "Fafnir The Forgotten", abilityId: "9F8F" },
    alert: callout("common.middle", { severity: "alert", durationMs: 5000 }),
  },
  {
    id: "fafnir-hurricane-wing-raidwide",
    eventKind: "StartsUsing",
    match: { source: "Fafnir The Forgotten", abilityId: "9F71" },
    alert: callout("fafnir-hurricane-wing-raidwide.outerFirst", {
      severity: "info",
      durationMs: 7000,
    }),
  },
  {
    id: "fafnir-hurricane-wing-outer-ring",
    eventKind: "StartsUsing",
    match: { source: "Fafnir The Forgotten", abilityId: "9F78" },
    alert: callout("fafnir-hurricane-wing-outer-ring.outerFirst", {
      severity: "info",
      durationMs: 5000,
    }),
  },
  {
    id: "fafnir-hurricane-wing-inner-ring",
    eventKind: "StartsUsing",
    match: { source: "Fafnir The Forgotten", abilityId: "9F7D" },
    alert: callout("fafnir-hurricane-wing-inner-ring.outerFirst", {
      severity: "info",
      durationMs: 5000,
    }),
  },
  {
    id: "sprinkler-mysterious-light",
    eventKind: "StartsUsing",
    match: { source: "Sprinkler", abilityId: "A2C3" },
    suppressMs: 1000,
    condition: ({ world, event }) => !world.player.matches(event.sourceId),
    alert: callout("common.lookAwayFromTarget", { severity: "alert", durationMs: 3000 }),
    resolve: ({ event }) => ({ name: event.source }),
  },
  {
    id: "despot-scrapline-storm",
    eventKind: "StartsUsing",
    match: { source: "Despot", abilityId: "9ECA" },
    alert: callout("common.outThenIn", { severity: "info", durationMs: 3000 }),
  },
  {
    id: "despot-panzerfaust",
    eventKind: "StartsUsing",
    match: { source: "Despot", abilityId: "A2E2" },
    condition: ({ world }) => world.player.hasCapability("silence"),
    alert: callout("common.interruptTarget", { severity: "alert", durationMs: 3000 }),
    resolve: ({ event }) => ({ name: event.source }),
  },
] satisfies EncounterTriggers<State>;
