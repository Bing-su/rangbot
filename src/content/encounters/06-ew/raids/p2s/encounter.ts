import {
  type EncounterDefinition,
  type RuleContext,
  beforeCastEnds,
  beforeEffectExpires,
  callout,
  defineEncounter,
  hasCoordinate,
  isYou,
  onCast,
  responses,
} from "$src/content/api";

type AvariceMark = { targetId: string; name: string };
type State = {
  markerOffset: number | null;
  marks: readonly AvariceMark[];
  flareOnYou: boolean;
  coherenceDecidedUntilMs: number | null;
};

const source = "Hippokampos";
const firstMarker = 0x0103;
const coherenceLeadMs = 6000;

function avariceCallouts({ state, world }: RuleContext<"GainsEffect", State>) {
  const [first, second] = state.marks;
  if (first === undefined) {
    return {};
  }
  const onYou = state.marks.some(({ targetId }) => world.player.matches(targetId));
  const marks = callout("avariceMarks", {
    severity: "info",
    speechKey: onYou ? undefined : "avariceMarks",
    values: { player1: first.name, player2: second?.name ?? "???" },
  });
  return {
    state: { ...state, marks: [] },
    alerts: onYou ? [callout("avariceOnYou"), marks] : [marks],
  };
}

function chamberMarker({ state, event, world }: RuleContext<"headMarker", State>) {
  const marker = Number.parseInt(event.markerId, 16);
  if (state.markerOffset === null) {
    return { state: { ...state, markerOffset: marker - firstMarker } };
  }
  if (!world.player.matches(event.targetId)) {
    return {};
  }
  const id = marker - state.markerOffset;
  if (id >= 0x95 && id <= 0x98) {
    return {
      alerts: [
        callout("triangle", {
          severity: "info",
          speechKey: "triangleSpeech",
          values: { num: id - 0x94 },
        }),
      ],
    };
  }
  if (id < 0x91 || id > 0x94) {
    return {};
  }
  const num = id - 0x90;
  const across = num % 2 === 1;
  const key = across ? "squareAcross" : "squareBoss";
  return {
    alerts: [
      callout(key, {
        severity: across ? "alarm" : "alert",
        speechKey: `${key}Speech`,
        values: { num },
      }),
    ],
  };
}

export const encounter = defineEncounter({
  id: "ew-raid-p2s",
  zoneId: "3ED",
  initialState: (): State => ({
    markerOffset: null,
    marks: [],
    flareOnYou: false,
    coherenceDecidedUntilMs: null,
  }),
  triggers: [
    { id: "kampeos-harma", eventKind: "headMarker", postRun: chamberMarker },
    onCast("murky-depths", { abilityId: "6833", source }, responses.aoe()),
    onCast("doubled-impact", { abilityId: "6832", source }, responses.sharedTankBuster()),
    onCast("sewage-deluge", { abilityId: "6810", source }, responses.bigAoe()),
    {
      id: "spoken-cataract",
      eventKind: "StartsUsing",
      match: { abilityId: ["6817", "6811", "6812", "6813"], source },
      suppressMs: 1000,
      alert: callout("backOfHead"),
    },
    {
      id: "winged-cataract",
      eventKind: "StartsUsing",
      match: { abilityId: ["6814", "6815", "6818", "6816"], source },
      suppressMs: 1000,
      alert: callout("frontOfHead"),
    },
    {
      id: "ominous-bubbling",
      eventKind: "StartsUsing",
      match: { abilityId: "682B", source },
      suppressMs: 1000,
      alert: callout("global.healerGroups", { severity: "info" }),
    },
    {
      id: "mark-of-the-tides",
      eventKind: "GainsEffect",
      match: { effectId: "AD0" },
      condition: ({ state, event, world }) =>
        !state.marks.some(({ targetId }) => world.actor(targetId).matches(event.targetId)),
      updateState: ({ state, event }) => ({
        ...state,
        marks: [...state.marks, { targetId: event.targetId, name: event.target || "???" }],
      }),
      delayMs: ({ state }) => (state.marks.length === 2 ? 0 : 500),
      task: { policy: "replacePending" },
      postRun: avariceCallouts,
    },
    {
      id: "mark-of-the-tides-move",
      eventKind: "GainsEffect",
      match: { effectId: "AD0" },
      condition: isYou,
      delayMs: beforeEffectExpires(6000),
      task: { policy: "replacePending" },
      alert: callout("global.awayFromGroup", { severity: "alarm" }),
    },
    {
      id: "mark-of-the-depths",
      eventKind: "GainsEffect",
      match: { effectId: "AD1" },
      condition: isYou,
      alert: callout("global.stackOnYou"),
    },
    {
      id: "channeling-flow",
      eventKind: "GainsEffect",
      match: { effectId: ["AD2", "AD3", "AD4", "AD5"] },
      condition: isYou,
      postRun: ({ event }) => ({
        alerts: [callout(event.durationMs < 15000 ? "arrowFirst" : "spreadFirst")],
      }),
    },
    {
      id: "dissociation",
      eventKind: "StartsUsing",
      match: { abilityId: "682E", source },
      postRun: ({ event }) => {
        if (!hasCoordinate(event.x) || event.x === 100) {
          return { diagnostic: "insufficientEvidence" };
        }
        return { alerts: [callout(event.x > 100 ? "global.direction.W" : "global.direction.E")] };
      },
    },
    onCast("tainted-flood", { abilityId: "6838", source }, responses.spread(), {
      condition: isYou,
    }),
    {
      id: "coherence-flare",
      eventKind: "Tether",
      match: { id: "0054", source },
      postRun: ({ state, event, world, nowMs }) => {
        const flareOnYou = world.player.matches(event.targetId);
        const alerts = flareOnYou ? [callout("flareTether", { severity: "info" })] : [];
        if (state.coherenceDecidedUntilMs !== null && nowMs < state.coherenceDecidedUntilMs) {
          return { alerts };
        }
        return { state: { ...state, flareOnYou }, alerts };
      },
    },
    {
      id: "coherence-stack",
      eventKind: "StartsUsing",
      match: { abilityId: "681B", source },
      delayMs: beforeCastEnds(coherenceLeadMs),
      task: { policy: "replacePending", cancelOn: { triggerId: "coherence-impact" } },
      postRun: ({ state, event, world, nowMs }) => ({
        state: {
          ...state,
          flareOnYou: false,
          // Later transfers still announce a personal tether, but belong to this same cast.
          coherenceDecidedUntilMs: nowMs + Math.min(event.castTimeMs, coherenceLeadMs),
        },
        alerts: state.flareOnYou
          ? []
          : [callout(world.player.isRole("tank") ? "flareLineTank" : "flareLineStack")],
      }),
    },
    {
      id: "coherence-impact",
      eventKind: "ActionEffect",
      // The flare and line impacts can close the assignment if the main effect row is lost.
      match: { abilityId: ["681B", "681A", "681C"], source },
      updateState: ({ state }) => ({
        ...state,
        flareOnYou: false,
        coherenceDecidedUntilMs: null,
      }),
    },
    {
      id: "shockwave",
      eventKind: "StartsUsing",
      match: { abilityId: "682F", source },
      delayMs: beforeCastEnds(5000),
      response: responses.knockback(),
    },
  ],
} satisfies EncounterDefinition<State>);
