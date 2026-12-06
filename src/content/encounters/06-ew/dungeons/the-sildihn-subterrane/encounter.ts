import {
  type EncounterDefinition,
  callout,
  defineEncounter,
  onCast,
  responses,
} from "$src/content/api";

import { type State, geryonTriggers, initialState } from "./geryon";

const silkie = "Silkie";
const gladiator = "Gladiator of Sil'dih";
const shadowcaster = "Shadowcaster Zeless Gah";
const thorne = "Thorne Knight";

const definition = {
  id: "ew-dungeon-the-sildihn-subterrane",
  zoneId: "42D",
  initialState,
  triggers: [
    {
      id: "geryon-intake-cue",
      on: {
        kind: "timelineCue",
        beforeMs: 5000,
        eventId: [
          "geryon-middle/opening/route/intake/intake-32762",
          "geryon-middle/opening/route/intake/intake-33906",
          "geryon-middle/opening/route/intake/intake-35263",
          "geryon-middle/fallback-intake/intake-33906",
          "geryon-middle/fallback-intake/intake-35263",
          "geryon-middle/repeat-intake/intake-33906",
        ],
      },
      alert: callout("knockbackOntoBlue"),
    },
    ...geryonTriggers,
    onCast("total-wash", { abilityId: "772C", source: silkie }, responses.aoe()),
    onCast("squeaky-right", { abilityId: "772D", source: silkie }, callout("backLeft")),
    onCast("squeaky-left", { abilityId: "772E", source: silkie }, callout("backRight")),
    onCast("carpet-buster", { abilityId: "772B", source: silkie }, responses.tankBuster()),
    onCast("dust-bluster", { abilityId: "7744", source: silkie }, responses.knockback()),
    {
      id: "wash-out",
      eventKind: "StartsUsing",
      match: { abilityId: "7745", source: silkie },
      delayMs: 3000,
      response: responses.knockback(),
    },
    onCast("chilling-duster", { abilityId: "7738", source: silkie }, callout("dusterIntercards")),
    onCast(
      "chilling-duster-slippery",
      { abilityId: "773B", source: silkie },
      callout("followIntercards"),
    ),
    onCast(
      "chilling-duster-puffs",
      { abilityId: "773F", source: silkie },
      callout("avoidSilkieCrosses"),
    ),
    onCast("bracing-duster", { abilityId: "7739", source: silkie }, callout("global.getUnder")),
    // During the bridge casts the game can report the prior actor name.
    onCast("bracing-duster-slippery", { abilityId: "773C" }, callout("followUnder")),
    onCast("flash-of-steel", { abilityId: "7656", source: gladiator }, responses.aoe()),
    onCast("sculptors-passion", { abilityId: "764A", source: gladiator }, responses.getBehind()),
    onCast("mighty-smite", { abilityId: "7657", source: gladiator }, responses.tankBuster()),
    {
      id: "shattering-steel",
      eventKind: "StartsUsing",
      match: { abilityId: "764B", source: gladiator },
      delayMs: 7000,
      alert: callout("bigWindCircle"),
    },
    onCast(
      "ring-of-might-inner",
      { abilityId: "763F", source: gladiator },
      callout("outsideInner"),
    ),
    onCast(
      "ring-of-might-middle",
      { abilityId: "7640", source: gladiator },
      callout("outsideMiddle"),
    ),
    onCast(
      "ring-of-might-outer",
      { abilityId: "7641", source: gladiator },
      callout("outsideOuter"),
    ),
    {
      id: "ring-of-might-followup",
      eventKind: "ActionEffect",
      match: { abilityId: ["763F", "7640", "7641"], source: gladiator },
      suppressMs: 1000,
      alert: callout("global.getIn", { severity: "info" }),
    },
    onCast("rush-of-might-close", { abilityId: "763A", source: gladiator }, callout("behindClose")),
    onCast(
      "rush-of-might-middle",
      { abilityId: "763B", source: gladiator },
      callout("behindMiddle"),
    ),
    onCast("rush-of-might-far", { abilityId: "763C", source: gladiator }, callout("behindFar")),
    {
      id: "rush-of-might-followup",
      eventKind: "ActionEffect",
      match: { abilityId: "763D", source: gladiator },
      suppressMs: 1000,
      alert: callout("moveThrough", { severity: "info" }),
    },
    onCast("show-of-strength", { abilityId: "74AE", source: shadowcaster }, responses.aoe()),
    onCast(
      "firesteel-fracture",
      { abilityId: "74AC", source: shadowcaster },
      responses.tankBuster(),
    ),
    {
      id: "infern-gale",
      eventKind: "ActionEffect",
      match: { abilityId: "74A2", source: shadowcaster },
      delayMs: 1400,
      suppressMs: 1000,
      response: responses.knockback(),
    },
    {
      id: "infern-well",
      eventKind: "ActionEffect",
      match: { abilityId: "74A7", source: shadowcaster },
      delayMs: 5000,
      suppressMs: 1000,
      alert: callout("drawIn"),
    },
    onCast("cogwheel", { abilityId: "70EB", source: thorne }, responses.aoe()),
    onCast("blistering-blow", { abilityId: "70EA", source: thorne }, responses.tankBuster()),
    onCast("fore-honor", { abilityId: "70EC", source: thorne }, responses.getBehind()),
    {
      id: "reversed-slashburn",
      eventKind: "headMarker",
      match: { markerId: "016B", target: thorne },
      alert: callout("reversedSlashburn"),
    },
  ],
} satisfies EncounterDefinition<State>;

export const encounter = defineEncounter(definition);
