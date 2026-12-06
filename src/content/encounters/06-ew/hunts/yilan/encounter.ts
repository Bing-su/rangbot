import {
  type EncounterDefinition,
  type EncounterTrigger,
  beforeEffectExpires,
  callout,
  castsFrom,
  defineEncounter,
  isYou,
  responses,
} from "$src/content/api";
import { inCombat } from "$src/content/encounters/06-ew/hunts/observed-combat";
import { forcedMarchEffectIds } from "$src/resources/ffxiv/forced-march";

const source = "Yilan";
const cast = castsFrom(source, { condition: inCombat });
const marchCues = [
  {
    id: "forward-march",
    effectId: forcedMarchEffectIds.forward,
    message: "forwardMarch",
    leadMs: 4000,
  },
  {
    id: "about-face",
    effectId: forcedMarchEffectIds.backward,
    message: "backwardMarch",
    leadMs: 4000,
  },
  { id: "left-face", effectId: forcedMarchEffectIds.left, message: "leftMarch" },
  { id: "right-face", effectId: forcedMarchEffectIds.right, message: "rightMarch" },
] as const;

export const encounter = defineEncounter({
  id: "ew-hunt-yilan",
  zoneId: "3BD",
  rootActor: (event) =>
    event.kind === "StartsUsing" || event.kind === "GainsEffect" ? event.sourceId : undefined,
  triggers: [
    ...marchCues.map((cue): EncounterTrigger => ({
      id: cue.id,
      eventKind: "GainsEffect",
      match: { effectId: cue.effectId, source },
      condition: isYou,
      delayMs: "leadMs" in cue ? beforeEffectExpires(cue.leadMs) : 0,
      alert: callout(cue.message),
    })),
    cast("brackish-rain", "6A62", responses.getBehind()),
    cast("mini-light", "6A5F", callout("global.getOut")),
  ],
} satisfies EncounterDefinition);
