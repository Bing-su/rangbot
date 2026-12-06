import { callout, defineEncounter, isYou, onCast, responses } from "$src/content/api";

const dreamer = "Evil Dreamer";
const beatrice = "Beatrice";
const scarmiglione = "Scarmiglione";

export const encounter = defineEncounter({
  id: "ew-dungeon-the-fell-court-of-troia",
  zoneId: "42E",
  triggers: [
    {
      id: "dark-vision",
      eventKind: "StartsUsing",
      match: { abilityId: ["73B8", "73BB"], source: dreamer },
      suppressMs: 5000,
      alert: callout("avoidEyeLasers", { severity: "info" }),
    },
    {
      id: "dreamer-void-gravity",
      eventKind: "StartsUsing",
      match: { abilityId: "73BA", source: dreamer },
      condition: isYou,
      response: responses.spread(),
    },
    {
      id: "unite-mare",
      eventKind: "StartsUsing",
      match: { abilityId: "73BC", source: dreamer },
      suppressMs: 5000,
      alert: callout("killOneEye", { severity: "info" }),
    },
    onCast(
      "death-foreseen",
      { abilityId: "747D", source: beatrice },
      responses.lookAwayFromSource(),
    ),
    {
      id: "death-foreseen-rings",
      eventKind: "StartsUsing",
      match: { abilityId: "7484", source: beatrice },
      suppressMs: 10000,
      alert: callout("lookAwayFromRings"),
    },
    onCast(
      "beatific-scorn",
      { abilityId: "7475", source: beatrice },
      callout("avoidExplodingLines", { severity: "info" }),
    ),
    onCast("hush", { abilityId: "7480", source: beatrice }, responses.tankBuster()),
    {
      id: "void-nail",
      eventKind: "StartsUsing",
      match: { abilityId: "747F", source: beatrice },
      condition: isYou,
      response: responses.spread(),
    },
    onCast("eye-of-troia", { abilityId: "747A", source: beatrice }, responses.aoe()),
    onCast("antipressure", { abilityId: "79E8", source: beatrice }, responses.stack()),
    onCast(
      "cursed-echo",
      { abilityId: "7631", source: scarmiglione },
      callout("global.bleedAoe", { severity: "info" }),
    ),
    {
      id: "rotten-rampage",
      eventKind: "StartsUsing",
      match: { abilityId: "7619", source: scarmiglione },
      condition: isYou,
      response: responses.spread(),
    },
    onCast(
      "vacuum-wave",
      { abilityId: "761C", source: scarmiglione },
      callout("knockbackIntoWall"),
    ),
    onCast(
      "blighted-bladework",
      { abilityId: "7633", source: scarmiglione },
      callout("global.getBehindAndOut"),
    ),
    onCast("blighted-sweep", { abilityId: "7635", source: scarmiglione }, responses.getBehind()),
    onCast("void-vortex", { abilityId: ["7623", "762E"], source: scarmiglione }, responses.stack()),
    {
      id: "scarmiglione-void-gravity",
      eventKind: "StartsUsing",
      match: { abilityId: "7622", source: scarmiglione },
      condition: isYou,
      response: responses.spread(),
    },
    onCast("firedamp", { abilityId: "7637", source: scarmiglione }, responses.tankCleave()),
  ],
});
