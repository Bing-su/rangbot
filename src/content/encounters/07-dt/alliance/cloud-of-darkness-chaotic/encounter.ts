import {
  type EncounterDefinition,
  type EncounterTrigger,
  type RuleContext,
  beforeEffectExpires,
  callout,
  canCleanse,
  defineEncounter,
  isYou,
  responses,
} from "$src/content/api";

import { type TileState, tileTriggers } from "./tiles";

const boss = "Cloud of Darkness";
const info = { severity: "info" } as const;
const bladeDirections: Readonly<Partial<Record<string, string>>> = {
  "9DFD": "left",
  "9DFB": "right",
  "9DFF": "out",
};

type Embrace = "front" | "back" | "unknown";
export type State = TileState & {
  embrace: Embrace;
  bladeFollowup: "death" | "aero" | null;
};

function isLocalParty({ event, world }: RuleContext<"GainsEffect">) {
  if (isYou({ event, world })) {
    return true;
  }
  const target = world.actor(event.targetId);
  const roster = world.partyRoster();
  return roster?.event.party.some((member) => member.inParty && target.matches(member.id)) === true;
}

const deadlyEmbrace = {
  id: "deadly-embrace",
  eventKind: "GainsEffect",
  match: { effectId: "1055" },
  condition: isYou,
  capture: ({ state }) => ({ direction: state.embrace }),
  delayMs: beforeEffectExpires(7000),
  postRun: ({ capture }) => ({
    alerts: [callout("embrace." + capture.direction, { ...info, durationMs: 7000 })],
  }),
} satisfies EncounterTrigger<State, { direction: Embrace }>;

export const encounter = defineEncounter({
  id: "dt-alliance-cloud-of-darkness-chaotic",
  zoneId: "4D9",
  initialState: (): State => ({
    embrace: "unknown",
    bladeFollowup: null,
    outerDarkness: false,
    playerSide: null,
    sideInvalidatedAt: 0,
    arts: {},
  }),
  resetOn: [{ eventKind: "ActorControl", match: { command: "4000000F" } }],
  triggers: [
    {
      id: "cleanse-doom",
      eventKind: "GainsEffect",
      match: { effectId: "D24" },
      condition: (context) => canCleanse(context) && isLocalParty(context),
      suppressMs: 1000,
      alert: callout("cleanseDoom"),
    },
    {
      id: "lightning-resistance-swap",
      eventKind: "GainsEffect",
      match: { effectId: "1122" },
      condition: (context) =>
        context.world.player.isRole("tank") &&
        Number.parseInt(context.event.count, 16) >= 5 &&
        isLocalParty(context),
      alert: callout("tankSwap"),
    },
    {
      id: "blade-followup",
      eventKind: "StartsUsing",
      match: { abilityId: ["9E53", "9E54"], source: boss },
      updateState: ({ event, state }) => ({
        ...state,
        bladeFollowup: event.abilityId === "9E53" ? "death" : "aero",
      }),
    },
    {
      id: "blade-of-darkness",
      eventKind: "StartsUsing",
      match: { abilityId: ["9DFD", "9DFB", "9DFF"], source: boss },
      suppressMs: 2000,
      postRun: ({ event, state }) => {
        const direction = bladeDirections[event.abilityId] ?? "out";
        const followup = state.bladeFollowup;
        if (followup === null) {
          return { alerts: [callout("blade." + direction, info)] };
        }
        return {
          state: { ...state, bladeFollowup: null },
          alerts: [
            callout("bladeCombo", { ...info, durationMs: 7000, values: { direction, followup } }),
          ],
        };
      },
    },
    {
      id: "deluge-of-darkness",
      eventKind: "StartsUsing",
      match: { abilityId: ["9E3D", "9E01"], source: boss },
      alert: callout("bleedAoe"),
    },
    {
      id: "grim-embrace",
      eventKind: "StartsUsing",
      match: { abilityId: ["9E39", "9E3A"], source: boss },
      updateState: ({ event, state }) => ({
        ...state,
        embrace: event.abilityId === "9E39" ? "back" : "front",
      }),
    },
    deadlyEmbrace,
    {
      id: "rapid-sequence-particle-beam",
      eventKind: "StartsUsing",
      match: { abilityId: "9E40", source: boss },
      alert: callout("allianceWildCharge", info),
    },
    {
      id: "unholy-darkness",
      eventKind: "StartsUsing",
      match: { abilityId: "A12D", source: boss },
      alert: callout("global.healerGroups", info),
    },
    {
      id: "flare-marker",
      eventKind: "headMarker",
      match: { markerId: "015A" },
      condition: isYou,
      alert: callout("flareOnYou"),
    },
    {
      id: "break-iv",
      eventKind: "StartsUsing",
      match: { abilityId: "9E4F", source: boss },
      alert: callout("lookAway", info),
    },
    {
      id: "death-iv",
      eventKind: "StartsUsing",
      match: { abilityId: "9E43", source: boss },
      alert: callout("farThenIn", info),
    },
    {
      id: "aero-iv",
      eventKind: "StartsUsing",
      match: { abilityId: "9E4C", source: boss },
      response: responses.knockback(),
    },
    {
      id: "raidwides",
      eventKind: "StartsUsing",
      match: { abilityId: ["9E3E", "9E07", "9E08"], source: boss },
      response: responses.aoe(),
    },
    ...tileTriggers,
  ],
} satisfies EncounterDefinition<State>);
