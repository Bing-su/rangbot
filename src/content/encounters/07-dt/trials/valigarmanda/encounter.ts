import {
  type EncounterDefinition,
  type EncounterTrigger,
  type RuleContext,
  callout,
  defineEncounter,
  isYou,
  responses,
} from "$src/content/api";
import {
  type Lane,
  collectSphereLane,
  safeSphereLane,
} from "$src/content/encounters/07-dt/trials/valigarmanda-spheres";

const boss = "Valigarmanda";
const sphere = "Arcane Sphere";
type Phase = "start" | "storm" | "ice";
type State = { phase: Phase; iceTalonOnYou: boolean; occupiedLanes: readonly Lane[] };
type Groups = { skyruin: "StartsUsing" | "ActionEffect" };

function observeSkyruin({
  event,
  state,
}: RuleContext<"StartsUsing" | "ActionEffect", State>): State {
  const phase = event.abilityId === "95C2" || event.abilityId === "8D43" ? "storm" : "ice";
  return phase === state.phase ? state : { ...state, phase, occupiedLanes: [] };
}

const stormSphereCollect = {
  id: "storm-sphere-collect",
  eventKind: "AddedCombatant",
  match: { name: sphere },
  condition: ({ state }) => state.phase === "storm",
  updateState: ({ event, state }) => {
    const occupiedLanes = collectSphereLane(state.occupiedLanes, event.y);
    return occupiedLanes === state.occupiedLanes ? state : { ...state, occupiedLanes };
  },
} satisfies EncounterTrigger<State>;

const stormSphereSafe = {
  id: "storm-sphere-safe",
  eventKind: "AddedCombatant",
  match: { name: sphere },
  condition: ({ state }) => state.phase === "storm",
  delayMs: 1000,
  suppressMs: 2000,
  postRun: ({ state }) => {
    if (state.phase !== "storm") {
      return {};
    }
    const safe = safeSphereLane(state.occupiedLanes);
    return {
      state: { ...state, occupiedLanes: [] },
      alerts: [callout(safe ?? "dodgeSpheres")],
    };
  },
} satisfies EncounterTrigger<State>;

export const encounter = defineEncounter({
  id: "dt-trial-valigarmanda",
  zoneId: "4AB",
  initialState: (): State => ({ phase: "start", iceTalonOnYou: false, occupiedLanes: [] }),
  triggers: [
    {
      id: "skyruin-phase",
      eventGroup: "skyruin",
      match: { source: boss },
      events: {
        StartsUsing: { match: { abilityId: ["95C2", "8D41"] }, updateState: observeSkyruin },
        ActionEffect: { match: { abilityId: ["8D43", "8D42"] }, updateState: observeSkyruin },
      },
    },
    {
      id: "strangling-coil",
      eventKind: "StartsUsing",
      match: { abilityId: "8D3F", source: boss },
      alert: callout("donut", { durationMs: 6500 }),
    },
    {
      id: "slithering-strike",
      eventKind: "StartsUsing",
      match: { abilityId: "8D3D", source: boss },
      alert: callout("outOfMelee", { durationMs: 6500 }),
    },
    {
      id: "susurrant-breath",
      eventKind: "StartsUsing",
      match: { abilityId: "8D3B", source: boss },
      alert: callout("frontCorner", { durationMs: 6500 }),
    },
    {
      id: "ice-talon-marker",
      eventKind: "headMarker",
      match: { markerId: "0158" },
      condition: isYou,
      updateState: ({ state }) => ({ ...state, iceTalonOnYou: true }),
    },
    {
      id: "ice-talon",
      eventKind: "StartsUsing",
      match: { abilityId: "8D58", source: boss },
      delayMs: 200,
      postRun: ({ state }) => ({
        state: { ...state, iceTalonOnYou: false },
        alerts: [
          state.iceTalonOnYou
            ? callout("global.tankBusterOnYou")
            : callout("tankBusters", { severity: "info" }),
        ],
      }),
    },
    {
      id: "skyruin-warning",
      eventKind: "StartsUsing",
      match: { abilityId: ["8D41", "95C2"], source: boss },
      delayMs: 5000,
      response: responses.aoe(),
    },
    {
      id: "disaster-zone",
      eventKind: "StartsUsing",
      match: { abilityId: ["8D44", "8D46"], source: boss },
      response: responses.aoe(),
    },
    {
      id: "ruinfall-tower",
      eventKind: "StartsUsing",
      match: { abilityId: "8D5B", source: boss },
      postRun: ({ world }) => ({
        alerts: [
          callout(world.player.isRole("tank") ? "soakTower" : "avoidTower", { severity: "info" }),
        ],
      }),
    },
    {
      id: "ruinfall-knockback",
      eventKind: "StartsUsing",
      match: { abilityId: "8D5D", source: boss },
      delayMs: 3000,
      response: responses.knockback(),
    },
    {
      id: "thunderous-breath",
      eventKind: "StartsUsing",
      match: { abilityId: "8D4F", source: boss },
      alert: callout("elevatedTile", { severity: "info" }),
    },
    {
      id: "blighted-bolt",
      eventKind: "StartsUsing",
      match: { abilityId: "8D4C", source: boss },
      alert: callout("groundTile", { severity: "info", durationMs: 7000 }),
    },
    stormSphereCollect,
    stormSphereSafe,
    {
      id: "northern-cross",
      eventKind: "MapEffect",
      match: { flags: ["00020001", "00200010"], location: "02" },
      postRun: ({ event }) => ({
        alerts: [
          callout(event.flags === "00020001" ? "frontRight" : "backLeft", { durationMs: 8000 }),
        ],
      }),
    },
    {
      id: "freezing-dust",
      eventKind: "headMarker",
      match: { markerId: "00E1" },
      condition: isYou,
      alert: callout("moveAround", { durationMs: 8000 }),
    },
    {
      id: "chilling-cataclysm",
      eventKind: "AddedCombatant",
      match: { name: sphere },
      condition: ({ state }) => state.phase === "ice",
      suppressMs: 1000,
      alert: callout("dodgeStarLines"),
    },
    {
      id: "ruin-foretold",
      eventKind: "StartsUsing",
      match: { abilityId: "9691", source: boss },
      response: responses.aoe(),
    },
    {
      id: "calamitous-cry-stack",
      eventKind: "ActionEffect",
      match: { abilityId: ["87A2", "6854"], source: boss },
      response: responses.stack({ severity: "info" }),
    },
    ...[5000, 13500, 21500].map((delayMs, index) => ({
      id: `tulidisaster-${index + 1}`,
      eventKind: "StartsUsing" as const,
      match: { abilityId: "8D65", source: boss },
      delayMs,
      response: responses.bigAoe(),
    })),
    {
      id: "eruption",
      eventKind: "StartsUsing",
      match: { abilityId: "8D5E", source: boss },
      alert: callout("eruption", { severity: "info", durationMs: 12000 }),
    },
  ],
} satisfies EncounterDefinition<State, Groups>);
