import {
  type EncounterDefinition,
  type EncounterTrigger,
  type RuleContext,
  callout,
  defineEncounter,
  isYou,
  responses,
} from "$src/content/api";

type Phase = 0 | 1 | 2 | 3 | 4;
type State = { phase: Phase; wingCalled: boolean; firstShaker: string | null };
type Groups = { "phase-progress": "StartsUsing" | "ActionEffect" };

const phases = new Map<string, Phase | undefined>([
  ["C43A", 1],
  ["C443", 2],
  ["C440", 3],
  ["C47B", 4],
]);
const levinbolt = {
  abilityId: ["C446", "C482", "C486"],
  source: "Right Wing",
  target: "Right Wing",
} as const;

function observePhase({ state, event }: RuleContext<"StartsUsing" | "ActionEffect", State>): State {
  const phase = phases.get(event.abilityId);
  return phase === undefined || phase <= state.phase
    ? state
    : { ...state, phase, firstShaker: null };
}

const akhMorn = {
  id: "akh-morn",
  eventKind: "StartsUsing",
  match: { abilityId: "C44F", source: "Shinryu" },
  postRun: (context) => {
    if (isYou(context)) {
      return { alerts: [callout("akhMornOnYou")] };
    }
    const { world, event } = context;
    if (world.player.isRole("tank")) {
      return { alerts: [callout("akhMornOn", { values: { player: event.target } })] };
    }
    return { alerts: [callout("akhRhaiSpreadAndMove", { severity: "info" })] };
  },
} satisfies EncounterTrigger<State>;

const icicle = {
  id: "icicle-direction",
  eventKind: "ActionEffect",
  match: { abilityId: "C44B", source: "Icicle" },
  postRun: ({ event }) => {
    const { x, y } = event.sourceSnapshot;
    if (x === "" || y === "" || Math.round(x) !== -30) {
      return {};
    }
    const lane = Math.round(y);
    if (lane !== -15 && lane !== -25) {
      return {};
    }
    return { alerts: [callout(lane === -15 ? "leanWest" : "leanEast", { severity: "alarm" })] };
  },
} satisfies EncounterTrigger<State>;

const teraBuster = responses.tankBuster({ severity: "alert" });
const teraSlash = {
  id: "tera-slash",
  eventKind: "StartsUsing",
  match: { abilityId: "C478", source: "Shinryu" },
  postRun: (context) => {
    if (context.world.player.isRole("tank") && !isYou(context)) {
      return { alerts: [callout("tankSwap", { severity: "alarm" })] };
    }
    return teraBuster.evaluate(context);
  },
} satisfies EncounterTrigger<State>;

const shakers = {
  id: "earthshakers",
  eventKind: "headMarker",
  match: { markerId: "0028" },
  postRun: ({ event, state, world }) => {
    if (state.firstShaker === null) {
      return { state: { ...state, firstShaker: event.targetId } };
    }
    if (state.firstShaker === event.targetId) {
      return {};
    }
    const personal =
      world.player.matches(state.firstShaker) || world.player.matches(event.targetId);
    return {
      state: { ...state, firstShaker: null },
      alerts: [
        personal
          ? callout("earthshakerOnYou", { severity: "alarm" })
          : callout("avoidEarthshakers"),
      ],
    };
  },
} satisfies EncounterTrigger<State>;

export const encounter = defineEncounter({
  id: "dt-trial-shinryu-un",
  zoneId: "55C",
  initialState: (): State => ({ phase: 0, wingCalled: false, firstShaker: null }),
  triggers: [
    {
      id: "phase-progress",
      eventGroup: "phase-progress",
      match: { abilityId: ["C43A", "C443", "C440", "C47B"], source: "Shinryu" },
      events: {
        StartsUsing: { updateState: observePhase },
        ActionEffect: { updateState: observePhase },
      },
    },
    akhMorn,
    {
      id: "diamond-dust",
      eventKind: "StartsUsing",
      match: { abilityId: "C439", source: "Shinryu" },
      alert: callout("iceStack", { severity: "info" }),
    },
    {
      id: "dragonfist",
      eventKind: "StartsUsing",
      match: { abilityId: "C46D", source: "Shinryu" },
      alert: callout("outOfMiddle", { severity: "info" }),
    },
    {
      id: "hellfire",
      eventKind: "StartsUsing",
      match: { abilityId: "C437", source: "Shinryu" },
      alert: callout("getInWater", { durationMs: 7000 }),
    },
    {
      id: "hypernova",
      eventKind: "StartsUsing",
      match: { abilityId: ["C481", "C444"], source: "Right Wing" },
      postRun: ({ event, state }) => {
        const tail = state.phase === 3 || (state.phase === 0 && event.abilityId === "C481");
        return {
          alerts: [callout(tail ? "stopToGetFrozen" : "stackInWater", { durationMs: 7000 })],
        };
      },
    },
    {
      id: "judgement-bolt",
      eventKind: "StartsUsing",
      match: { abilityId: "C438", source: "Shinryu" },
      alert: callout("outOfWater", { durationMs: 7000 }),
    },
    {
      id: "levinbolt",
      eventKind: "StartsUsing",
      match: levinbolt,
      postRun: ({ event, state }) => {
        const tail = state.phase === 3 || (state.phase === 0 && event.abilityId === "C482");
        return {
          alerts: [callout(tail ? "baitBoltKeepMoving" : "spreadOutNoWater", { durationMs: 7000 })],
        };
      },
    },
    {
      id: "levinbolt-move-away",
      eventKind: "StartsUsing",
      match: levinbolt,
      condition: ({ event, state }) =>
        state.phase === 3 || (state.phase === 0 && event.abilityId === "C482"),
      delayMs: 9500,
      alert: callout("moveAway", { severity: "alarm" }),
    },
    icicle,
    {
      id: "tidal-wave",
      eventKind: "StartsUsing",
      match: { abilityId: "C436", source: "Shinryu" },
      delayMs: 3000,
      response: responses.knockback({ durationMs: 5000 }),
    },
    {
      id: "final-tidal-wave",
      eventKind: "StartsUsing",
      match: { abilityId: "C47B", source: "Shinryu" },
      condition: ({ world }) => world.player.isRole("healer"),
      alert: callout("noMoreHeals", { severity: "info" }),
    },
    {
      id: "tail-slap",
      eventKind: "StartsUsing",
      match: { abilityId: "C43E", source: "Tail" },
      delayMs: 2000,
      alert: callout("targetTail", { severity: "info" }),
    },
    {
      id: "heart",
      eventKind: "AddedCombatant",
      match: { name: "The Worm's Heart" },
      condition: ({ state }) => state.phase === 1,
      alert: callout("targetHeart", { severity: "info" }),
    },
    {
      id: "gyre-charge",
      eventKind: "StartsUsing",
      match: { abilityId: ["BFEB", "BFEC", "C45F"], source: "Shinryu" },
      alert: callout("avoidDivebomb", { severity: "alarm" }),
    },
    {
      id: "death-sentence",
      eventKind: "StartsUsing",
      match: { abilityId: "C466", source: "Hakkinryu" },
      postRun: (context) => {
        if (isYou(context)) {
          return { alerts: [callout("deathSentenceOnYou")] };
        }
        const { event, world } = context;
        const severity = world.player.isRole("healer") ? "alert" : "info";
        return {
          alerts: [callout("deathSentenceOn", { severity, values: { player: event.target } })],
        };
      },
    },
    teraSlash,
    {
      id: "wormwail",
      eventKind: "StartsUsing",
      match: { abilityId: "C475", source: "Shinryu" },
      alert: callout("global.getUnder"),
    },
    {
      id: "benighting-breath",
      eventKind: "StartsUsing",
      match: { abilityId: "C477", source: "Shinryu" },
      alert: callout("awayFromFront"),
    },
    {
      id: "final-left-wing",
      eventKind: "StartsUsing",
      match: { abilityId: "C47D", source: "Left Wing" },
      condition: ({ state }) => !state.wingCalled,
      updateState: ({ state }) => ({ ...state, wingCalled: true }),
      alert: callout("killLeftFirst"),
    },
    {
      id: "final-right-wing",
      eventKind: "StartsUsing",
      match: { abilityId: "C47E", source: "Right Wing" },
      condition: ({ state }) => !state.wingCalled,
      updateState: ({ state }) => ({ ...state, wingCalled: true }),
      alert: callout("killRightFirst"),
    },
    {
      id: "burning-chains",
      eventKind: "headMarker",
      match: { markerId: "0061" },
      condition: isYou,
      delayMs: 3800,
      postRun: ({ state }) => ({
        alerts: [
          callout(state.phase === 3 ? "breakTethersThenStack" : "breakTethers", {
            severity: "info",
          }),
        ],
      }),
    },
    {
      id: "tail-marker",
      eventKind: "headMarker",
      match: { markerId: "007E" },
      condition: isYou,
      alert: callout("tailMarkerOnYou", { severity: "alarm" }),
    },
    shakers,
    {
      id: "cocoon-marker",
      eventKind: "headMarker",
      match: { markerId: "0039" },
      condition: isYou,
      response: responses.spread(),
    },
  ],
} satisfies EncounterDefinition<State, Groups>);
