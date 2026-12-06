import {
  type EncounterTriggers,
  type RuleContext,
  bearingRadians,
  callout,
  hasCoordinate,
  isYou,
} from "$src/content/api";

import type { ActionId } from "./actions";
import { addMember, unmarkedParty } from "./evidence";
import type { Member, State } from "./state";

const source = "Statice";
const center = { x: -200, y: 0 };
const dartEffect = { effectId: "E9E" } as const;
const dartboardColors = ["avoidBlue", "avoidRed", "avoidYellow"] as const;
const missiles = { source: "Surprising Missile", id: "0011" } as const;
const claws = { source: "Surprising Claw", id: "0011" } as const;
const dartboardTether = { markerId: "0061" } as const;

function dartWarnings(darts: readonly Member[], world: RuleContext["world"]) {
  const marked = darts.some(({ id }) => world.player.matches(id));
  if (!marked) {
    return darts.length === 3 ? [callout("noDartOnYou")] : [];
  }
  const unmarked = unmarkedParty(world, darts);
  const [flex] = unmarked;
  const alerts = [callout("dartOnYou")];
  if (unmarked.length === 1 && flex !== undefined) {
    alerts.push(
      callout("dartFlex", {
        severity: "info",
        speechKey: undefined,
        values: { player: flex.name },
      }),
    );
  }
  return alerts;
}

function dartPair(darts: readonly Member[], world: RuleContext["world"]) {
  if (darts.length !== 2) {
    return [];
  }
  const mine = darts.some(({ id }) => world.player.matches(id));
  const next = darts.find(({ id }) => !world.player.matches(id));
  return mine
    ? [callout("dartWithPartner", { durationMs: 6000, values: { player: next?.name ?? "???" } })]
    : [callout("noDartOnYou", { durationMs: 6000 })];
}

function tetherWarning(tethers: readonly Member[], world: RuleContext["world"]) {
  if (tethers.length !== 2) {
    return [];
  }
  const tethered = tethers.some(({ id }) => world.player.matches(id));
  const candidates = tethered ? tethers : unmarkedParty(world, tethers);
  const other = candidates.find(({ id }) => !world.player.matches(id));
  const key = tethered ? "dartboardTether" : "dartboardStack";
  return [callout(key, { values: { player: other?.name ?? "???" } })];
}

export function staticeRules(idFor: ActionId): EncounterTriggers<State> {
  return [
    {
      id: "bulls-eye-collect",
      eventKind: "GainsEffect",
      match: dartEffect,
      updateState: ({ state, event }) => ({
        ...state,
        statice: {
          ...state.statice,
          darts: addMember(state.statice.darts, event.targetId, event.target),
        },
      }),
    },
    {
      id: "bulls-eye",
      eventKind: "GainsEffect",
      match: dartEffect,
      delayMs: ({ state }) => (state.statice.darts.length === 3 ? 0 : 500),
      condition: ({ state }) => !state.statice.pinwheeling,
      postRun: ({ state, world }) => {
        const { darts } = state.statice;
        return darts.length === 0
          ? {}
          : {
              state: { ...state, statice: { ...state.statice, darts: [] } },
              alerts: dartWarnings(darts, world),
            };
      },
    },
    {
      id: "missile-collect",
      eventKind: "Tether",
      match: missiles,
      updateState: ({ state, event }) => ({
        ...state,
        statice: {
          ...state.statice,
          missiles: addMember(state.statice.missiles, event.targetId, event.target),
        },
      }),
    },
    {
      id: "missile-tether",
      eventKind: "Tether",
      match: missiles,
      delayMs: ({ state }) => (state.statice.missiles.length === 2 ? 0 : 500),
      postRun: ({ state, world }) => {
        const { missiles: links } = state.statice;
        const mine = links.length === 2 && links.some(({ id }) => world.player.matches(id));
        return {
          state: { ...state, statice: { ...state.statice, missiles: [] } },
          alerts: mine ? [callout("missileSpread", { durationMs: 7000 })] : [],
        };
      },
    },
    {
      id: "claw-collect",
      eventKind: "Tether",
      match: claws,
      updateState: ({ state, event }) => ({
        ...state,
        statice: {
          ...state.statice,
          claws: addMember(state.statice.claws, event.targetId, event.target),
        },
      }),
    },
    {
      id: "claw-tether",
      eventKind: "Tether",
      match: claws,
      delayMs: ({ state }) => (state.statice.claws.length === 2 ? 0 : 500),
      postRun: ({ state, world }) => {
        const { claws: links } = state.statice;
        const mine = links.length === 2 && links.some(({ id }) => world.player.matches(id));
        return {
          state: { ...state, statice: { ...state.statice, claws: [] } },
          alerts: mine ? [callout("dodgeClawThenStack", { durationMs: 7000 })] : [],
        };
      },
    },
    {
      id: "burning-chains",
      eventKind: "GainsEffect",
      match: { effectId: "301" },
      condition: isYou,
      alert: callout("breakChains", { severity: "info" }),
    },
    {
      id: "pinwheeling-dartboard",
      eventKind: "StartsUsing",
      match: { abilityId: idFor("8CBC"), source },
      updateState: ({ state }) => ({ ...state, statice: { ...state.statice, pinwheeling: true } }),
    },
    {
      id: "dartboard-color",
      eventKind: "AddedCombatant",
      match: { npcNameId: "12507" },
      postRun: ({ state, event, world }) => {
        const alerts = dartPair(state.statice.darts, world);
        if (hasCoordinate(event.x) && hasCoordinate(event.y)) {
          const bearing = bearingRadians(center, { x: event.x, y: event.y });
          const wedge = bearing === undefined ? undefined : Math.floor((bearing * 6) / Math.PI);
          const color = wedge === undefined ? undefined : dartboardColors[wedge % 3];
          if (color !== undefined) {
            alerts.push({ messageKey: color, durationMs: 6000, severity: "info" });
          }
        }
        return { alerts };
      },
    },
    {
      id: "dartboard-tether-collect",
      eventKind: "headMarker",
      match: dartboardTether,
      condition: ({ state }) => state.statice.pinwheeling,
      updateState: ({ state, event }) => ({
        ...state,
        statice: {
          ...state.statice,
          tethers: addMember(state.statice.tethers, event.targetId, event.target),
        },
      }),
    },
    {
      id: "dartboard-tether",
      eventKind: "headMarker",
      match: dartboardTether,
      condition: ({ state }) => state.statice.pinwheeling,
      delayMs: ({ state }) => (state.statice.tethers.length === 2 ? 0 : 500),
      postRun: ({ state, world }) => ({
        state: { ...state, statice: { ...state.statice, tethers: [] } },
        alerts: tetherWarning(state.statice.tethers, world),
      }),
    },
  ];
}
