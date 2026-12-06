import {
  type EncounterDefinition,
  beforeCastEnds,
  callout,
  defineEncounter,
  isYou,
  onCast,
  responses,
} from "$src/content/api";

type State = { flareOnPlayerUntilMs: number };
const source = "Barbariccia";
const trampleDelayMs = 500;

export const encounter = defineEncounter({
  id: "ew-trial-barbariccia",
  zoneId: "42F",
  initialState: (): State => ({ flareOnPlayerUntilMs: 0 }),
  triggers: [
    {
      id: "knuckle-drum",
      on: {
        kind: "timelineCue",
        beforeMs: 5000,
        eventId: [
          "fight/curling-iron/knuckle-drum-before-trample",
          "fight/rotation/knuckle-drum-opening",
          "fight/rotation/knuckle-drum-after-touchdown",
          "fight/rotation/knuckle-drum-after-fetters",
          "fight/rotation/knuckle-drum-after-tornado-chain",
          "fight/rotation/knuckle-drum-before-second-trample",
          "fight/rotation/knuckle-drum-second",
          "fight/rotation/knuckle-drum-second-touchdown",
          "fight/rotation/knuckle-drum-second-fetters",
          "fight/rotation/knuckle-drum-second-tornado-chain",
          "fight/rotation/knuckle-drum-before-repeat",
        ],
      },
      alert: callout("global.bigAoe", { severity: "info" }),
    },
    {
      id: "blow-away",
      on: {
        kind: "timelineCue",
        beforeMs: 5000,
        eventId: ["fight/rotation/blow-away-first", "fight/rotation/blow-away-second"],
      },
      alert: callout("getTogether", { severity: "info" }),
    },
    onCast("void-aero-iv", { abilityId: "75B6", source }, responses.aoe()),
    onCast("savage-barbery-donut", { abilityId: "75BA", source }, callout("global.getIn")),
    onCast("savage-barbery-line", { abilityId: "75C0", source }, callout("outAndAway")),
    onCast("hair-raid-wall", { abilityId: "75C2", source }, callout("wall")),
    onCast("void-aero-iii", { abilityId: "75B7", source }, responses.sharedTankBuster()),
    {
      id: "deadly-twist",
      eventKind: "headMarker",
      match: { markerId: "003E" },
      response: responses.stack(),
    },
    {
      id: "hair-spray",
      eventKind: "headMarker",
      match: { markerId: "0175" },
      condition: isYou,
      response: responses.spread(),
    },
    {
      id: "brutal-rush",
      eventKind: "ActionEffect",
      match: { abilityId: "75C6", source },
      condition: isYou,
      response: responses.moveAway(),
    },
    {
      id: "boulder",
      eventKind: "headMarker",
      match: { markerId: "0160" },
      condition: isYou,
      alert: callout("away"),
    },
    {
      id: "boulder-break",
      eventKind: "StartsUsing",
      match: { abilityId: "73CF", source },
      suppressMs: 1000,
      alert: callout("tankbusters", { severity: "info" }),
    },
    {
      id: "bold-boulder",
      eventKind: "StartsUsing",
      match: { abilityId: "75D6", source },
      postRun: (context) => {
        const flareOnPlayer = isYou(context);
        return {
          state: {
            flareOnPlayerUntilMs: flareOnPlayer ? context.nowMs + context.event.castTimeMs : 0,
          },
          alerts: flareOnPlayer ? [callout("flareOnYou", { severity: "info" })] : [],
        };
      },
    },
    {
      id: "trample",
      eventKind: "headMarker",
      match: { markerId: "0064" },
      delayMs: trampleDelayMs,
      // Judge the marker's pairing at receipt, even if the cast ends during the delay.
      guard: ({ nowMs, state }) => nowMs - trampleDelayMs >= state.flareOnPlayerUntilMs,
      response: responses.stack(),
    },
    {
      id: "touchdown",
      eventKind: "StartsUsing",
      match: { abilityId: "746D", source },
      delayMs: beforeCastEnds(5000),
      response: responses.knockback(),
    },
    {
      id: "impact",
      eventKind: "StartsUsing",
      match: { abilityId: "75D8", source },
      delayMs: beforeCastEnds(5000),
      response: responses.knockback({ severity: "info" }),
    },
  ],
} satisfies EncounterDefinition<State>);
