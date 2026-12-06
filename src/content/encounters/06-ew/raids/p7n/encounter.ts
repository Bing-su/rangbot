import {
  type EncounterDefinition,
  beforeCastEnds,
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

const source = "Agdistis";

export const encounter = defineEncounter({
  id: "ew-raid-p7n",
  zoneId: "43D",
  initialState: (): TankCleaveState => ({ tankCleave: null }),
  triggers: [
    {
      id: "burst-towers",
      on: { kind: "timelineCue", eventId: "fight/forbidden-fruit/burst", beforeMs: 4000 },
      alert: callout("getTowers"),
    },
    {
      id: "bough-out",
      eventKind: "StartsUsing",
      match: { abilityId: "77F9", source },
      alert: callout("global.getOut"),
    },
    {
      id: "bough-in",
      eventKind: "StartsUsing",
      match: { abilityId: "77FE", source },
      alert: callout("global.getIn"),
    },
    onCast("bough-left", { abilityId: "77FC", source }, responses.goLeft()),
    onCast("bough-right", { abilityId: "77FB", source }, responses.goRight()),
    {
      id: "hemitheos-holy-spread",
      eventKind: "headMarker",
      match: { markerId: "0137" },
      condition: isYou,
      response: responses.spread(),
    },
    {
      id: "hemitheos-glare",
      eventKind: "StartsUsing",
      match: { abilityId: "79FA", source },
      suppressMs: 5000,
      alert: callout("moveCenterWhenSafe", { severity: "info" }),
    },
    {
      id: "immortals-obol",
      eventKind: "StartsUsing",
      match: { abilityId: "77F5", source },
      alert: callout("edgeInCircle"),
    },
    ...tankCleaveMarkers("aero", "016C"),
    {
      id: "spark-of-life",
      eventKind: "StartsUsing",
      match: { abilityId: "780B", source },
      alert: callout("global.bleedAoe", { severity: "info" }),
    },
    {
      id: "static-moon",
      eventKind: "StartsUsing",
      match: { abilityId: "7802", source: "Immature Io" },
      suppressMs: 5000,
      alert: callout("avoidBehemoths"),
    },
    {
      id: "stymphalian-strike",
      eventKind: "StartsUsing",
      match: { abilityId: "7803", source: "Immature Stymphalide" },
      suppressMs: 5000,
      alert: callout("avoidLineDashes", { severity: "info" }),
    },
    {
      id: "blades-of-attis",
      eventKind: "StartsUsing",
      match: { abilityId: "7805", source },
      suppressMs: 5000,
      alert: callout("avoidExaflares", { severity: "info" }),
    },
    {
      id: "hemitheos-aero-iv",
      eventKind: "StartsUsing",
      match: { abilityId: "7840", source },
      delayMs: beforeCastEnds(6000),
      response: responses.knockback({ severity: "info" }),
    },
  ],
} satisfies EncounterDefinition<TankCleaveState>);
