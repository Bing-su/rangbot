import {
  type EncounterDefinition,
  type EncounterTrigger,
  type RuleContext,
  callout,
  defineEncounter,
  isYou,
  onCast,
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
type Avalanche = "frontRight" | "backLeft";
type StormDebuff = "ice" | "lightning";
type State = {
  phase: Phase;
  firstStormDebuff: StormDebuff | null;
  occupiedLanes: readonly Lane[];
  avalanche: Avalanche | null;
  iceNorthSpheres: readonly string[];
};

type Groups = { skyruin: "StartsUsing" | "ActionEffect" };
const wedges = [
  { ids: ["900E", "9010"], safe: "leftWedge" },
  { ids: ["900F", "9011"], safe: "middleWedge" },
  { ids: ["900D", "9012"], safe: "rightWedge" },
] as const;

type SafePositionAbilities = readonly [frontCorner: string, outOfMelee: string, donut: string];
const partnerFollowupAbilities: SafePositionAbilities = ["8FC7", "8FCB", "8FCF"];
const puddleFollowupAbilities: SafePositionAbilities = ["8FC5", "8FC9", "8FCD"];
const avalancheFollowupAbilities: SafePositionAbilities = ["8FC6", "8FCA", "8FCE"];
const soloIceAbilities: SafePositionAbilities = ["8FC8", "8FCC", "8FD0"];

function safePositionFor(
  [frontCorner, outOfMelee, donut]: SafePositionAbilities,
  abilityId: string,
) {
  if (abilityId === frontCorner) {
    return "frontCorner";
  }
  if (abilityId === outOfMelee) {
    return "outOfMelee";
  }
  return abilityId === donut ? "donut" : undefined;
}

function observeSkyruin({
  event,
  state,
}: RuleContext<"StartsUsing" | "ActionEffect", State>): State {
  const phase = event.abilityId === "95C3" ? "storm" : "ice";
  return phase === state.phase
    ? state
    : { ...state, phase, occupiedLanes: [], avalanche: null, iceNorthSpheres: [] };
}

function safePositionThen(
  id: string,
  abilities: SafePositionAbilities,
  followup: "Partners" | "Puddles",
) {
  return {
    id,
    eventKind: "StartsUsing",
    match: { abilityId: abilities, source: boss },
    postRun: ({ event }) => {
      const safePosition = safePositionFor(abilities, event.abilityId);
      return safePosition === undefined
        ? {}
        : { alerts: [callout(safePosition + followup, { durationMs: 7000 })] };
    },
  } satisfies EncounterTrigger<State>;
}

function spreadTile(debuff: StormDebuff | null, durationMs: number) {
  if (debuff === null) {
    return {};
  }
  const messageKey = debuff === "ice" ? "elevatedSpread" : "groundSpread";
  return { alerts: [callout(messageKey, { durationMs })] };
}

function avalancheDodge(state: State) {
  let messageKey = "dodgeAvalanche";
  if (state.avalanche !== null) {
    messageKey = state.avalanche === "backLeft" ? "avalancheLeft" : "avalancheRight";
  }
  return { state: { ...state, avalanche: null }, alerts: [callout(messageKey)] };
}

const avalancheCombo = {
  id: "shape-then-avalanche",
  eventKind: "StartsUsing",
  match: { abilityId: avalancheFollowupAbilities, source: boss },
  postRun: ({ state, event }) => {
    const safePosition = safePositionFor(avalancheFollowupAbilities, event.abilityId);
    if (state.avalanche === null || safePosition === undefined) {
      return {};
    }
    let safe: string = state.avalanche;
    if (safePosition === "frontCorner") {
      safe = safe === "backLeft" ? "coneNorthwest" : "coneNortheast";
    }
    return {
      state: { ...state, avalanche: null },
      alerts: [callout(safePosition + "-" + safe, { durationMs: 7000 })],
    };
  },
} satisfies EncounterTrigger<State>;

const stormSpheres = {
  id: "storm-sphere-lane",
  eventKind: "AddedCombatant",
  match: { name: sphere },
  condition: ({ state }) => state.phase === "storm",
  delayMs: 1000,
  suppressMs: 2000,
  postRun: ({ state }) => {
    if (state.phase !== "storm") {
      return {};
    }
    const lane = safeSphereLane(state.occupiedLanes);
    const alert = lane === undefined ? callout("dodgeOnElevatedTile") : callout(lane);
    return { state: { ...state, occupiedLanes: [] }, alerts: [alert] };
  },
} satisfies EncounterTrigger<State>;

const iceSpheres = {
  id: "ice-sphere-corner",
  eventKind: "AddedCombatant",
  match: { name: sphere },
  condition: ({ state }) => state.phase === "ice",
  postRun: ({ event, state }) => {
    const { id, x, y } = event;
    if (y === "" || y > 90 || state.iceNorthSpheres.includes(id)) {
      return {};
    }
    const next = { ...state, iceNorthSpheres: [...state.iceNorthSpheres, id] };
    if (x === "") {
      return { state: next };
    }
    return {
      state: next,
      alerts: [callout(x > 100 ? "northwest" : "northeast")],
    };
  },
} satisfies EncounterTrigger<State>;

export const encounter = defineEncounter({
  id: "dt-trial-valigarmanda-ex",
  zoneId: "4AC",
  initialState: (): State => ({
    phase: "start",
    firstStormDebuff: null,
    occupiedLanes: [],
    avalanche: null,
    iceNorthSpheres: [],
  }),
  triggers: [
    {
      id: "skyruin-phase",
      eventGroup: "skyruin",
      match: { abilityId: ["95C3", "8FD1"], source: boss },
      events: {
        StartsUsing: { updateState: observeSkyruin },
        ActionEffect: { updateState: observeSkyruin },
      },
    },
    {
      id: "spikesicle",
      eventKind: "MapEffect",
      match: { flags: "00020004", location: ["04", "05"] },
      suppressMs: 5000,
      postRun: ({ event }) => ({
        alerts: [callout(event.location === "04" ? "west" : "east")],
      }),
    },
    {
      id: "skyruin-bleed",
      eventKind: "StartsUsing",
      match: { abilityId: ["95C4", "95C3", "8FD1"], source: boss },
      delayMs: 6000,
      alert: callout("bleedAoe", { severity: "info" }),
    },
    onCast("triscourge", { abilityId: "8FE7", source: boss }, responses.aoe()),
    {
      id: "volcano",
      eventKind: "MapEffect",
      match: { flags: "00200010", location: ["0E", "0F"] },
      postRun: ({ event }) => ({
        alerts: [callout(event.location === "0E" ? "west" : "east")],
      }),
    },
    safePositionThen("shape-then-partners", partnerFollowupAbilities, "Partners"),
    {
      id: "calamitys-chill",
      eventKind: "GainsEffect",
      match: { effectId: "EEE" },
      condition: isYou,
      delayMs: ({ event }) => Math.max(0, event.durationMs - 4000),
      alert: callout("moveAround", { durationMs: 6000 }),
    },
    {
      id: "calamitys-bolt",
      eventKind: "GainsEffect",
      match: { effectId: "EEF" },
      condition: isYou,
      delayMs: ({ event }) => Math.max(0, event.durationMs - 6000),
      response: responses.spread({ durationMs: 6000 }),
    },
    ...["EEA", "EE9"].map(
      (effectId) =>
        ({
          id: `calamitys-fire-stacks-${effectId.toLowerCase()}`,
          eventKind: "GainsEffect",
          match: { effectId },
          delayMs: ({ event }) => Math.max(0, event.durationMs - 6000),
          suppressMs: 1000,
          alert: callout("global.healerGroups", { durationMs: 6000 }),
        }) satisfies EncounterTrigger<State>,
    ),
    {
      id: "mountain-fire-tank",
      eventKind: "ActionEffect",
      match: { abilityId: "900C", source: boss },
      condition: ({ world }) => world.player.isRole("tank"),
      alert: callout("towerSwap", { severity: "info", durationMs: 30500 }),
    },
    {
      id: "mountain-fire-first-wedge",
      eventKind: "ActionEffect",
      match: { abilityId: "900C", source: boss },
      delayMs: 1000,
      alert: callout("middleWedge"),
    },
    ...wedges.map(
      ({ ids, safe }) =>
        ({
          id: "mountain-fire-" + safe,
          eventKind: "ActionEffect",
          match: { abilityId: ids, source: boss },
          alert: callout(safe),
        }) satisfies EncounterTrigger<State>,
    ),
    onCast(
      "disaster-zone",
      { abilityId: ["8FD5", "8FD7", "8FD9"], source: boss },
      responses.bigAoe(),
    ),
    onCast("ruin-foretold", { abilityId: "9692", source: boss }, responses.aoe()),
    {
      id: "beacon-wild-charge",
      eventKind: "GainsEffect",
      match: { effectId: "B7B" },
      suppressMs: 99_999_000,
      postRun: ({ world }) => ({
        alerts: [callout(world.player.isRole("tank") ? "beaconTank" : "beaconParty")],
      }),
    },
    ...[5000, 13500, 21500].map((delayMs, index) => ({
      id: `tulidisaster-${index + 1}`,
      eventKind: "StartsUsing" as const,
      match: { abilityId: "9008" },
      delayMs,
      response: responses.aoe(),
    })),
    {
      id: "first-storm-debuff",
      eventKind: "GainsEffect",
      match: { effectId: ["EEC", "EF0"] },
      condition: (context) => isYou(context) && context.event.durationMs <= 60000,
      updateState: ({ event, state }) => ({
        ...state,
        firstStormDebuff: event.effectId === "EEC" ? "ice" : "lightning",
      }),
    },
    {
      id: "hail-of-feathers",
      eventKind: "StartsUsingExtra",
      match: { id: "901D" },
      postRun: ({ event }) => ({
        alerts: [callout(event.x < 100 ? "east" : "west")],
      }),
    },
    {
      id: "feather-of-ruin",
      eventKind: "ActionEffect",
      match: { abilityId: "8FDE", source: "Feather of Ruin" },
      delayMs: 5000,
      suppressMs: 99_999_000,
      alert: callout("killFeather", { severity: "info", durationMs: 8000 }),
    },
    {
      id: "post-feather-spread",
      eventKind: "ActionEffect",
      match: { abilityId: "8FDF", source: boss },
      postRun: ({ state }) => spreadTile(state.firstStormDebuff, 10000),
    },
    safePositionThen("shape-then-puddles", puddleFollowupAbilities, "Puddles"),
    {
      id: "crackling-cataclysm",
      eventKind: "StartsUsing",
      match: { abilityId: "8FC1", source: boss },
      suppressMs: 2000,
      alert: callout("moveAway", { severity: "alarm" }),
    },
    {
      id: "storm-sphere-collect",
      eventKind: "AddedCombatant",
      match: { name: sphere },
      condition: ({ state }) => state.phase === "storm",
      updateState: ({ event, state }) => {
        const occupiedLanes = collectSphereLane(state.occupiedLanes, event.y);
        return occupiedLanes === state.occupiedLanes ? state : { ...state, occupiedLanes };
      },
    },
    stormSpheres,
    {
      id: "post-sphere-spread",
      eventKind: "ActionEffect",
      match: { abilityId: "985A", source: sphere },
      suppressMs: 1000,
      postRun: ({ state }) => {
        if (state.firstStormDebuff === null) {
          return {};
        }
        const other = state.firstStormDebuff === "ice" ? "lightning" : "ice";
        return spreadTile(other, 9000);
      },
    },
    {
      id: "ruinfall-tower",
      eventKind: "StartsUsing",
      match: { abilityId: "8FFD", source: boss },
      postRun: ({ world }) => ({
        alerts: [
          callout(world.player.isRole("tank") ? "soakTower" : "avoidTower", { severity: "info" }),
        ],
      }),
    },
    {
      id: "ruinfall-knockback",
      eventKind: "StartsUsing",
      match: { abilityId: "8FFF", source: boss },
      delayMs: 3000,
      response: responses.knockback(),
    },
    {
      id: "scourge-of-ice-and-fire",
      eventKind: "GainsEffect",
      match: { effectId: "EEB" },
      delayMs: 5000,
      suppressMs: 1000,
      postRun: ({ world }) => ({
        alerts: [callout(world.player.isRole("tank") ? "awayFromGroup" : "global.healerGroups")],
      }),
    },
    {
      id: "avalanche-collect",
      eventKind: "MapEffect",
      match: { flags: ["00020001", "00200010"], location: "03" },
      updateState: ({ event, state }) => ({
        ...state,
        avalanche: event.flags === "00020001" ? "frontRight" : "backLeft",
      }),
    },
    avalancheCombo,
    iceSpheres,
    {
      id: "spikesicle-avalanche",
      eventKind: "ActionEffect",
      match: { abilityId: "8FF2", source: boss },
      condition: ({ state }) => state.phase === "ice",
      delayMs: 5000,
      postRun: ({ state }) => avalancheDodge(state),
    },
    {
      id: "ice-shape",
      eventKind: "StartsUsing",
      match: { abilityId: soloIceAbilities, source: boss },
      condition: ({ state }) => state.phase === "ice" && state.avalanche === null,
      postRun: ({ event }) => {
        const safePosition = safePositionFor(soloIceAbilities, event.abilityId);
        return safePosition === undefined
          ? {}
          : { alerts: [callout(safePosition, { durationMs: 7000 })] };
      },
    },
    {
      id: "ice-spheres-avalanche",
      eventKind: "ActionEffect",
      match: { abilityId: "8FC2", source: sphere },
      condition: ({ state }) => state.phase === "ice" && state.iceNorthSpheres.length === 2,
      suppressMs: 2000,
      postRun: ({ state }) => avalancheDodge(state),
    },
    {
      id: "freezing-dust",
      eventKind: "StartsUsing",
      match: { abilityId: "8FF0", source: boss },
      alert: callout("moveAround"),
    },
    onCast("wrath-unfurled", { abilityId: "9945", source: boss }, responses.aoe()),
  ],
} satisfies EncounterDefinition<State, Groups>);
