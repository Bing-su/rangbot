import {
  type EncounterDefinition,
  beforeEffectExpires,
  callout,
  defineEncounter,
  isYou,
  onCast,
  responses,
} from "$src/content/api";

const source = "Zeromus";

export const encounter = defineEncounter({
  id: "ew-trial-zeromus",
  zoneId: "490",
  triggers: [
    {
      id: "abyssal-nox",
      eventKind: "ActionEffect",
      match: { abilityId: "8AF7", source },
      suppressMs: 5000,
      alert: callout("healToFull"),
    },
    {
      id: "abyssal-echoes",
      eventKind: "ActionEffect",
      match: { abilityId: "8AF9", source },
      suppressMs: 5000,
      alert: callout("avoidGlowingCircles", { severity: "info" }),
    },
    {
      id: "sable-thread",
      eventKind: "ActionEffect",
      match: { abilityId: "8AEF", source },
      condition: ({ event }) => event.target !== "",
      alert: callout("sableThread"),
      resolve: ({ event }) => ({ player: event.target }),
    },
    onCast(
      "visceral-whirl-ne",
      { abilityId: "8AFB" },
      callout("whirlingNE", { severity: "info", speechKey: "whirlingNESpeech" }),
    ),
    onCast(
      "visceral-whirl-nw",
      { abilityId: "8AFE", source },
      callout("whirlingNW", { severity: "info", speechKey: "whirlingNWSpeech" }),
    ),
    {
      id: "dark-matter",
      eventKind: "headMarker",
      match: { markerId: "016C" },
      response: responses.tankBuster(),
    },
    {
      id: "spread-markers",
      eventKind: "headMarker",
      match: { markerId: ["00C5", "0178"] },
      condition: isYou,
      response: responses.spread(),
    },
    onCast("fractured-eventide-ne", { abilityId: "8AF3", source }, callout("northeast")),
    onCast("fractured-eventide-nw", { abilityId: "8AF4", source }, callout("northwest")),
    onCast("flare", { abilityId: "8B12", source }, callout("tower")),
    {
      id: "flare-hit",
      eventKind: "ActionEffect",
      match: { abilityId: "8B12", source },
      suppressMs: 5000,
      alert: callout("global.getOut", { severity: "info" }),
    },
    onCast("big-bang-and-crunch", { abilityId: ["8B03", "8B04"], source }, responses.aoe()),
    {
      id: "acceleration-bomb",
      eventKind: "GainsEffect",
      match: { effectId: "A61" },
      condition: isYou,
      delayMs: beforeEffectExpires(3000),
      response: responses.stopEverything(),
    },
    {
      id: "the-dark-beckons",
      eventKind: "headMarker",
      match: { markerId: "0064" },
      response: responses.stack(),
    },
    onCast("nostalgia", { abilityId: "8B1A", source }, responses.bigAoe()),
    {
      id: "akh-rhai",
      eventKind: "headMarker",
      match: { markerId: "0017" },
      condition: isYou,
      alert: callout("akhRhai"),
    },
  ],
} satisfies EncounterDefinition);
