import {
  type EncounterDefinition,
  beforeCastEnds,
  callout,
  defineEncounter,
  isYou,
  responses,
} from "$src/content/api";

const info = { severity: "info" } as const;
type State = { shadowOfDeath: boolean };

export const encounter = defineEncounter({
  id: "dt-deep-dungeon-pilgrims-traverse-71-80",
  zoneId: "508",
  initialState: (): State => ({ shadowOfDeath: false }),
  resetOn: [{ eventKind: "ActorControl", match: { command: "4000000F" } }],
  triggers: [
    {
      id: "sandblast",
      eventKind: "StartsUsing",
      match: { abilityId: "AEE1", source: "Traverse Scissorjaws" },
      alert: callout("global.awayFromFront"),
    },
    {
      id: "gravel-shower",
      eventKind: "StartsUsing",
      match: { abilityId: "AEDB", source: "Forgiven Unbelief" },
      alert: callout("global.awayFromFront"),
    },
    {
      id: "fracture",
      eventKind: "StartsUsing",
      match: { abilityId: "A712", source: "Traverse Huldu" },
      alert: callout("global.outOfMelee", info),
    },
    {
      id: "self-destruct",
      eventKind: "StartsUsing",
      match: { abilityId: "A713", source: "Traverse Huldu" },
      alert: callout("global.getOut"),
    },
    {
      id: "growing-circles-of-ablution",
      eventKind: "StartsUsing",
      match: { abilityId: "A652", source: "Forgiven Spite" },
      alert: callout("outThenIn", info),
    },
    {
      id: "shrinking-circles-of-ablution",
      eventKind: "StartsUsing",
      match: { abilityId: "A6FC", source: "Forgiven Spite" },
      alert: callout("inThenOut", info),
    },
    {
      id: "hail-of-heels",
      eventKind: "StartsUsing",
      match: { abilityId: "AED7", source: "Forgiven Arrogance" },
      alert: callout("behindFourTimes"),
    },
    {
      id: "earthquake",
      eventKind: "StartsUsing",
      match: { abilityId: "AEDF", source: "Traverse Worm" },
      alert: callout("global.getOut"),
    },
    {
      id: "mighty-spin",
      eventKind: "StartsUsing",
      match: { abilityId: "A618", source: "Forgiven Dissention" },
      alert: callout("global.getOut"),
    },
    {
      id: "trounce",
      eventKind: "StartsUsing",
      match: { abilityId: "A61A", source: "Forgiven Dissention" },
      response: responses.getBehind(),
    },
    {
      id: "forward-barrage",
      eventKind: "StartsUsing",
      match: { abilityId: "A651", source: "Forgiven Corruption" },
      alert: callout("global.awayFromFront"),
    },
    {
      id: "rolling-barrage",
      eventKind: "StartsUsing",
      match: { abilityId: "A61B", source: "Forgiven Corruption" },
      delayMs: beforeCastEnds(4000),
      response: responses.breakLineOfSight(),
    },
    {
      id: "topple",
      eventKind: "StartsUsing",
      match: { abilityId: "AEDD", source: "Traverse Amemet" },
      alert: callout("global.outOfMelee", info),
    },
    {
      id: "metamorphic-blast",
      eventKind: "StartsUsing",
      match: { abilityId: "AED9", source: "Forgiven Slander" },
      response: responses.getBehind(),
    },
    {
      id: "orogenic-storm",
      eventKind: "StartsUsing",
      match: { abilityId: "AEDA", source: "Forgiven Slander" },
      alert: callout("global.avoidAoe"),
    },
    {
      id: "cross-lasers",
      eventKind: "StartsUsing",
      match: { abilityId: "AED5", source: "Forgiven Vanity" },
      alert: callout("global.intercards"),
    },
    {
      id: "peripheral-lasers",
      eventKind: "StartsUsing",
      match: { abilityId: "AED6", source: "Forgiven Vanity" },
      alert: callout("global.getIn"),
    },
    {
      id: "roaring-ring-perilous-lair",
      eventKind: "StartsUsing",
      match: { abilityId: ["A9C9", "A9CB", "A9CD", "A9CF"], source: "Forgiven Profanity" },
      postRun: ({ event, state }) => {
        const { abilityId } = event;
        const frontCleave = abilityId === "A9C9" || abilityId === "A9CD";
        const safeSide = frontCleave === state.shadowOfDeath ? "front" : "back";
        const key = abilityId === "A9C9" || abilityId === "A9CB" ? "ring" : "lair";
        return {
          state: { shadowOfDeath: false },
          alerts: [callout(key, { values: { side: safeSide } })],
        };
      },
    },
    {
      id: "stalking-static",
      eventKind: "StartsUsing",
      match: { abilityId: "A9D4", source: "Forgiven Profanity" },
      alert: callout("avoidFinalAoe", { durationMs: 12000 }),
    },
    {
      id: "prowling-death",
      eventKind: "StartsUsing",
      match: { abilityId: "A9D3", source: "Forgiven Profanity" },
      response: responses.aoe(),
    },
    {
      id: "prowling-death-collect",
      eventKind: "GainsEffect",
      match: { effectId: ["11A6", "11A7"] },
      condition: isYou,
      updateState: ({ event }) => ({ shadowOfDeath: event.effectId === "11A6" }),
    },
  ],
} satisfies EncounterDefinition<State>);
