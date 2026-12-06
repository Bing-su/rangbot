import {
  type EncounterTriggers,
  type Point2,
  beforeEffectExpires,
  callout,
  isYou,
} from "$src/content/api";
import type { Immutable } from "immer";

const grief = "Eminent Grief";
const eater = "Devoured Eater";
const bosses = [grief, eater] as const;

const vengeanceTriggers = [
  {
    id: "boss-hp-difference",
    eventKind: "GainsEffect",
    match: { effectId: ["9F6", "105F"], target: bosses },
    suppressMs: 1000,
    alert: callout("bossHpDifference", { severity: "alarm" }),
  },
  {
    id: "petrification-hysteria",
    eventKind: "GainsEffect",
    match: { effectId: ["01", "128"] },
    postRun: ({ event }) => ({
      alerts: [
        callout("failedVengeance", {
          severity: "info",
          values: { effect: event.effect, target: event.target },
        }),
      ],
    }),
  },
  {
    id: "refresh-vengeance",
    eventKind: "GainsEffect",
    match: { effectId: ["11CF", "11D0"] },
    condition: isYou,
    task: { key: () => "vengeance", policy: "replacePending" },
    delayMs: beforeEffectExpires(10000),
    alert: callout("refreshVengeance", { severity: "info" }),
  },
] as const satisfies EncounterTriggers;

type Blade = "sides" | "middle";
type Followup = "ball" | "chains";
type ComboState = { blade: Blade | null; followup: Followup | null };
const initialCombo: ComboState = { blade: null, followup: null };

interface ComboCasts {
  sides: string;
  middle: string;
}
interface FollowupCasts {
  ball: string;
  chains: string;
}
interface ComboDefinition {
  durationMs: number;
  triggerIds: { blade: string; followup: string; move: string };
  bladeFirst: { blade: ComboCasts; followup: FollowupCasts };
  followupFirst: { blade: ComboCasts; followup: FollowupCasts };
  bladeFinisher: string;
}

function comboTriggers<State extends ComboState>(definition: ComboDefinition) {
  const { bladeFirst, followupFirst, bladeFinisher, triggerIds, durationMs } = definition;
  const sides = new Set([bladeFirst.blade.sides, followupFirst.blade.sides]);
  const ball = [followupFirst.followup.ball, bladeFirst.followup.ball] as const;
  const combo = (blade: Blade, followup: Followup, bladeLeads: boolean) => {
    const [first, second] = bladeLeads ? [blade, followup] : [followup, blade];
    return callout("combo", { durationMs, values: { first, second } });
  };
  return [
    {
      id: triggerIds.blade,
      eventKind: "StartsUsing",
      match: {
        abilityId: [
          bladeFirst.blade.sides,
          bladeFirst.blade.middle,
          followupFirst.blade.sides,
          followupFirst.blade.middle,
        ],
        source: eater,
      },
      postRun: ({ event, state }: { event: { abilityId: string }; state: Immutable<State> }) => {
        const blade = sides.has(event.abilityId) ? "sides" : "middle";
        const bladeLeads =
          event.abilityId === bladeFirst.blade.sides || event.abilityId === bladeFirst.blade.middle;
        const { followup } = state;
        return {
          state: { ...state, blade },
          alerts: followup === null ? [] : [combo(blade, followup, bladeLeads)],
        };
      },
    },
    {
      id: triggerIds.followup,
      eventKind: "StartsUsing",
      match: {
        abilityId: [...ball, followupFirst.followup.chains, bladeFirst.followup.chains],
        source: grief,
      },
      postRun: ({ event, state }: { event: { abilityId: string }; state: Immutable<State> }) => {
        const followup = ball.includes(event.abilityId) ? "ball" : "chains";
        const bladeLeads =
          event.abilityId === bladeFirst.followup.ball ||
          event.abilityId === bladeFirst.followup.chains;
        const { blade } = state;
        return {
          state: { ...state, followup },
          alerts: blade === null ? [] : [combo(blade, followup, bladeLeads)],
        };
      },
    },
    {
      id: triggerIds.move,
      eventKind: "ActionEffect",
      match: { abilityId: ball, source: grief },
      alert: callout("global.move"),
    },
    {
      id: "combo-cleanup",
      eventKind: "ActionEffect",
      match: {
        abilityId: [bladeFinisher, bladeFirst.followup.ball, bladeFirst.followup.chains],
        source: bosses,
      },
      suppressMs: 1000,
      updateState: ({ state }: { state: Immutable<State> }) => ({ ...state, ...initialCombo }),
    },
  ] as const;
}

const center = { x: -600, y: -300 };
const wallDirections = [
  "N",
  "NNE",
  "ENE",
  "E",
  "ESE",
  "SSE",
  "S",
  "SSW",
  "WSW",
  "W",
  "WNW",
  "NNW",
] as const;

function wrapWallSector(index: number): number {
  return (index + 12) % 12;
}

function wallSector(bearing: number): number {
  return Math.round((bearing * 6) / Math.PI) % 12;
}

function wallDodge(first: number, next: number): { clockwise: boolean; safe: number } | undefined {
  const rotation = wrapWallSector(next - first);
  if (rotation !== 1 && rotation !== 11) {
    return undefined;
  }
  const clockwise = rotation === 1;
  return { clockwise, safe: wrapWallSector(first + (clockwise ? -1 : 1)) };
}

function newExaflarePoint(
  positions: readonly Point2[],
  { x, y }: { x: number | ""; y: number | "" },
): Point2 | undefined {
  if (x === "" || y === "" || x === 0 || y === 0) {
    return undefined;
  }
  return positions.some((point) => point.x === x && point.y === y) ? undefined : { x, y };
}

function exaflareSide(
  positions: readonly Point2[],
  mode: "abyssal" | "scourging",
): "west" | "east" | undefined {
  const abyssal = mode === "abyssal";
  const westEdge = abyssal ? -615 : -603;
  const eastEdge = abyssal ? -585 : -597;
  const needed = abyssal ? 1 : 3;
  const reachesWest = positions.filter(({ x }) => x < westEdge).length >= needed;
  const reachesEast = positions.filter(({ x }) => x > eastEdge).length >= needed;
  if (reachesWest === reachesEast) {
    return undefined;
  }
  return reachesWest ? "west" : "east";
}

const finalVerseCombo = { initial: initialCombo, triggers: comboTriggers };

export type { ComboState };
export {
  bosses,
  center,
  finalVerseCombo,
  eater,
  exaflareSide,
  grief,
  newExaflarePoint,
  vengeanceTriggers,
  wallDirections,
  wallDodge,
  wallSector,
  wrapWallSector,
};
