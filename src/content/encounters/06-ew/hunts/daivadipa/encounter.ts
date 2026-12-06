import {
  type EncounterDefinition,
  type EncounterTrigger,
  type RuleContext,
  callout,
  castsFrom,
  defineEncounter,
  isYou,
  onCast,
  responses,
} from "$src/content/api";
import { inCombat } from "$src/content/encounters/06-ew/hunts/observed-combat";
import { forcedMarchEffectIds } from "$src/resources/ffxiv/forced-march";

const source = "Daivadipa";
const cast = castsFrom(source, { condition: inCombat });
const marchCues = [
  [forcedMarchEffectIds.forward, "forwardMarch"],
  [forcedMarchEffectIds.backward, "backwardMarch"],
  [forcedMarchEffectIds.left, "leftMarch"],
  [forcedMarchEffectIds.right, "rightMarch"],
] as const;

function shouldWarnDrumbeat(context: RuleContext<"StartsUsing">) {
  if (isYou(context)) {
    return true;
  }
  const { event, world } = context;
  if (!world.player.isRole("healer")) {
    return false;
  }
  const target = world.actor(event.targetId);
  const roster = world.partyRoster();
  const membership = world.partyMembership();
  if (
    roster !== undefined &&
    (membership === undefined || roster.sequence >= membership.sequence)
  ) {
    return roster.event.party.some(({ id, inParty }) => inParty && target.matches(id));
  }
  return (
    membership !== undefined &&
    membership.members.length === membership.partyCount &&
    membership.members.some((id) => target.matches(id))
  );
}

export const encounter = defineEncounter({
  id: "ew-hunt-daivadipa",
  zoneId: "3BD",
  rootActor: (event) =>
    event.kind === "StartsUsing" || event.kind === "GainsEffect" ? event.sourceId : undefined,
  triggers: [
    onCast("drumbeat", { abilityId: "678E", source }, responses.tankBuster(), {
      condition: shouldWarnDrumbeat,
    }),
    cast("cosmic-weave", "6791", callout("global.getOut")),
    cast("infernal-redemption", "6795", responses.aoe()),
    cast("leftward-trisula", "678C", responses.goRight()),
    cast("rightward-parasu", "678D", responses.goLeft()),
    cast("loyal-flame-red", "6782", callout("blueThenRed", { speechKey: "blueThenRedSpeech" })),
    cast("loyal-flame-blue", "6783", callout("redThenBlue", { speechKey: "redThenBlueSpeech" })),
    cast("karmic-flames", "6793", callout("global.getOut")),
    cast("errant-akasa", "6792", callout("global.awayFromFront")),
    // Yilan applies the same four effect IDs, but needs different timing.
    ...marchCues.map(([effectId, messageKey]): EncounterTrigger => ({
      id: `divine-call-${effectId}`,
      eventKind: "GainsEffect",
      match: { effectId, source },
      condition: isYou,
      postRun: ({ event }) =>
        event.durationMs === 0
          ? {}
          : { alerts: [callout(messageKey, { severity: "info", durationMs: event.durationMs })] },
    })),
  ],
} satisfies EncounterDefinition);
