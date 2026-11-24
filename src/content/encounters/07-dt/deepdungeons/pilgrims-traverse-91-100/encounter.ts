import {
  type EncounterDefinition,
  callout,
  defineEncounter,
  isYou,
  onCast,
  responses,
} from "$src/content/api";

const info = { severity: "info" } as const;

export const encounter = defineEncounter({
  id: "dt-deep-dungeon-pilgrims-traverse-91-100",
  zoneId: "50A",

  triggers: [
    onCast("dark-vision", { abilityId: "AD3D", source: "Invoked Dreamer" }, responses.getBehind()),
    {
      id: "endless-nightmare",
      eventKind: "StartsUsing",
      match: { abilityId: "AD3E", source: "Invoked Dreamer" },
      alert: callout("global.getOut"),
    },
    onCast(
      "rotten-stench",
      { abilityId: "ADD4", source: "Traverse Ya-te-veo" },
      responses.getBehind(),
    ),
    {
      id: "creeping-ivy",
      eventKind: "StartsUsing",
      match: { abilityId: "ADD3", source: "Traverse Violet Triffid" },
      alert: callout("global.awayFromFront"),
    },
    {
      id: "whinge",
      eventKind: "StartsUsing",
      match: { abilityId: "ADE0", source: "Invoked Poppet" },
      alert: callout("global.outOfMelee", info),
    },
    onCast(
      "honeyed-front",
      { abilityId: "AD44", source: "Invoked Sawtooth" },
      responses.getBehind(),
    ),
    {
      id: "honeyed-left",
      eventKind: "StartsUsing",
      match: { abilityId: "AD45", source: "Invoked Sawtooth" },
      alert: callout("frontRight"),
    },
    {
      id: "honeyed-right",
      eventKind: "StartsUsing",
      match: { abilityId: "AD46", source: "Invoked Sawtooth" },
      alert: callout("frontLeft"),
    },
    {
      id: "arachne-web",
      eventKind: "StartsUsing",
      match: { abilityId: "AD41", source: "Invoked Bachelor" },
      condition: isYou,
      response: responses.breakLineOfSight(),
    },
    {
      id: "triple-quadruple-skull-dasher",
      eventKind: "StartsUsing",
      match: { abilityId: ["AD33", "AD34"], source: "Traverse Warg" },
      postRun: ({ event }) => ({
        alerts: [
          callout("blowsThenOutOfMelee", {
            ...info,
            values: { count: event.abilityId === "AD33" ? 3 : 4 },
          }),
        ],
      }),
    },
    onCast("heavy-smash", { abilityId: "AD36", source: "Traverse Warg" }, responses.getBehind()),
    {
      id: "tail-drive",
      eventKind: "StartsUsing",
      match: { abilityId: "ADDB", source: "Invoked Dahak" },
      alert: callout("global.goFront"),
    },
    {
      id: "lithic-breath",
      eventKind: "StartsUsing",
      match: { abilityId: "ADDC", source: "Invoked Dahak" },
      alert: callout("global.sides"),
    },
    {
      id: "unholy-darkness",
      eventKind: "StartsUsing",
      match: { abilityId: "ADE2", source: "Invoked Archaeodemon" },
      alert: callout("global.avoidAoe"),
    },
    onCast("karma", { abilityId: "ADE3", source: "Invoked Archaeodemon" }, responses.getBehind()),
    onCast(
      "smashing-blow",
      { abilityId: "ADE1", source: "Traverse Malevolence" },
      responses.getBehind(),
    ),
    onCast(
      "right-smite",
      { abilityId: "AD39", source: "Invoked Gusion" },
      responses.leftThenRight(),
    ),
    onCast(
      "left-smite",
      { abilityId: "AD3B", source: "Invoked Gusion" },
      responses.rightThenLeft(),
    ),
    onCast(
      "authoritys-edge-right",
      { abilityId: "ADDD", source: "Invoked Acheron" },
      responses.goLeft(),
    ),
    onCast(
      "authoritys-edge-left",
      { abilityId: "ADDE", source: "Invoked Acheron" },
      responses.goRight(),
    ),
    onCast("stare", { abilityId: "AD42", source: "Invoked Destrudo" }, responses.getBehind()),
    onCast(
      "mortal-gaze",
      { abilityId: "AD43", source: "Invoked Destrudo" },
      responses.lookAwayFromSource(),
    ),
  ],
} satisfies EncounterDefinition);
