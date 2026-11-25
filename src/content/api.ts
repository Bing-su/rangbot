// Keep author-facing imports stable while implementations remain in focused modules.
export type {
  EncounterDefinition,
  EncounterHandler,
  EncounterTrigger,
  EncounterTriggers,
  ResponseDefinition,
  RuleContext,
  SharedState,
} from "./authoring";
export { hasJobLabel, onCast } from "./authoring";
export { defineEncounter } from "./compile-encounter";
export { diagram } from "./instructions";
export { callout, isYou, responses } from "./global/responses";
export { canCleanse, canInterrupt, canStun } from "./global/job-capabilities";
export { beforeCastEnds, beforeEffectExpires } from "./global/timing";
export {
  bearingRadians,
  cardinals,
  intercardinals,
  isCardinal,
  direction4,
  direction8,
  direction16,
  directions8,
  directions16,
  headingBearingRadians,
  directionMessageKey,
  distance2d,
  rotate8,
  rotate16,
} from "./geometry";
export type { Direction8, Direction16, Point2, RelativeDirection, Side } from "./geometry";
export { memoryNpcId, memoryNumber, memoryPosition, readMemoryField } from "./memory";
export { produce } from "immer";
export {
  inspectPositionEvidence,
  missingPositionRequest,
  positionEvidence,
} from "$src/engine/world/position-evidence";
export type { ActorReference } from "$src/engine/world/actor-view";
export type { ContentOptionValues, ContentSettingsDefinition } from "$src/settings/content-options";
