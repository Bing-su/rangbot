import {
  type EncounterDefinition,
  type RuleContext,
  beforeCastEnds,
  callout,
  defineEncounter,
  isYou,
  onCast,
  responses,
} from "$src/content/api";

const info = { severity: "info" } as const;
function targetedNotice(key: "maul" | "heat", severity: "alert" | "alarm") {
  return (context: RuleContext<"StartsUsing">) => {
    if (isYou(context)) {
      return { alerts: [callout(key + "OnYou", { severity })] };
    }
    const player = context.event.target;
    return {
      alerts: [
        player === ""
          ? callout(key, { severity })
          : callout(key + "OnPlayer", { severity, values: { player } }),
      ],
    };
  };
}

export const encounter = defineEncounter({
  id: "dt-deep-dungeon-pilgrims-traverse-81-90",
  zoneId: "509",

  triggers: [
    onCast("cubus-dark-ii", { abilityId: "AEE7", source: "Traverse Cubus" }, responses.getBehind()),
    {
      id: "nox-blast",
      eventKind: "StartsUsing",
      match: { abilityId: "AEE6", source: "Traverse Gnoll" },
      alert: callout("global.awayFromFront"),
    },
    {
      id: "maul",
      eventKind: "StartsUsing",
      match: { abilityId: "AEE5", source: "Traverse Gnoll" },
      postRun: targetedNotice("maul", "alert"),
    },
    {
      id: "claw",
      eventKind: "StartsUsing",
      match: { abilityId: "AEE2", source: "Invoked Gremlin" },
      alert: callout("global.awayFromFront"),
    },
    onCast("valfodr", { abilityId: "A937", source: "Traverse Rider" }, responses.knockbackOn()),
    {
      id: "storm-slash",
      eventKind: "StartsUsing",
      match: { abilityId: "A939", source: "Traverse Rider" },
      alert: callout("global.awayFromFront"),
    },
    {
      id: "abyssal-swing",
      eventKind: "StartsUsing",
      match: { abilityId: "AEEC", source: "Invoked Arch Demon" },
      alert: callout("global.awayFromFront"),
    },
    {
      id: "blizzard-trap",
      eventKind: "StartsUsing",
      match: { abilityId: "AEEB", source: "Invoked Satana" },
      alert: callout("global.outOfMelee", info),
    },
    {
      id: "passions-heat",
      eventKind: "StartsUsing",
      match: { abilityId: "A93A", source: "Invoked Succubus" },
      postRun: targetedNotice("heat", "alarm"),
    },
    {
      id: "invoked-succubus-passions-heat-pyretic",
      eventKind: "GainsEffect",
      match: { effectId: "3C0" },
      condition: isYou,
      postRun: ({ event }) => ({
        alerts: [
          callout(
            "stopEverything",
            event.durationMs > 0
              ? { severity: "alarm", durationMs: event.durationMs, countdownMs: event.durationMs }
              : { severity: "alarm" },
          ),
        ],
      }),
    },
    onCast(
      "troubadour-dark-ii",
      { abilityId: "AEF3", source: "Invoked Troubadour" },
      responses.getBehind(),
    ),
    {
      id: "inner-demons",
      eventKind: "StartsUsing",
      match: { abilityId: "AEF4", source: "Invoked Troubadour" },
      alert: callout("global.outOfMelee", info),
    },
    {
      id: "lightning-bolt",
      eventKind: "StartsUsing",
      match: { abilityId: "AEF0", source: "Invoked Cerberus" },
      alert: callout("global.avoidAoe"),
    },
    {
      id: "hellclaw",
      eventKind: "StartsUsing",
      match: { abilityId: "AEF1", source: "Invoked Cerberus" },
      alert: callout("global.awayFromFront"),
    },
    {
      id: "tail-blow",
      eventKind: "StartsUsing",
      match: { abilityId: "AEF2", source: "Invoked Cerberus" },
      alert: callout("global.goFront"),
    },
    {
      id: "triple-quadruple-blow",
      eventKind: "StartsUsing",
      match: { abilityId: ["A93B", "A93C"], source: "Invoked Humbaba" },
      postRun: ({ event }) => ({
        alerts: [
          callout("blowsThenBehind", {
            ...info,
            values: { count: event.abilityId === "A93B" ? 3 : 4 },
          }),
        ],
      }),
    },
    onCast("bellows", { abilityId: "AD05", source: "Invoked Humbaba" }, responses.getBehind()),
    onCast(
      "double-hex-eye",
      { abilityId: "AEEE", source: "Invoked Caym" },
      responses.lookAwayFromSource(),
    ),
    {
      id: "incinerating-lahar",
      eventKind: "StartsUsing",
      match: { abilityId: "A87D", source: "Invoked Baal" },
      delayMs: beforeCastEnds(4000),
      response: responses.breakLineOfSight(),
    },
    onCast("abyssal-ray", { abilityId: "A87E", source: "Invoked Baal" }, responses.getBehind()),
    {
      id: "claw-and-tail",
      eventKind: "StartsUsing",
      match: { abilityId: "A87C", source: "Traverse Cama" },
      alert: callout("global.sides"),
    },
    {
      id: "backhand-right",
      eventKind: "StartsUsing",
      match: { abilityId: "ACDA", source: "Malacoda" },
      alert: callout("behindLeft"),
    },
    {
      id: "backhand-left",
      eventKind: "StartsUsing",
      match: { abilityId: "ACDB", source: "Malacoda" },
      alert: callout("behindRight"),
    },
    {
      id: "fore-hind-folly",
      eventKind: "StartsUsing",
      match: { abilityId: "ACE2", source: "Malacoda" },
      alert: callout("global.sides"),
    },
    {
      id: "twin-winged-treachery",
      eventKind: "StartsUsing",
      match: { abilityId: "ACE3", source: "Malacoda" },
      alert: callout("frontBack"),
    },
    onCast("skinflayer", { abilityId: "ACEA", source: "Malacoda" }, responses.knockback()),
  ],
} satisfies EncounterDefinition);
