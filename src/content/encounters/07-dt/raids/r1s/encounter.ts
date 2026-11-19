import {
  type ActorReference,
  type EncounterDefinition,
  type EncounterTrigger,
  defineEncounter,
} from "$src/content/api";
import { callout, isYou, responses } from "$src/content/global/responses";

import { type State, leaps } from "./leaps";
import { placements } from "./placements";

const partnerStacks = callout("partnerStacks", { severity: "info" });
const healerGroups = callout("global.healerGroups", { severity: "info" });

export const encounter = defineEncounter({
  id: "dt-raid-r1s",
  zoneId: "4CA",
  initialState: (): State => ({ placements: {}, pawprint: null, paw: null, crossing: null }),
  triggers: [
    ...placements,
    {
      id: "shockwave-safe-tiles",
      eventKind: "MapEffect",
      match: { location: ["00", "03"], flags: "00080004" },
      postRun: ({ event }) => ({
        alerts: [
          callout(event.location === "00" ? "knockbackNwSe" : "knockbackNeSw", {
            severity: "info",
          }),
        ],
      }),
    },
    {
      id: "one-two-paw-left-right",
      eventKind: "StartsUsing",
      match: { abilityId: "9436", source: "Black Cat" },
      response: responses.leftThenRight({ durationMs: 9500 }),
    },
    {
      id: "one-two-paw-right-left",
      eventKind: "StartsUsing",
      match: { abilityId: "9439", source: "Black Cat" },
      response: responses.rightThenLeft({ durationMs: 9500 }),
    },
    {
      id: "biscuit-maker",
      eventKind: "StartsUsing",
      match: { abilityId: "9495", source: "Black Cat" },
      response: responses.tankBuster(),
    },
    {
      id: "bloody-scratch",
      eventKind: "StartsUsing",
      match: { abilityId: "9494", source: "Black Cat" },
      response: responses.bigAoe(),
    },
    {
      id: "mouser",
      eventKind: "StartsUsing",
      match: { abilityId: "996C" },
      delayMs: 200,
      capture: ({ event, world }) => ({ actor: world.actor(event.sourceId).reference }),
      guard: ({ event, world, capture }) =>
        world.actor(event.sourceId).matchesReference(capture.actor),
      postRun: ({ event, state }) => {
        const placement = state.placements[event.sourceId.toUpperCase()];
        if (placement === undefined) {
          return { diagnostic: "insufficientEvidence" };
        }
        const { x, y } = placement;
        if (Math.abs(y - 105) >= 1) {
          return {};
        }
        if (Math.abs(x - 95) < 1) {
          return { alerts: [callout("mouserStay", { severity: "info", durationMs: 11000 })] };
        }
        if (Math.abs(x - 105) < 1) {
          return { alerts: [callout("mouserReturn", { severity: "info", durationMs: 11000 })] };
        }
        return {};
      },
    } satisfies EncounterTrigger<State, { actor: ActorReference | null }>,
    {
      id: "nailchipper",
      eventKind: "headMarker",
      match: { markerId: "00F4" },
      condition: isYou,
      suppressMs: 5000,
      alert: callout("outSpread", { severity: "info" }),
    },
    {
      id: "grimalkin-gale",
      eventKind: "headMarker",
      match: { markerId: "0178" },
      suppressMs: 5000,
      response: responses.spread(),
    },
    {
      id: "pawprint",
      eventKind: "headMarker",
      match: { markerId: "021A" },
      updateState: ({ event, state }) => ({
        ...state,
        pawprint: { id: event.targetId, name: event.target },
      }),
    },
    {
      id: "elevate-and-eviscerate",
      eventKind: "StartsUsing",
      match: { abilityId: ["9446", "9448"], source: "Copy Cat" },
      postRun: ({ event, state, world }) => {
        const target = state.pawprint;
        if (target === null) {
          return { diagnostic: "insufficientEvidence" };
        }
        const launching = event.abilityId === "9446";
        const alert = world.player.matches(target.id)
          ? callout(launching ? "launchSelf" : "stunSelf", { severity: "info" })
          : callout(launching ? "launchOther" : "stunOther", {
              severity: "info",
              values: { player: target.name },
            });
        return { alerts: [alert] };
      },
    },
    {
      id: "quadruple-swipe",
      eventKind: "StartsUsing",
      match: { abilityId: "945D", source: "Black Cat" },
      alert: partnerStacks,
    },
    {
      id: "quadruple-swipe-clone",
      eventKind: "StartsUsing",
      match: { abilityId: "945D", source: "Black Cat" },
      delayMs: 24400,
      alert: partnerStacks,
    },
    {
      id: "double-swipe",
      eventKind: "StartsUsing",
      match: { abilityId: "945F", source: "Black Cat" },
      alert: healerGroups,
    },
    {
      id: "double-swipe-clone",
      eventKind: "StartsUsing",
      match: { abilityId: "945F", source: "Black Cat" },
      delayMs: 24400,
      alert: healerGroups,
    },
    {
      id: "overshadow",
      eventKind: "StartsUsing",
      match: { abilityId: "9497", source: "Black Cat" },
      response: responses.stack(),
    },
    {
      id: "splintering-nails",
      eventKind: "StartsUsing",
      match: { abilityId: "9499", source: "Black Cat" },
      alert: callout("rolePositions", { severity: "info" }),
    },
    ...leaps,
  ],
} satisfies EncounterDefinition<State>);
