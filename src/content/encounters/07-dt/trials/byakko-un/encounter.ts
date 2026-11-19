import {
  type EncounterDefinition,
  callout,
  defineEncounter,
  isYou,
  responses,
} from "$src/content/api";
import { tankOrBlueMage } from "$src/content/encounters/07-dt/trials/unreal-roles";

type State = { roarCount: number; stakeCount: number; personalFlare: boolean };
export const encounter = defineEncounter({
  id: "dt-trial-byakko-un",
  zoneId: "4D7",
  initialState: (): State => ({ roarCount: 0, stakeCount: 0, personalFlare: false }),
  triggers: [
    {
      id: "fell-swoop",
      on: { kind: "timelineCue", eventId: "fight/main/fell-swoop-2651", beforeMs: 5000 },
      alert: callout("global.bigAoe"),
    },
    {
      id: "heavenly-strike",
      eventKind: "StartsUsing",
      match: { abilityId: "9BFB", source: "Byakko" },
      response: responses.tankCleave({ severity: "alert" }),
    },
    {
      id: "sweep-intermission",
      eventKind: "StartsUsing",
      match: { abilityId: "9C15", source: "Byakko" },
      alert: callout("global.getIn"),
    },
    {
      id: "sweep-standard",
      eventKind: "StartsUsing",
      match: { abilityId: "9BFC", source: "Byakko" },
      response: responses.getBehind(),
    },
    {
      id: "storm-pulse",
      eventKind: "StartsUsing",
      match: { abilityId: "9BFD", source: "Byakko" },
      response: responses.aoe(),
    },
    {
      id: "distant-clap",
      eventKind: "StartsUsing",
      match: { abilityId: "9BFE", source: "Byakko", target: "Byakko" },
      condition: ({ event, state, world }) =>
        world.actor(event.sourceId).matches(event.targetId) && !state.personalFlare,
      delayMs: 100,
      alert: callout("global.getUnder", { severity: "info" }),
    },
    {
      id: "state-of-shock",
      eventKind: "StartsUsing",
      match: { abilityId: "9C01", source: "Byakko" },
      condition: ({ world }) => world.player.isRole("tank"),
      delayMs: (context) => (isYou(context) ? 12000 : 0),
      alert: callout("provokeBoss"),
    },
    {
      id: "roar-of-thunder",
      eventKind: "StartsUsing",
      match: { abilityId: "9C19", source: "Hakutei" },
      updateState: ({ state }) => ({ ...state, roarCount: state.roarCount + 1 }),
      delayMs: 14000,
      guard: ({ state, world }) => state.roarCount === 2 && tankOrBlueMage(world.player),
      alert: callout("tankLimitBreak", { severity: "alarm" }),
    },
    {
      id: "gale-force",
      eventKind: "headMarker",
      match: { markerId: "0065" },
      condition: isYou,
      alert: callout("dropBubble"),
    },
    {
      id: "ominous-wind",
      eventKind: "GainsEffect",
      match: { effectId: "5C9" },
      condition: isYou,
      alert: callout("pinkBubble"),
    },
    {
      id: "aratama",
      eventKind: "headMarker",
      match: { markerId: "0004" },
      condition: isYou,
      alert: callout("puddlesOnYou", { severity: "alarm" }),
    },
    {
      id: "white-herald",
      eventKind: "headMarker",
      match: { markerId: "0057" },
      condition: isYou,
      updateState: ({ state }) => ({ ...state, personalFlare: true }),
      alert: callout("awayFromGroup"),
    },
    {
      id: "white-herald-resolved",
      eventKind: "ActionEffect",
      match: { abilityId: "9C1A", source: "Hakutei" },
      updateState: ({ state }) => ({ ...state, personalFlare: false }),
    },
    {
      id: "tiger-add",
      eventKind: "BattleTalk2",
      match: { instanceContentTextId: "48AE" },
      condition: ({ world }) => tankOrBlueMage(world.player),
      alert: callout("tigerAdd", { severity: "info" }),
    },
    {
      id: "highest-stakes",
      eventKind: "StartsUsing",
      match: { abilityId: "9C03", source: "Byakko" },
      updateState: ({ state }) => ({ ...state, stakeCount: state.stakeCount + 1 }),
      resolve: ({ state }) => ({ num: state.stakeCount }),
      alert: callout("stackNumber", { severity: "info" }),
    },
    {
      id: "highest-stakes-cleanup",
      eventKind: "StartsUsing",
      match: { abilityId: "9C03", source: "Byakko" },
      delayMs: 20000,
      postRun: ({ state }) => ({ state: { ...state, stakeCount: 0 } }),
    },
  ],
} satisfies EncounterDefinition<State>);
