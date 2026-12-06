import {
  type ActorReference,
  type EncounterTrigger,
  type Point2,
  type RuleContext,
  actionExecutionKey,
  beforeEffectExpires,
  callout,
  isYou,
  missingPositionRequest,
  positionEvidence,
} from "$src/content/api";
import { sortBy } from "es-toolkit";

const nophica = "Nophica";
const halone = "Halone";
const menphina = "Menphina";
const nymeia = "Nymeia";
const marchIds = ["DD2", "DD3", "DD4", "DD5"] as const;
const marchDirection = new Map([
  ["DD2", "Front"],
  ["DD3", "Back"],
  ["DD4", "Left"],
  ["DD5", "Right"],
]);
const spinnerEffects = ["D39", "D3A", "D3B", "D3C"] as const;
const spinnerMessage = new Map([
  ["D39", "lookAwayNymeia"],
  ["D3A", "lookTowardsNymeia"],
  ["D3B", "global.stopEverything"],
  ["D3C", "moveAround"],
]);
const spinnerPreview = new Map([
  ["D39", "awaySoon"],
  ["D3A", "towardsSoon"],
  ["D3B", "stopSoon"],
  ["D3C", "moveSoon"],
]);
const hydroCasts = ["7A3B", "7A3C", "7A3D"] as const;
const hydroPosition = { maxAgeMs: 2500 };
const hydroSides = ["N", "SW", "SE"] as const;
// The accelerated cast starts about eleven seconds after the other two casts.
const hydroConfirmationWindowMs = 15000;
const tetraCasts = ["7D46", "7D47", "7D48", "7D49"] as const;
const tetraMove = new Map<string, TetraMove>([
  ["7D46", "Out"],
  ["7D47", "In"],
  ["7D48", "Left"],
  ["7D49", "Right"],
]);
const tetraImpact = new Map<string, TetraMove>([
  ["7D4A", "In"],
  ["7D4B", "Out"],
  ["7D4C", "Left"],
  ["7D4D", "Right"],
]);
const frostCasts = ["7BD7", "7BD8", "7BD9", "7BDA"] as const;

type TetraMove = "Out" | "In" | "Left" | "Right";
type HydraCast = { actor: ActorReference; abilityId: string };
type HydroSide = (typeof hydroSides)[number];
type HydroRoute = readonly [HydroSide, HydroSide, HydroSide];
export type State = {
  march: { id: string; direction: string; endsMs: number } | null;
  spinner: string | null;
  hydro: readonly HydraCast[];
  hydroRepeatKnown: boolean;
  pendingHydro: { route: HydroRoute; expiresAtMs: number } | null;
  tetra: readonly TetraMove[];
  tetraResolved: boolean;
  tetraAction: string | null;
  iceDartUntil: number;
  claw: { side: "Left" | "Right"; atMs: number } | null;
  busters: Readonly<Record<string, boolean>>;
};

function useSpinner(state: Readonly<State>) {
  if (state.spinner === null) {
    return {};
  }
  return { state: { ...state, spinner: null }, alerts: [callout(state.spinner)] };
}

function hydroSide(position: Point2): HydroSide {
  if (position.y < -741) {
    return "N";
  }
  return position.x < 50 ? "SW" : "SE";
}

function hydroRoute(dirs: readonly HydroSide[]): HydroRoute | undefined {
  const [first, second, third] = dirs;
  if (first === undefined || second === undefined || new Set(dirs).size !== dirs.length) {
    return undefined;
  }
  if (third !== undefined) {
    return [first, second, third];
  }
  const accelerated = hydroSides.find((side) => !dirs.includes(side));
  return accelerated === undefined ? undefined : [accelerated, first, second];
}

function hydroWarning([first, second, third]: HydroRoute, durationMs = 18000) {
  return callout("hydrostasis", {
    severity: "info",
    durationMs,
    values: { first, second, third },
  });
}

export const nophicaMechanics = [
  {
    id: "floral-haze",
    eventKind: "GainsEffect",
    match: { effectId: marchIds },
    condition: isYou,
    updateState: ({ state, event, nowMs }) => {
      const direction = marchDirection.get(event.effectId);
      return direction === undefined
        ? state
        : { ...state, march: { id: event.effectId, direction, endsMs: nowMs + event.durationMs } };
    },
  },
  {
    id: "floral-haze-cleared",
    eventKind: "LosesEffect",
    match: { effectId: marchIds },
    condition: isYou,
    updateState: ({ state, event }) =>
      state.march?.id === event.effectId ? { ...state, march: null } : state,
  },
  {
    id: "giving-land",
    eventKind: "StartsUsing",
    match: { abilityId: ["801A", "8018"], source: nophica },
    postRun: ({ state, event, nowMs }) => {
      const out = event.abilityId === "801A";
      const { march } = state;
      const remaining = march === null ? 0 : march.endsMs - nowMs;
      let key = out ? "global.getOut" : "global.getIn";
      if (march !== null && remaining > 0 && remaining <= 10000) {
        key = `march${march.direction}${out ? "Out" : "In"}`;
      }
      return { alerts: [callout(key)] };
    },
  },
] satisfies readonly EncounterTrigger<State>[];

export const nymeiaMechanics = [
  {
    id: "spinner-preview",
    eventKind: "GainsEffect",
    match: { effectId: spinnerEffects },
    condition: isYou,
    suppressMs: 20000,
    postRun: ({ event }) => {
      const key = spinnerPreview.get(event.effectId);
      return key === undefined ? {} : { alerts: [callout(key, { severity: "info" })] };
    },
  },
  {
    id: "spinner",
    eventKind: "GainsEffect",
    match: { effectId: spinnerEffects },
    condition: isYou,
    suppressMs: 5000,
    updateState: ({ state, event }) => ({
      ...state,
      spinner: spinnerMessage.get(event.effectId) ?? null,
    }),
    delayMs: beforeEffectExpires(2000),
    task: { policy: "replacePending" },
    postRun: ({ state }) => useSpinner(state),
  },
  {
    id: "accelerated-spinner",
    eventKind: "Tether",
    match: { id: "00DF", target: "Althyk" },
    condition: ({ world, event }) => world.player.matches(event.sourceId),
    delayMs: 11500,
    task: { policy: "replacePending", cancelOn: { triggerId: "spinner" } },
    postRun: ({ state }) => useSpinner(state),
  },
  {
    id: "start-hydrostasis",
    eventKind: "ActionEffect",
    match: { abilityId: "7A3A", source: nymeia },
    updateState: ({ state }) => ({ ...state, hydro: [], pendingHydro: null }),
  },
  {
    id: "collect-hydrostasis",
    eventKind: "StartsUsing",
    match: { abilityId: hydroCasts, source: nymeia },
    updateState: ({ state, event, world }) => {
      const actor = world.actor(event.sourceId).reference;
      if (actor === null || state.hydro.some(({ actor: known }) => actor.id === known.id)) {
        return state;
      }
      return { ...state, hydro: [...state.hydro, { actor, abilityId: event.abilityId }] };
    },
  },
  {
    id: "hydrostasis",
    eventKind: "StartsUsing",
    match: { abilityId: hydroCasts, source: nymeia },
    delayMs: 1500,
    suppressMs: 20000,
    request: ({ state, world }) =>
      missingPositionRequest(
        world,
        state.hydro.map(({ actor }) => actor),
        hydroPosition,
        {
          maxAgeMs: 500,
          timeoutMs: 700,
        },
      ),
    postRun: ({ state, world, query, nowMs }) => {
      const ordered = sortBy(state.hydro, [(cast) => cast.abilityId]);
      const next = { ...state, hydro: [], pendingHydro: null };
      const [firstCast, secondCast, thirdCast] = ordered;
      if (
        firstCast?.abilityId !== "7A3B" ||
        secondCast?.abilityId !== "7A3C" ||
        (ordered.length !== 2 && (ordered.length !== 3 || thirdCast?.abilityId !== "7A3D"))
      ) {
        return { state: next, diagnostic: "insufficientEvidence" };
      }
      const dirs: HydroSide[] = [];
      for (const { actor } of ordered) {
        const p = positionEvidence(world, actor, hydroPosition, query);
        if (p === undefined) {
          return { state: next, diagnostic: "insufficientEvidence" };
        }
        dirs.push(hydroSide(p));
      }
      const route = hydroRoute(dirs);
      if (route === undefined) {
        return { state: next, diagnostic: "insufficientEvidence" };
      }
      // The opening has three casts. If it was missed, the accelerated cast confirms a repeat.
      if (ordered.length === 2 && !state.hydroRepeatKnown) {
        return {
          state: {
            ...next,
            pendingHydro: { route, expiresAtMs: nowMs + hydroConfirmationWindowMs },
          },
        };
      }
      return { state: { ...next, hydroRepeatKnown: true }, alerts: [hydroWarning(route)] };
    },
  },
  {
    id: "accelerated-hydrostasis",
    eventKind: "StartsUsing",
    match: { abilityId: "7A3E", source: nymeia },
    postRun: ({ state, nowMs }) => {
      const pending = state.pendingHydro;
      const next = { ...state, hydroRepeatKnown: true, pendingHydro: null };
      if (pending === null || nowMs >= pending.expiresAtMs) {
        return { state: next };
      }
      // Guidance for the remaining knockbacks should not outlast the repeat.
      return { state: next, alerts: [hydroWarning(pending.route, 8000)] };
    },
  },
  {
    id: "hydrostasis-opening-impact",
    eventKind: "ActionEffect",
    match: { abilityId: "7A3D", source: nymeia },
    updateState: ({ state }) => ({ ...state, hydroRepeatKnown: true, pendingHydro: null }),
  },
] satisfies readonly EncounterTrigger<State>[];

function tetraKey(move: TetraMove): string {
  return `tetra.${move}`;
}

export const haloneMechanics = [
  {
    id: "tetrapagos-reset",
    eventKind: "StartsUsing",
    match: { abilityId: ["7D45", "7D59"], source: halone },
    updateState: ({ state }) => ({ ...state, tetra: [], tetraResolved: false, tetraAction: null }),
  },
  {
    id: "tetrapagos-preview",
    eventKind: "StartsUsing",
    match: { abilityId: tetraCasts, source: halone },
    postRun: ({ state, event }) => {
      const move = tetraMove.get(event.abilityId);
      if (move === undefined || state.tetraResolved) {
        return {};
      }
      const tetra = [...state.tetra, move];
      const [first, second, third, fourth] = tetra;
      const complete =
        first !== undefined && second !== undefined && third !== undefined && fourth !== undefined;
      const alerts = [];
      if (tetra.length === 1) {
        alerts.push(callout(tetraKey(move), { severity: "info", durationMs: 7000 }));
      }
      if (complete) {
        alerts.push(
          callout("tetraRoute", {
            durationMs: 7500,
            speechKey: undefined,
            values: { first, second, third, fourth },
          }),
        );
      }
      return { state: { ...state, tetra, tetraResolved: complete }, alerts };
    },
  },
  {
    id: "tetrapagos-followup",
    eventKind: "ActionEffect",
    match: { abilityId: ["7D4A", "7D4B", "7D4C", "7D4D"], source: halone },
    condition: ({ state, event }) =>
      state.tetraResolved && state.tetraAction !== actionExecutionKey(event),
    postRun: ({ state, event }) => {
      const resolved = tetraImpact.get(event.abilityId);
      const index = resolved === undefined ? -1 : state.tetra.indexOf(resolved);
      if (index < 0) {
        return {};
      }
      const tetra = state.tetra.slice(index + 1);
      const [move] = tetra;
      return {
        state: { ...state, tetra, tetraAction: actionExecutionKey(event) },
        alerts:
          move === undefined
            ? []
            : [callout(tetraKey(move), { severity: "info", durationMs: 1500 })],
      };
    },
  },
  {
    id: "ice-dart",
    eventKind: "StartsUsing",
    match: { abilityId: "7D66", source: halone },
    condition: isYou,
    updateState: ({ state, nowMs }) => ({ ...state, iceDartUntil: nowMs + 10000 }),
    alert: callout("global.spread"),
  },
  {
    id: "ice-rondel",
    eventKind: "StartsUsing",
    match: { abilityId: "7D67", source: halone },
    condition: ({ state, nowMs }) => nowMs >= state.iceDartUntil,
    delayMs: 500,
    guard: ({ state, nowMs }) => nowMs >= state.iceDartUntil,
    postRun: ({ event }) => ({
      alerts: [
        event.target === ""
          ? callout("global.stackMarker")
          : callout("global.stackOnPlayer", { values: { player: event.target } }),
      ],
    }),
  },
] satisfies readonly EncounterTrigger<State>[];

function attachedFrost({ state, event, nowMs }: RuleContext<"StartsUsing", State>) {
  const { claw } = state;
  if (claw === null || nowMs - claw.atMs >= 10000) {
    return { diagnostic: "insufficientEvidence" as const };
  }
  const safeSide = claw.side === "Left" ? "Right" : "Left";
  const safeEnd = event.abilityId === "7BD7" || event.abilityId === "7BD8" ? "Back" : "Front";
  return { state: { ...state, claw: null }, alerts: [callout(`frost${safeEnd}${safeSide}`)] };
}

export const menphinaMechanics = [
  {
    id: "waxing-claw",
    eventKind: "StartsUsing",
    match: { abilityId: ["7BE0", "7BE1"], source: menphina },
    updateState: ({ state, event, nowMs }) => ({
      ...state,
      claw: { side: event.abilityId === "7BE0" ? "Right" : "Left", atMs: nowMs },
    }),
  },
  {
    id: "attached-midnight-frost",
    eventKind: "StartsUsing",
    match: { abilityId: frostCasts, source: menphina },
    delayMs: 300,
    postRun: attachedFrost,
  },
] satisfies readonly EncounterTrigger<State>[];
