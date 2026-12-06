import {
  type EncounterDefinition,
  type RuleContext,
  callout,
  defineEncounter,
  direction4,
  hasCoordinate,
  headingBearingRadians,
  isYou,
  onCast,
  responses,
} from "$src/content/api";

type AshenEye =
  | { stage: "idle" }
  | { stage: "first"; flightAtMs: number }
  | { stage: "second"; flightAtMs: number; firstBearing: number | null };
type State = { eye: AshenEye };
const source = "Phoinix";

// Midpoints between the opening and repeat impact slots after Fledgling Flight.
// The first two land at 13.9–14.2s and 15.8–16.1s. The third lands at 17.8–18.1s.
const secondEyeImpactWindowMs = 15000;
const thirdEyeImpactWindowMs = 16950;

function ashenEye({ event, nowMs, state }: RuleContext<"StartsUsing", State>) {
  const { eye } = state;
  if (eye.stage === "idle") {
    return {};
  }
  const impactAfterFlightMs = nowMs - eye.flightAtMs + event.castTimeMs;
  const slotEndsAtMs = eye.stage === "first" ? secondEyeImpactWindowMs : thirdEyeImpactWindowMs;
  const done: State = { eye: { stage: "idle" } };
  if (impactAfterFlightMs >= slotEndsAtMs) {
    return { state: done, diagnostic: "insufficientEvidence" as const };
  }
  if (eye.stage === "second" && impactAfterFlightMs < secondEyeImpactWindowMs) {
    return {};
  }
  const heading = event.heading;
  const bearing = hasCoordinate(heading) ? headingBearingRadians(heading) : null;
  if (eye.stage === "first") {
    return {
      state: { eye: { stage: "second", flightAtMs: eye.flightAtMs, firstBearing: bearing } },
    } as const;
  }
  if (bearing === null || eye.firstBearing === null) {
    return { state: done, diagnostic: "insufficientEvidence" as const };
  }
  return {
    state: done,
    alerts: [
      callout("ashenEye", {
        values: { first: direction4(bearing + Math.PI), second: direction4(eye.firstBearing) },
      }),
    ],
  };
}

export const encounter = defineEncounter({
  id: "ew-raid-p3n",
  zoneId: "3EE",
  initialState: (): State => ({ eye: { stage: "idle" } }),
  triggers: [
    {
      id: "rotating-fireplume",
      eventKind: "StartsUsing",
      match: { abilityId: "6698", source },
      alert: callout("startMiddle", { severity: "info" }),
    },
    {
      id: "central-fireplume",
      eventKind: "StartsUsing",
      match: { abilityId: "6696", source },
      alert: callout("outOfMiddle", { severity: "info", durationMs: 8000 }),
    },
    onCast("raidwide", { abilityId: ["66B8", "66A9"], source }, responses.aoe()),
    {
      id: "heat-of-condemnation",
      eventKind: "StartsUsing",
      match: { abilityId: "66B2", source },
      suppressMs: 1000,
      response: responses.tankCleave({ severity: "alert" }),
    },
    {
      id: "darkened-fire",
      eventKind: "headMarker",
      match: { markerId: ["010C", "010D", "010E", "010F"] },
      condition: isYou,
      alert: callout("standOnDarkenedFire"),
    },
    onCast("right-cinderwing", { abilityId: "66B4", source }, responses.goLeft()),
    onCast("left-cinderwing", { abilityId: "66B5", source }, responses.goRight()),
    {
      id: "trail-of-condemnation",
      eventKind: "StartsUsing",
      match: { abilityId: "66AD", source },
      alert: callout("avoidCharge"),
    },
    {
      id: "sunbird-spawn",
      eventKind: "AddedCombatant",
      match: { name: "Sunbird" },
      suppressMs: 1000,
      postRun: ({ world: { player } }) => {
        const pullsAdds = player.isRole("tank") || player.isJob("BLU");
        return { alerts: [callout(pullsAdds ? "separateSunbirds" : "global.killAdds")] };
      },
    },
    {
      id: "fledgling-flight",
      eventKind: "ActionEffect",
      match: { abilityId: "66AA", source, targetIndex: 0 },
      // The same Ashen Eye cast appears four times. This marks the start of the group.
      updateState: ({ nowMs }) => ({ eye: { stage: "first", flightAtMs: nowMs } }),
    },
    {
      id: "ashen-eye",
      eventKind: "StartsUsing",
      match: { abilityId: "66AB", source: "Sparkfledged" },
      postRun: ashenEye,
    },
    {
      id: "devouring-brand",
      eventKind: "StartsUsing",
      match: { abilityId: "669E", source },
      alert: callout("splitIntercardinals"),
    },
    {
      id: "spread-marker",
      eventKind: "headMarker",
      match: { markerId: "008B" },
      condition: isYou,
      response: responses.spread({ severity: "info" }),
    },
  ],
} satisfies EncounterDefinition<State>);
