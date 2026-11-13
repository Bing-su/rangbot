import {
  type EncounterDefinition,
  type RuleContext,
  bearingRadians,
  beforeCastEnds,
  callout,
  cardinals,
  isYou,
  responses,
} from "$src/content/api";
import type { PostRunContext } from "$src/engine/session/encounter-log-rule";
import { jobIds } from "$src/resources/ffxiv/job-ids";

import {
  type PuddleDirection,
  type Spear,
  alexanderAndPromathiaTriggers,
} from "./alexander-promathia";

export type State = {
  spears: readonly Spear[];
  wheelBastionActive: boolean;
  penanceActive: boolean;
  blessingSafe: "left" | "right" | null;
  seenIntermission: boolean;
  earthbound: boolean;
  explosionWave: number;
  puddles: readonly PuddleDirection[];
  aspect: "light" | "dark" | null;
  tookTrailTower: boolean;
  cometOnYou: boolean;
  platform: number | null;
  platformChangedAtMs: number | null;
  leyLineActive: boolean;
  fireCount: number;
  seenBlizzard: boolean;
  fireDirections: readonly (string | null)[];
};

function platformAt(x: number, y: number): number | null {
  if (y > -818) {
    return 0;
  }
  if (y === -818 || x === -820) {
    return null;
  }
  return x < -820 ? 1 : 2;
}

function platformRequest({
  world,
  state,
}: Pick<RuleContext, "world"> & { state: Readonly<State> }) {
  const id = world.player.id;
  return id === undefined
    ? undefined
    : {
        actorIds: [id],
        maxAgeMs: 500,
        timeoutMs: 1000,
        notBeforeMs: state.platformChangedAtMs ?? 0,
      };
}

function storePlatform({
  state,
  world,
  query,
}: Pick<PostRunContext, "world" | "query"> & {
  state: Readonly<State>;
}) {
  const player =
    query?.kind === "positions"
      ? query.positions.find(({ actorId }) => world.player.matches(actorId))
      : undefined;
  if (
    player === undefined ||
    (state.platformChangedAtMs !== null && player.sampledAtMs < state.platformChangedAtMs)
  ) {
    return undefined;
  }
  return { state: { ...state, platform: platformAt(player.x, player.y) } };
}

function onPlatform({ state, event }: RuleContext<"StartsUsing", State>) {
  return (
    state.platform !== null &&
    typeof event.x === "number" &&
    typeof event.y === "number" &&
    state.platform === platformAt(event.x, event.y)
  );
}

function tankCleave(context: RuleContext<"headMarker">) {
  const job = context.world.player.job();
  let key = "global.avoidTankCleave";
  if (isYou(context)) {
    key = "global.tankCleaveOnYou";
  } else if (
    context.world.player.isRole("tank") ||
    (job.kind === "available" && job.observation.job === jobIds.BLU)
  ) {
    key = "tankCleave";
  }
  return { alerts: [callout(key, { severity: "info" })] };
}

export const encounter = {
  id: "dt-alliance-windurst-third-walk",
  zoneId: "558",
  initialState: () => ({
    spears: [],
    wheelBastionActive: false,
    penanceActive: false,
    blessingSafe: null,
    seenIntermission: false,
    earthbound: false,
    explosionWave: 0,
    puddles: [],
    aspect: null,
    tookTrailTower: false,
    cometOnYou: false,
    platform: null,
    platformChangedAtMs: null,
    leyLineActive: false,
    fireCount: 0,
    seenBlizzard: false,
    fireDirections: [],
  }),
  resetOn: [
    { eventKind: "ActorControl", match: { command: "4000000F" } },
    { eventKind: "SystemLogMessage", match: { id: "7DE" } },
  ],
  triggers: [
    ...alexanderAndPromathiaTriggers,
    {
      id: "shockwave-recovery",
      eventKind: "ActionEffect",
      match: { abilityId: "C40B", source: "Shantotto the Demon" },
      updateState: ({ state }) => ({ ...state, seenBlizzard: true }),
    },
    {
      id: "ley-line-start",
      eventKind: "StartsUsing",
      match: { abilityId: "C418", source: "Shantotto the Demon" },
      updateState: ({ state }) => ({ ...state, leyLineActive: true, fireDirections: [] }),
    },
    {
      id: "ley-line-route",
      eventKind: "Tether",
      match: { id: ["017F", "0180"] },
      condition: ({ state }) => state.leyLineActive,
      postRun: ({ event, state, world }) => {
        const from = world.actorPosition(event.sourceId, { maxAgeMs: 30000 });
        const to = world.actorPosition(event.targetId, { maxAgeMs: 30000 });
        const bearing =
          from.kind === "available" && to.kind === "available"
            ? bearingRadians(from.observation.event, to.observation.event)
            : undefined;
        const direction =
          bearing === undefined
            ? null
            : (cardinals[Math.round(bearing / (Math.PI / 2)) % cardinals.length] ?? null);
        return {
          state: { ...state, fireDirections: [...state.fireDirections, direction] },
          ...(direction === null ? { diagnostic: "insufficientEvidence" as const } : {}),
        };
      },
    },
    {
      id: "fire-count",
      eventKind: "StartsUsing",
      match: { abilityId: ["C419", "C41A"], source: "Shantotto the Demon" },
      updateState: ({ state }) => ({ ...state, fireCount: state.fireCount + 1 }),
    },
    {
      id: "fire-next-circle",
      eventKind: "ActionEffect",
      match: { abilityId: ["C419", "C41A"], source: "Shantotto the Demon" },
      condition: ({ state }) => state.fireCount < (state.seenBlizzard ? 6 : 4),
      suppressMs: 1000,
      postRun: ({ state }) => {
        const [direction, ...remaining] = state.fireDirections;
        const alert =
          direction === null || direction === undefined
            ? callout("nextCircle", { severity: "info" })
            : callout("fireDirection", { severity: "info", values: { direction } });
        return { state: { ...state, fireDirections: remaining }, alerts: [alert] };
      },
    },
    {
      id: "localized-blizzard",
      eventKind: "ActionEffect",
      match: { abilityId: "C41A", source: "Shantotto the Demon" },
      condition: ({ state }) => state.fireCount === (state.seenBlizzard ? 6 : 4),
      suppressMs: 1000,
      delayMs: 500,
      postRun: ({ state }) => ({
        state: {
          ...state,
          seenBlizzard: true,
          leyLineActive: false,
          fireCount: 0,
          fireDirections: [],
        },
        alerts: [callout("global.getOut")],
      }),
    },
    {
      id: "first-platform",
      eventKind: "ActionEffect",
      match: { abilityId: "C4A7", source: "Promathia" },
      request: platformRequest,
      postRun: storePlatform,
    },
    {
      id: "later-platform",
      eventKind: "GainsEffect",
      match: { effectId: "A12" },
      condition: isYou,
      updateState: ({ state, nowMs }) => ({
        ...state,
        platform: null,
        platformChangedAtMs: nowMs,
      }),
      delayMs: 500,
      request: platformRequest,
      postRun: storePlatform,
    },
    {
      id: "thinker-platform",
      eventKind: "StartsUsing",
      match: { abilityId: ["C4B0", "C4B1"], source: "Empty Thinker" },
      condition: onPlatform,
      suppressMs: 5000,
      postRun: ({ event }) => ({
        alerts: [
          callout(event.abilityId === "C4B0" ? "global.clockwise" : "global.counterclockwise", {
            severity: "info",
          }),
        ],
      }),
    },
    {
      id: "weeper-platform",
      eventKind: "StartsUsing",
      match: { abilityId: "C4B3", source: "Empty Weeper" },
      condition: onPlatform,
      suppressMs: 5000,
      alert: callout("safeCorner", { severity: "info" }),
    },
    {
      id: "wanderer-platform",
      eventKind: "StartsUsing",
      match: { abilityId: "C4AF", source: "Empty Wanderer" },
      condition: onPlatform,
      suppressMs: 5000,
      alert: callout("dodgeTwoOne", { severity: "info" }),
    },
    {
      id: "stone-crusher",
      eventKind: "MapEffect",
      match: { flags: "00800040", location: ["3E", "40", "41", "42"] },
      postRun: ({ event }) => {
        const direction = event.location === "3E" || event.location === "42" ? "E" : "W";
        const distance = event.location === "3E" || event.location === "40" ? "close" : "far";
        return {
          alerts: [callout("stoneCrusher", { durationMs: 7000, values: { direction, distance } })],
        };
      },
    },
    {
      id: "comet-collect",
      eventKind: "headMarker",
      match: { markerId: "0158" },
      condition: isYou,
      updateState: ({ state }) => ({ ...state, cometOnYou: true }),
    },
    {
      id: "comet-call",
      eventKind: "headMarker",
      match: { markerId: "0158" },
      delayMs: 500,
      suppressMs: 5000,
      postRun: ({ state }) => ({
        state: { ...state, cometOnYou: false },
        alerts: [callout(state.cometOnYou ? "global.tankCleaveOnYou" : "global.avoidTankCleaves")],
      }),
    },
    {
      id: "shinryu-aspect",
      eventKind: "GainsEffect",
      match: { effectId: ["14E8", "14E9"] },
      condition: isYou,
      postRun: ({ event, state }) => {
        const aspect = event.effectId === "14E8" ? "light" : "dark";
        return {
          state: { ...state, aspect },
          alerts: [callout(aspect === "light" ? "lightLater" : "darkLater", { severity: "info" })],
        };
      },
    },
    {
      id: "shinryu-nebula",
      eventKind: "StartsUsing",
      match: { abilityId: "BFD9", source: "Shinryu Paradox" },
      postRun: ({ state }) => {
        if (state.aspect === "light") {
          return { alerts: [callout("upLightSafe")] };
        }
        if (state.aspect === "dark") {
          return { alerts: [callout("downDarkSafe")] };
        }
        return { alerts: [callout("unknownSafe")] };
      },
    },
    {
      id: "king-clashing",
      eventKind: "GainsEffect",
      match: { effectId: "4F7" },
      condition: isYou,
      updateState: ({ state }) => ({ ...state, tookTrailTower: true }),
    },
    {
      id: "king-trail-towers",
      eventKind: "StartsUsing",
      match: { abilityId: "BFF4", source: "Hollow King" },
      condition: ({ state }) => !state.tookTrailTower,
      suppressMs: 1000,
      alert: callout("global.getTowers", { severity: "info" }),
    },
    {
      id: "medusa-petrifaction",
      eventKind: "StartsUsing",
      match: { abilityId: "C3B6", source: "Medusa Swarmsinger" },
      alert: callout("medusaGaze"),
    },
    {
      id: "arrow-clockwise",
      eventKind: "headMarker",
      match: { markerId: ["02B3", "02B4", "02B5", "02B6"] },
      delayMs: 6000,
      alert: callout("arrowClockwise", { severity: "info" }),
    },
    {
      id: "arrow-counterclockwise",
      eventKind: "headMarker",
      match: { markerId: ["02B7", "02B8", "02B9", "02BA"] },
      delayMs: 6000,
      alert: callout("arrowCounterclockwise", { severity: "info" }),
    },
    {
      id: "king-northwest",
      eventKind: "StartsUsing",
      match: { abilityId: "C000", source: "Hollow King" },
      alert: callout("northwest", { severity: "info" }),
    },
    {
      id: "king-northeast",
      eventKind: "StartsUsing",
      match: { abilityId: "BFFF", source: "Hollow King" },
      alert: callout("northeast", { severity: "info" }),
    },
    {
      id: "king-in-left",
      eventKind: "StartsUsing",
      match: { abilityId: "C005", source: "Hollow King" },
      alert: callout("inLeft", { severity: "info" }),
    },
    {
      id: "king-in-right",
      eventKind: "StartsUsing",
      match: { abilityId: "C006", source: "Hollow King" },
      alert: callout("inRight", { severity: "info" }),
    },
    {
      id: "shantotto-flare-play",
      eventKind: "StartsUsing",
      match: { abilityId: "C427", source: "Shantotto the Demon" },
      response: responses.aoe(),
    },
    {
      id: "shantotto-vidohunir",
      eventKind: "headMarker",
      match: { markerId: "023A" },
      postRun: tankCleave,
    },
    {
      id: "shantotto-empirical-research",
      eventKind: "StartsUsing",
      match: { abilityId: "C41E", source: "Shantotto the Demon" },
      alert: callout("awayFront", { severity: "alert" }),
    },
    {
      id: "shantotto-superior-stone-aoe",
      eventKind: "StartsUsing",
      match: { abilityId: "C411", source: "Shantotto the Demon" },
      response: responses.aoe(),
    },
    {
      id: "shantotto-circumscribed-fire-initial-call",
      eventKind: "StartsUsing",
      match: { abilityId: "C419", source: "Shantotto the Demon" },
      alert: callout("global.getUnder", { severity: "info" }),
    },
    {
      id: "shantotto-thunder-and-error",
      eventKind: "headMarker",
      match: { markerId: "022E" },
      condition: isYou,
      response: responses.spread({ severity: "info" }),
    },
    {
      id: "shantotto-large-specimen",
      eventKind: "StartsUsing",
      match: { abilityId: "C40A", source: "Shantotto the Demon" },
      suppressMs: 1000,
      alert: callout("shantotto-large-specimen", { severity: "info" }),
    },
    {
      id: "shantotto-stardust-specimen",
      eventKind: "headMarker",
      match: { markerId: "013E" },
      response: responses.stack(),
    },
    {
      id: "shantotto-shockwave",
      eventKind: "StartsUsing",
      match: { abilityId: "C40B", source: "Shantotto the Demon" },
      delayMs: beforeCastEnds(5000),
      response: responses.aoe(),
    },
    {
      id: "shantotto-hollow-king-final-exam-super-nova",
      eventKind: "headMarker",
      match: { markerId: "0131" },
      response: responses.stack(),
    },
    {
      id: "shantotto-easterly-winds",
      eventKind: "GainsEffect",
      match: { effectId: "1516" },
      condition: isYou,
      alert: callout("shantotto-easterly-winds", { severity: "info" }),
    },
    {
      id: "shantotto-westerly-winds",
      eventKind: "GainsEffect",
      match: { effectId: "1517" },
      condition: isYou,
      alert: callout("shantotto-westerly-winds", { severity: "info" }),
    },
    {
      id: "lamia-no-2-pinning-shot",
      eventKind: "headMarker",
      match: { markerId: "01F2" },
      postRun: tankCleave,
    },
    {
      id: "nemean-lion-fulmination-khalkeos",
      eventKind: "StartsUsing",
      match: { abilityId: "C3AC", source: "Nemean Lion" },
      response: responses.aoe(),
    },
    {
      id: "medusa-swarmsinger-left-shadow-slash",
      eventKind: "StartsUsing",
      match: { abilityId: "C3B3", source: "Medusa Swarmsinger" },
      response: responses.goRight(),
    },
    {
      id: "medusa-swarmsinger-right-shadow-slash",
      eventKind: "StartsUsing",
      match: { abilityId: "C3B2", source: "Medusa Swarmsinger" },
      response: responses.goLeft(),
    },
    {
      id: "medusa-swarmsinger-bellowing-grunt",
      eventKind: "StartsUsing",
      match: { abilityId: "C3B7", source: "Medusa Swarmsinger" },
      response: responses.aoe(),
    },
    {
      id: "medusa-swarmsinger-disregard",
      eventKind: "StartsUsing",
      match: { abilityId: "C3B4", source: "Medusa Swarmsinger" },
      response: responses.aoe(),
    },
    {
      id: "alexander-banishga-raidwide",
      eventKind: "StartsUsing",
      match: { abilityId: "C427", source: "Alexander Resurrected" },
      response: responses.aoe(),
    },
    {
      id: "alexander-banishga-spread",
      eventKind: "headMarker",
      match: { markerId: "00D7" },
      condition: isYou,
      response: responses.spread({ severity: "info" }),
    },
    {
      id: "alexander-impartial-ruling-left",
      eventKind: "StartsUsing",
      match: { abilityId: "C3E0", source: "Alexander Resurrected" },
      response: responses.rightThenLeft(),
    },
    {
      id: "alexander-impartial-ruling-right",
      eventKind: "StartsUsing",
      match: { abilityId: "C3E1", source: "Alexander Resurrected" },
      response: responses.leftThenRight(),
    },
    {
      id: "alexander-karmic-shielding",
      eventKind: "StartsUsing",
      match: { abilityId: "C5FE", source: "Gordius System" },
      suppressMs: 1000,
      alert: callout("alexander-karmic-shielding", { severity: "alarm" }),
    },
    {
      id: "alexander-divine-judgment",
      eventKind: "StartsUsing",
      match: { abilityId: "C3E9", source: "Alexander Resurrected" },
      response: responses.aoe(),
    },
    {
      id: "alexander-divine-bolt",
      eventKind: "headMarker",
      match: { markerId: "01D7" },
      postRun: tankCleave,
    },
    {
      id: "aw-aern-auroral-wind",
      eventKind: "headMarker",
      match: { markerId: "008B" },
      condition: isYou,
      response: responses.spread({ severity: "info" }),
    },
    {
      id: "aw-aern-impact-stream",
      eventKind: "StartsUsing",
      match: { abilityId: "C535", source: "Aw'aern" },
      response: responses.aoe(),
    },
    {
      id: "promathia-empty-salvation",
      eventKind: "StartsUsing",
      match: { abilityId: "C48D", source: "Promathia" },
      response: responses.aoe(),
    },
    {
      id: "promathia-meteor",
      eventKind: "headMarker",
      match: { markerId: "01D2" },
      condition: isYou,
      response: responses.spread({ severity: "info" }),
    },
    {
      id: "promathia-infernal-deliverance-towers",
      eventKind: "StartsUsing",
      match: { abilityId: "C49E", source: "Promathia" },
      suppressMs: 1000,
      alert: callout("global.getTowers", { severity: "info" }),
    },
    {
      id: "promathia-infernal-deliverance-puddles",
      eventKind: "ActionEffect",
      match: { abilityId: "C49F", source: "Promathia" },
      suppressMs: 5000,
      alert: callout("moveAway", { severity: "info" }),
    },
    {
      id: "shinryu-cosmic-breath",
      eventKind: "StartsUsing",
      match: { abilityId: "BFD1", source: "Shinryu Paradox" },
      alert: callout("shinryu-cosmic-breath", { severity: "info" }),
    },
    {
      id: "shinryu-cosmic-tail",
      eventKind: "StartsUsing",
      match: { abilityId: "BFD4", source: "Shinryu Paradox" },
      alert: callout("shinryu-cosmic-tail", { severity: "info" }),
    },
    {
      id: "shinryu-cataclysmic-vortex-look-away",
      eventKind: "headMarker",
      match: { markerId: "02A8" },
      condition: isYou,
      alert: callout("lookAway", { severity: "info" }),
    },
    {
      id: "shinryu-cataclysmic-vortex-look-towards",
      eventKind: "headMarker",
      match: { markerId: "02A9" },
      condition: isYou,
      alert: callout("lookTowards", { severity: "info" }),
    },
    {
      id: "shinryu-cataclysmic-vortex-stillness",
      eventKind: "headMarker",
      match: { markerId: "02AA" },
      condition: isYou,
      alert: callout("stopEverything", { severity: "alert" }),
    },
    {
      id: "shinryu-cataclysmic-vortex-motion",
      eventKind: "headMarker",
      match: { markerId: "02AB" },
      condition: isYou,
      alert: callout("move", { severity: "info" }),
    },
    {
      id: "shinryu-atomic-tail",
      eventKind: "StartsUsing",
      match: { abilityId: "BFEA", source: "Shinryu Paradox" },
      alert: callout("shinryu-atomic-tail", { severity: "alert" }),
    },
    {
      id: "hollow-king-empty-proclamation",
      eventKind: "StartsUsing",
      match: { abilityId: "C01B", source: "Hollow King" },
      response: responses.aoe(),
    },
    {
      id: "hollow-king-cataclysmic-blade",
      eventKind: "StartsUsing",
      match: { abilityId: "C009", source: "Hollow King" },
      alert: callout("hollow-king-cataclysmic-blade", { severity: "alert" }),
    },
  ],
} satisfies EncounterDefinition<State>;
