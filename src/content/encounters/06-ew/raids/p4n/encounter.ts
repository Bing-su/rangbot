import {
  type EncounterDefinition,
  callout,
  defineEncounter,
  onCast,
  responses,
} from "$src/content/api";

const source = "Hesperos";
const shifts = [
  { side: "north", cleave: "6A4A", knockback: "6DAE" },
  { side: "east", cleave: "6A4C", knockback: "6DB0" },
  { side: "south", cleave: "6A4B", knockback: "6DAF" },
  { side: "west", cleave: "6A4D", knockback: "6DB1" },
];

export const encounter = defineEncounter({
  id: "ew-raid-p4n",
  zoneId: "3F0",
  triggers: [
    onCast(
      "elegant-evisceration",
      { abilityId: "6A50", source },
      responses.tankCleave({ severity: "alert" }),
    ),
    {
      id: "levinstrike-pinax",
      eventKind: "StartsUsing",
      match: { abilityId: "6A3F", source },
      alert: callout("goToCorner"),
    },
    {
      id: "well-pinax",
      eventKind: "StartsUsing",
      match: { abilityId: "6A3E", source },
      delayMs: 4000,
      alert: callout("middleKnockback"),
    },
    onCast("acid-pinax", { abilityId: "6A3C", source }, responses.spread()),
    {
      id: "lava-pinax",
      eventKind: "StartsUsing",
      match: { abilityId: "6A3D", source },
      alert: callout("global.stackMarker"),
    },
    onCast("raidwide", { abilityId: ["6A51", "6A40"], source }, responses.aoe()),
    {
      id: "hell-skewer",
      eventKind: "StartsUsing",
      match: { abilityId: "6A4F", source },
      alert: callout("global.awayFromFront"),
    },
    {
      id: "belone-coils",
      eventKind: "StartsUsing",
      match: { abilityId: "69DD", source },
      delayMs: 2000,
      alert: callout("otherRoleTower", { severity: "info" }),
    },
    ...shifts.flatMap(
      ({ side, cleave, knockback }) =>
        [
          {
            id: `${side}-shift-cleave`,
            eventKind: "StartsUsing",
            match: { abilityId: cleave, source },
            alert: callout(`shiftCleave.${side}`),
          },
          {
            id: `${side}-shift-knockback`,
            eventKind: "StartsUsing",
            match: { abilityId: knockback, source },
            delayMs: 2000,
            alert: callout(`shiftKnockback.${side}`),
          },
        ] as const,
    ),
    {
      id: "belone-bursts",
      eventKind: "StartsUsing",
      match: { abilityId: "69D9", source },
      alert: callout("otherRoleOrbs", { severity: "info" }),
    },
  ],
} satisfies EncounterDefinition);
