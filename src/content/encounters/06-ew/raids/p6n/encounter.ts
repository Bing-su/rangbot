import {
  type EncounterDefinition,
  beforeEffectExpires,
  callout,
  defineEncounter,
  isYou,
  onCast,
  responses,
} from "$src/content/api";
import {
  type TankCleaveState,
  tankCleaveMarkers,
} from "$src/content/encounters/06-ew/raids/tank-cleave-markers";

const source = "Hegemone";

export const encounter = defineEncounter({
  id: "ew-raid-p6n",
  zoneId: "43B",
  initialState: (): TankCleaveState => ({ tankCleave: null }),
  triggers: [
    onCast("hemitheos-dark", { abilityId: "784E", source }, responses.aoe()),
    {
      id: "choros-ixou-sides",
      eventKind: "StartsUsing",
      match: { abilityId: "7858", source },
      alert: callout("goFrontBack"),
    },
    {
      id: "choros-ixou-front-back",
      eventKind: "StartsUsing",
      match: { abilityId: "7857", source },
      alert: callout("global.sides"),
    },
    ...tankCleaveMarkers("synergy", "0157"),
    {
      id: "glossomorph-duration",
      eventKind: "GainsEffect",
      match: { effectId: "CF2" },
      condition: isYou,
      postRun: ({ event }) => ({
        alerts: [
          callout(event.durationMs > 15000 ? "longParasite" : "shortParasite", {
            severity: "info",
          }),
        ],
      }),
    },
    {
      id: "glossomorph-direction",
      eventKind: "GainsEffect",
      match: { effectId: "CF2" },
      condition: isYou,
      delayMs: beforeEffectExpires(6000),
      alert: callout("faceOutside"),
    },
    {
      id: "strophe-ixou",
      eventKind: "headMarker",
      match: { markerId: ["00A7", "00A8"] },
      postRun: ({ event }) => ({
        alerts: [
          callout(event.markerId === "00A7" ? "rotateLeft" : "rotateRight", { severity: "info" }),
        ],
      }),
    },
    {
      id: "dark-ashes",
      eventKind: "headMarker",
      match: { markerId: "0065" },
      condition: isYou,
      response: responses.spread(),
    },
    {
      id: "aetherial-exchange",
      eventKind: "ActionEffect",
      match: { abilityId: "784D", source, targetIndex: 0 },
      alert: callout("oppositeTetheredSafespot"),
    },
  ],
} satisfies EncounterDefinition<TankCleaveState>);
