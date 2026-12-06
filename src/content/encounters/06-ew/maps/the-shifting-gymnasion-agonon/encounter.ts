import {
  type EncounterDefinition,
  type EncounterTrigger,
  callout,
  defineEncounter,
  isYou,
  onCast,
  responses,
} from "$src/content/api";
import { forcedMarchEffectIds } from "$src/resources/ffxiv/forced-march";

const leon = "Gymnasiou Leon";
const satyros = "Gymnasiou Satyros";
const triton = "Gymnasiou Triton";
const tigris = "Gymnasiou Tigris";
const pithekos = "Gymnasiou Pithekos";
const megakantha = "Gymnasiou Megakantha";
const acheloios = "Gymnasiou Acheloios";
const meganereis = "Gymnasiou Meganereis";
const sphinx = "Gymnasiou Sphinx";
const styphnolobion = "Gymnasiou Styphnolobion";
const lyssa = "Lyssa Chrysine";
const lampas = "Lampas Chrysine";
const mandragoras = "Gymnasiou Mandragoras";
const narkissos = "Narkissos";

const brainstorm = [
  ["forward", "marchForward"],
  ["backward", "marchBackward"],
  ["left", "marchLeft"],
  ["right", "marchRight"],
] as const;

const brainstormTriggers = brainstorm.map(([direction, message]): EncounterTrigger => ({
  id: `brainstorm-${direction}`,
  eventKind: "GainsEffect",
  match: { effectId: forcedMarchEffectIds[direction], source: narkissos },
  condition: isYou,
  alert: callout(message, { severity: "info" }),
}));

export const encounter = defineEncounter({
  id: "ew-map-the-shifting-gymnasion-agonon",
  zoneId: "463",
  triggers: [
    {
      // Lampas and Lyssa can spawn together. Keep one callout for the group.
      id: "lampas-or-lyssa",
      eventKind: "AddedCombatant",
      scope: "territory",
      match: { npcNameId: ["12034", "12035"] },
      suppressMs: 1000,
      alert: callout("rareSpawn", { severity: "info" }),
      resolve: ({ event }) => ({ name: event.name }),
    },
    {
      id: "gymnasiou-mandragorai",
      eventKind: "AddedCombatant",
      scope: "territory",
      match: { npcNameId: ["12036", "12037", "12038", "12039", "12040"] },
      suppressMs: 1000,
      alert: callout("mandragorasSpawn", { severity: "info" }),
    },
    onCast("inferno-blast", { abilityId: "7DCC", source: leon }, callout("global.awayFromFront")),
    onCast("flare-star", { abilityId: "8030", source: leon }, responses.aoe()),
    onCast(
      "roar",
      { abilityId: "7DC9", source: leon },
      callout("global.getOut", { severity: "info" }),
    ),
    onCast("pounce", { abilityId: "7DC8", source: leon }, responses.tankBuster()),
    {
      id: "storm-wing",
      eventKind: "StartsUsing",
      match: { abilityId: ["7DDB", "7DDD"], source: satyros },
      suppressMs: 1000,
      alert: callout("avoidGreenNails"),
    },
    onCast("dread-dive", { abilityId: "7DDA", source: satyros }, responses.tankBuster()),
    {
      id: "wingblow",
      eventKind: "StartsUsing",
      match: { abilityId: ["7DE0", "7DE1"], source: satyros },
      suppressMs: 1000,
      alert: callout("global.getOut"),
    },
    onCast(
      "pelagic-cleaver",
      { abilityId: "7DE6", source: triton },
      callout("global.awayFromFront"),
    ),
    onCast("aquatic-lance", { abilityId: "7DE7", source: triton }, callout("global.getOut")),
    onCast("protolithic-puncture", { abilityId: "7DE4", source: triton }, responses.tankBuster()),
    onCast("absolute-zero", { abilityId: "7DD0", source: tigris }, callout("global.awayFromFront")),
    onCast("eyeshine", { abilityId: "7DCF", source: tigris }, callout("global.lookAway")),
    onCast("frumious-jaws", { abilityId: "7DCE", source: tigris }, responses.tankBuster()),
    {
      id: "thundercall",
      eventKind: "headMarker",
      match: { markerId: "006F" },
      condition: isYou,
      alert: callout("placeMarkerOnWall"),
    },
    onCast("spark", { abilityId: "7DD8", source: pithekos }, callout("global.getIn")),
    onCast("sweeping-gouge", { abilityId: "7DD3", source: pithekos }, responses.tankBuster()),
    onCast("vine-whip", { abilityId: "7DDE", source: megakantha }, responses.tankBuster()),
    onCast("odious-atmosphere", { abilityId: "7DF1", source: megakantha }, callout("stayBehind")),
    onCast(
      "sludge-bomb",
      { abilityId: "7DED", source: megakantha },
      responses.getBehind({ severity: "info" }),
    ),
    onCast("tail-swing", { abilityId: "7E17", source: acheloios }, callout("global.getOut")),
    onCast(
      "double-hammer",
      { abilityId: "7E19", source: acheloios },
      responses.leftThenRight({ speechKey: "global.leftThenRightSpeech" }),
    ),
    // The source confirms rotation but marks its fixed four-cleave sequence as uncertain.
    onCast(
      "quadruple-hammer",
      { abilityId: "7E18", source: acheloios },
      callout("dodgeRotatingCleaves"),
    ),
    onCast("deadly-hold", { abilityId: "7E13", source: acheloios }, responses.tankBuster()),
    {
      id: "wave-of-turmoil",
      eventKind: "StartsUsing",
      match: { abilityId: ["7E01", "7E02"], source: meganereis },
      suppressMs: 1000,
      response: responses.knockback(),
    },
    {
      id: "falling-water",
      eventKind: "StartsUsing",
      match: { abilityId: "7E04", source: meganereis },
      condition: isYou,
      response: responses.spread(),
    },
    onCast("ceras", { abilityId: "7DFF", source: meganereis }, responses.tankBuster()),
    onCast(
      "hydrocannon",
      { abilityId: "7E00", source: meganereis },
      callout("global.awayFromFront"),
    ),
    {
      id: "plume-explosion",
      eventKind: "StartsUsing",
      match: { abilityId: "7E11", source: "Verdant Plume" },
      suppressMs: 1000,
      alert: callout("getUnderVerdantPlume"),
    },
    onCast("fervid-pulse", { abilityId: "7E10", source: sphinx }, callout("global.intercards")),
    onCast("frigid-pulse", { abilityId: "7E0E", source: sphinx }, callout("global.getIn")),
    {
      id: "feather-rain",
      eventKind: "StartsUsing",
      match: { abilityId: "7E0F", source: sphinx },
      condition: isYou,
      response: responses.spread(),
    },
    onCast("scratch", { abilityId: "7E09", source: sphinx }, responses.tankBuster()),
    onCast("rake", { abilityId: "7DF5", source: styphnolobion }, responses.tankBuster()),
    onCast("tiiimbeeer", { abilityId: "7DF6", source: styphnolobion }, responses.aoe()),
    {
      id: "earth-shaker",
      eventKind: "StartsUsing",
      match: { abilityId: "7DFB", source: styphnolobion },
      condition: isYou,
      alert: callout("earthShakerOnYou"),
    },
    onCast(
      "earth-quaker",
      { abilityId: "7DF9", source: styphnolobion },
      callout("outThenIn", { severity: "info", speechKey: "global.outThenInSpeech" }),
    ),
    onCast("heavy-smash", { abilityId: "7E3A", source: lyssa }, responses.stack()),
    onCast(
      "frigid-needle",
      { abilityId: "7E36", source: lyssa },
      callout("outThenIn", { severity: "info", speechKey: "global.outThenInSpeech" }),
    ),
    onCast(
      "circle-of-ice",
      { abilityId: "7E38", source: lyssa },
      callout("inThenOut", { severity: "info", speechKey: "global.inThenOutSpeech" }),
    ),
    onCast("howl", { abilityId: "7E28", source: lyssa }, callout("addsSoon", { severity: "info" })),
    onCast("skull-dasher", { abilityId: "7E32", source: lyssa }, responses.tankBuster()),
    onCast("lightburst", { abilityId: "7E22", source: lampas }, responses.tankBuster()),
    onCast(
      "summon",
      { abilityId: "7E20", source: lampas },
      callout("addsSoon", { severity: "info" }),
    ),
    onCast("ram", { abilityId: "7E29", source: mandragoras }, responses.tankBuster()),
    onCast(
      "saibai-mandragora",
      { abilityId: "7E2C", source: mandragoras },
      callout("addsSoon", { severity: "info" }),
    ),
    onCast(
      "fetching-fulgence",
      { abilityId: "7E4C", source: narkissos },
      callout("global.lookAway"),
    ),
    onCast("lash", { abilityId: "7E4A", source: narkissos }, responses.tankBuster()),
    onCast(
      "extensible-tendrils",
      { abilityId: "7E53", source: narkissos },
      callout("global.cardinals"),
    ),
    ...brainstormTriggers,
  ],
} satisfies EncounterDefinition);
