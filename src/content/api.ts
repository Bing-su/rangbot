// Keep author-facing imports stable while implementations remain in focused modules.
export type {
  EncounterDefinition,
  EncounterTriggers,
  ResponseDefinition,
  RuleContext,
} from "./authoring";
export { hasJobLabel } from "./authoring";
export { callout, isYou, responses } from "./global/responses";
export {
  bearingRadians,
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
export { createContentOptionsReader } from "$src/settings/content-options";
export type { ContentSettingsDefinition } from "$src/settings/content-options";
