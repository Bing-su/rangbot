import {
  type EncounterDefinition,
  type RelativeDirection,
  callout,
  canStun,
  defineEncounter,
  headingBearingRadians,
  isYou,
  responses,
} from "$src/content/api";

const boss = "Forgiven Zeal";
const grudge = "Forgiven Grudge";
const attachment = "Forgiven Attachment";
const queen = "Traverse Queen";
const glower = ["A993", "A98E"] as const;
const eye = ["A99A", "A99F"] as const;
const info = { severity: "info" } as const;

type State = { swipes: RelativeDirection[] };
const swipeDirections: readonly RelativeDirection[] = ["front", "right", "back", "left"];

function swipeAdvice(swipes: readonly RelativeDirection[]) {
  const [first, , , fourth, fifth, , , eighth] = swipes;
  const options = { durationMs: 18000 };
  if (first === undefined || fourth === undefined || fifth === undefined || eighth === undefined) {
    return callout("avoidSwipes", options);
  }
  if (first === eighth) {
    return callout("swipeRewind", { ...options, values: { first, fourth } });
  }
  return callout("swipeRepeat", { ...options, values: { first, fourth, fifth, eighth } });
}

export const encounter = defineEncounter({
  id: "dt-deep-dungeon-pilgrims-traverse-61-70",
  zoneId: "507",
  initialState: (): State => ({ swipes: [] }),
  resetOn: [{ eventKind: "ActorControl", match: { command: "4000000F" } }],
  triggers: [
    {
      id: "body-press",
      eventKind: "StartsUsing",
      match: { abilityId: "AECC", source: "Forgiven Doubt" },
      alert: callout("global.outOfMelee", info),
    },
    {
      id: "head-butt",
      eventKind: "StartsUsing",
      match: { abilityId: "AEC4", source: "Traverse Cliffmole" },
      alert: callout("global.awayFromFront"),
    },
    {
      id: "right-sided-shockwave",
      eventKind: "StartsUsing",
      match: { abilityId: "A4E6", source: "Forgiven Riot" },
      response: responses.leftThenRight(),
    },
    {
      id: "left-sided-shockwave",
      eventKind: "StartsUsing",
      match: { abilityId: "A4E8", source: "Forgiven Riot" },
      response: responses.rightThenLeft(),
    },
    {
      id: "plain-pound",
      eventKind: "StartsUsing",
      match: { abilityId: "AED1", source: "Traverse Gnome" },
      alert: callout("global.outOfMelee", info),
    },
    {
      id: "crystalline-stingers",
      eventKind: "StartsUsing",
      match: { abilityId: "A610", source: grudge },
      condition: canStun,
      postRun: ({ event }) => ({
        alerts: [callout("global.stunTarget", { values: { target: event.source } })],
      }),
    },
    {
      id: "hailfire",
      eventKind: "StartsUsing",
      match: { abilityId: "A613", source: grudge },
      response: responses.getBehind(),
    },
    {
      id: "accelerate",
      eventKind: "StartsUsing",
      match: { abilityId: "A614", source: "Traverse Talos" },
      alert: callout("jumpThenUnderOrOut"),
    },
    {
      id: "sewer-water-front",
      eventKind: "StartsUsing",
      match: { abilityId: "AECE", source: attachment },
      response: responses.getBehind(),
    },
    {
      id: "sewer-water-back",
      eventKind: "StartsUsing",
      match: { abilityId: "AECF", source: attachment },
      alert: callout("global.goFront"),
    },
    {
      id: "several-thousand-needles",
      eventKind: "StartsUsing",
      match: { abilityId: "A4EC", source: "Forgiven Contention" },
      response: responses.getBehind(),
    },
    {
      id: "rockslide",
      eventKind: "StartsUsing",
      match: { abilityId: "AEC7", source: "Forgiven Imparity" },
      alert: callout("global.intercards"),
    },
    {
      id: "unfinal-sting",
      eventKind: "StartsUsing",
      match: { abilityId: "A60E", source: queen },
      alert: callout("global.awayFromFront"),
    },
    {
      id: "final-sting",
      eventKind: "StartsUsing",
      match: { abilityId: "A60F", source: queen },
      postRun: (context) => {
        if (isYou(context)) {
          return { alerts: [callout("finalStingOnYou")] };
        }
        const player = context.event.target;
        return {
          alerts: [
            player === ""
              ? callout("finalSting")
              : callout("finalStingOnPlayer", { values: { player } }),
          ],
        };
      },
    },
    {
      id: "landslip",
      eventKind: "StartsUsing",
      match: { abilityId: "AED3", source: "Traverse Ngozi" },
      response: responses.getBehind(),
    },
    {
      id: "stone-gaze",
      eventKind: "StartsUsing",
      match: { abilityId: "AECA", source: "Forgiven Voracity" },
      alert: callout("global.awayFromFront"),
    },
    {
      id: "body-slam",
      eventKind: "StartsUsing",
      match: { abilityId: "AECB", source: "Forgiven Voracity" },
      alert: callout("global.outOfMelee", info),
    },
    {
      id: "zealous-glower",
      eventKind: "StartsUsing",
      match: { abilityId: glower, source: boss },
      alert: callout("global.sides"),
    },
    {
      id: "glower-direction",
      eventKind: "ActionEffect",
      match: { abilityId: glower, source: boss },
      postRun: ({ event }) => ({
        alerts: [
          callout(event.abilityId === "A993" ? "dodgeBackToFront" : "dodgeFrontToBack", {
            ...info,
            durationMs: 15000,
          }),
        ],
      }),
    },
    {
      id: "ardorous-eye",
      eventKind: "StartsUsing",
      match: { abilityId: eye, source: boss },
      alert: callout("global.getIn"),
    },
    {
      id: "eye-direction",
      eventKind: "ActionEffect",
      match: { abilityId: eye, source: boss },
      postRun: ({ event }) => ({
        alerts: [
          callout(event.abilityId === "A99A" ? "dodgeClockwise" : "dodgeCounterclockwise", {
            ...info,
            durationMs: 20000,
          }),
        ],
      }),
    },
    {
      id: "disorienting-groan",
      eventKind: "StartsUsing",
      match: { abilityId: "A9A7", source: boss },
      response: responses.knockback(),
    },
    {
      id: "2000-mina-swing",
      eventKind: "StartsUsing",
      match: { abilityId: "A9A5", source: boss },
      alert: callout("global.getOut"),
    },
    {
      id: "octuple-swipe-cleanup",
      eventKind: "ActionEffect",
      match: { abilityId: "A9A9", source: boss },
      updateState: () => ({ swipes: [] }),
    },
    {
      id: "octuple-swipe",
      eventKind: "StartsUsingExtra",
      match: { id: "A9AD" },
      postRun: ({ event, state }) => {
        if (state.swipes.length >= 8) {
          return {};
        }
        const heading = headingBearingRadians(event.heading);
        // The encounter aligns the swipe telegraphs to the four cardinal axes.
        const direction = swipeDirections[Math.round(heading / (Math.PI / 2)) % 4];
        if (direction === undefined) {
          return {};
        }
        const swipes = [...state.swipes, direction];
        return { state: { swipes }, alerts: swipes.length === 8 ? [swipeAdvice(swipes)] : [] };
      },
    },
  ],
} satisfies EncounterDefinition<State>);
