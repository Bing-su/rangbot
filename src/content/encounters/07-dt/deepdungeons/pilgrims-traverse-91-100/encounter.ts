import {
  type EncounterDefinition,
  callout,
  defineEncounter,
  isYou,
  responses,
} from "$src/content/api";

const info = { severity: "info" } as const;

export const encounter = defineEncounter({
  id: "dt-deep-dungeon-pilgrims-traverse-91-100",
  zoneId: "50A",

  triggers: [
    {
      id: "dark-vision",
      eventKind: "StartsUsing",
      match: { abilityId: "AD3D", source: "Invoked Dreamer" },
      response: responses.getBehind(),
    },
    {
      id: "endless-nightmare",
      eventKind: "StartsUsing",
      match: { abilityId: "AD3E", source: "Invoked Dreamer" },
      alert: callout("global.getOut"),
    },
    {
      id: "rotten-stench",
      eventKind: "StartsUsing",
      match: { abilityId: "ADD4", source: "Traverse Ya-te-veo" },
      response: responses.getBehind(),
    },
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
    {
      id: "honeyed-front",
      eventKind: "StartsUsing",
      match: { abilityId: "AD44", source: "Invoked Sawtooth" },
      response: responses.getBehind(),
    },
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
    {
      id: "heavy-smash",
      eventKind: "StartsUsing",
      match: { abilityId: "AD36", source: "Traverse Warg" },
      response: responses.getBehind(),
    },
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
    {
      id: "karma",
      eventKind: "StartsUsing",
      match: { abilityId: "ADE3", source: "Invoked Archaeodemon" },
      response: responses.getBehind(),
    },
    {
      id: "smashing-blow",
      eventKind: "StartsUsing",
      match: { abilityId: "ADE1", source: "Traverse Malevolence" },
      response: responses.getBehind(),
    },
    {
      id: "right-smite",
      eventKind: "StartsUsing",
      match: { abilityId: "AD39", source: "Invoked Gusion" },
      response: responses.leftThenRight(),
    },
    {
      id: "left-smite",
      eventKind: "StartsUsing",
      match: { abilityId: "AD3B", source: "Invoked Gusion" },
      response: responses.rightThenLeft(),
    },
    {
      id: "authoritys-edge-right",
      eventKind: "StartsUsing",
      match: { abilityId: "ADDD", source: "Invoked Acheron" },
      response: responses.goLeft(),
    },
    {
      id: "authoritys-edge-left",
      eventKind: "StartsUsing",
      match: { abilityId: "ADDE", source: "Invoked Acheron" },
      response: responses.goRight(),
    },
    {
      id: "stare",
      eventKind: "StartsUsing",
      match: { abilityId: "AD42", source: "Invoked Destrudo" },
      response: responses.getBehind(),
    },
    {
      id: "mortal-gaze",
      eventKind: "StartsUsing",
      match: { abilityId: "AD43", source: "Invoked Destrudo" },
      response: responses.lookAwayFromSource(),
    },
  ],
} satisfies EncounterDefinition);
