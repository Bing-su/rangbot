import {
  type EncounterDefinition,
  type RuleContext,
  beforeCastEnds,
  callout,
  classifyTarget,
  defineEncounter,
  isYou,
  matchTable,
  onCast,
  responses,
} from "$src/content/api";
import { forcedMarchEffectIds } from "$src/resources/ffxiv/forced-march";

const omega = "Proto-Omega";
const lambda = "Arch-Lambda";
const stigma = "Stigma-4";
const arenaSeals = ["ECF", "ED0", "ED2"] as const;
const sniperMarkers = matchTable("markerId", [
  ["004F", 1],
  ["0050", 2],
  ["0051", 3],
  ["0052", 4],
]);
const mindhack = [
  [forcedMarchEffectIds.forward, "mindhackForward"],
  [forcedMarchEffectIds.backward, "mindhackBack"],
  [forcedMarchEffectIds.left, "mindhackLeft"],
  [forcedMarchEffectIds.right, "mindhackRight"],
] as const;

type State = { stigmaActorId: string | null };
type StigmaExit = Record<"stigma-exit", "WasDefeated" | "RemovedCombatant">;

const initialState = (): State => ({ stigmaActorId: null });

function electricSlide({ event, world }: RuleContext<"headMarker">) {
  const { relation, name } = classifyTarget({ event, world });
  if (relation === "self") {
    return { alerts: [callout("stackKnockbackSelf", { severity: "info" })] };
  }
  if (name === undefined) {
    return { alerts: [callout("stackKnockback", { severity: "info" })] };
  }
  return {
    alerts: [callout("stackKnockbackPlayer", { severity: "info", values: { target: name } })],
  };
}

export const encounter = defineEncounter({
  id: "ew-dungeon-the-stigma-dreamscape",
  zoneId: "3DA",
  initialState,
  triggers: [
    {
      id: "arena-seal",
      eventKind: "SystemLogMessage",
      match: { id: "7DC", param1: arenaSeals },
      updateState: initialState,
    },
    onCast("left-side-cannons", { abilityId: "6320", source: omega }, responses.goLeft()),
    onCast("right-side-cannons", { abilityId: "6321", source: omega }, responses.goRight()),
    onCast("forward-interceptors", { abilityId: "6322", source: omega }, responses.getBehind()),
    onCast(
      "rear-interceptors",
      { abilityId: "6324", source: omega },
      callout("goInFrontOfBoss", { severity: "info" }),
    ),
    {
      id: "chemical-missile",
      eventKind: "headMarker",
      match: { markerId: "008B" },
      condition: isYou,
      response: responses.spread(),
    },
    {
      id: "electric-slide",
      eventKind: "headMarker",
      match: { markerId: "0121" },
      postRun: electricSlide,
    },
    {
      id: "guided-missile",
      eventKind: "Tether",
      match: { id: "0011" },
      condition: isYou,
      alert: callout("guidedMissileSelf"),
    },
    onCast("mustard-bomb", { abilityId: "632B", source: omega }, responses.tankBuster()),
    onCast("assault-cannon", { abilityId: "63AB", source: lambda }, callout("lastDashWall")),
    {
      id: "sniper-cannon",
      eventKind: "headMarker",
      match: { markerId: sniperMarkers.keys },
      condition: isYou,
      postRun: ({ event }) => {
        const num = sniperMarkers.get(event.markerId);
        return num === undefined
          ? { diagnostic: "insufficientEvidence" }
          : { alerts: [callout("sniperCannonSelf", { values: { num } })] };
      },
    },
    onCast("wheel", { abilityId: "63B5", source: lambda }, responses.tankBuster()),
    onCast("atomic-flame", { abilityId: "63B4", source: lambda }, responses.aoe()),
    {
      // Trash dragons also spawn outside this arena. Only Stigma-4's own abilities confirm engagement.
      id: "stigma-engaged",
      eventKind: "ActionEffect",
      match: { abilityId: ["6435", "6429", "6C4B"], source: stigma },
      updateState: ({ event }) => ({ stigmaActorId: event.sourceId }),
    },
    {
      id: "stigma-exit",
      eventGroup: "stigma-exit",
      events: {
        WasDefeated: {
          match: { target: stigma },
          condition: ({ event, state, world }) =>
            state.stigmaActorId === null ||
            world.actor(event.targetId).matches(state.stigmaActorId),
          updateState: initialState,
        },
        RemovedCombatant: {
          match: { name: stigma },
          condition: ({ event, state, world }) =>
            state.stigmaActorId === null || world.actor(event.id).matches(state.stigmaActorId),
          updateState: initialState,
        },
      },
    },
    {
      id: "touchdown",
      eventKind: "AddedCombatant",
      match: { name: "Hybrid Dragon" },
      condition: ({ state }) => state.stigmaActorId !== null,
      postRun: ({ event }) => {
        const { x } = event;
        let key = "avoidDragonBreath";
        if (x !== "" && x !== 0) {
          key = x > 0 ? "global.direction.E" : "global.direction.W";
        }
        return { alerts: [callout(key, { severity: "info" })] };
      },
    },
    {
      id: "rush",
      eventKind: "StartsUsing",
      match: { abilityId: "642D", source: "Proto-rocket Punch" },
      suppressMs: 5000,
      alert: callout("avoidSideDashes"),
    },
    {
      id: "electromagnetic-release",
      eventKind: "StartsUsing",
      match: { abilityId: ["6434", "6432"], source: stigma },
      delayMs: beforeCastEnds(4000),
      task: { cancelOn: { triggerId: ["arena-seal", "stigma-exit"] } },
      postRun: ({ event }) => ({
        alerts: [callout(event.abilityId === "6434" ? "global.getOut" : "global.getIn")],
      }),
    },
    onCast(
      "left-proto-wave-cannon",
      { abilityId: "642A", source: "Omega Frame" },
      responses.goLeft(),
    ),
    onCast(
      "right-proto-wave-cannon",
      { abilityId: "642B", source: "Omega Frame" },
      responses.goRight(),
    ),
    ...mindhack.map(([effectId, messageKey]) => ({
      id: messageKey,
      eventKind: "GainsEffect" as const,
      match: { effectId },
      condition: isYou,
      alert: callout(messageKey, { severity: "info" }),
    })),
    onCast(
      "atomic-ray",
      { abilityId: "6436", source: stigma },
      callout("global.bleedAoe", { severity: "info" }),
    ),
  ],
} satisfies EncounterDefinition<State, StigmaExit>);
