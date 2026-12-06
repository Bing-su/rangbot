import {
  type EncounterTrigger,
  type EncounterTriggers,
  actionExecutionKey,
  callout,
  onCast,
  responses,
} from "$src/content/api";

type Route = "unconfirmed" | "pump" | "no-pump" | "intake" | "boulder" | "leak" | "no-leak";
type Barrel = "blue" | "boulders" | "handled";
type BarrelPattern = { opening: readonly Barrel[]; cycle: readonly Barrel[] };
const patterns = {
  unconfirmed: { opening: ["blue", "blue"], cycle: [] },
  pump: {
    opening: ["blue", "blue", "handled", "handled"],
    cycle: ["handled", "blue", "handled", "handled"],
  },
  "no-pump": { opening: ["blue", "blue", "handled"], cycle: ["handled", "handled"] },
  intake: {
    opening: ["blue", "blue", "handled", "handled"],
    cycle: ["blue", "handled", "handled", "handled"],
  },
  boulder: {
    opening: ["blue", "blue", "boulders", "handled"],
    cycle: ["handled", "blue", "boulders", "handled"],
  },
  leak: { opening: ["blue", "blue", "handled"], cycle: ["blue", "handled", "handled"] },
  "no-leak": { opening: ["blue", "blue", "handled"], cycle: ["handled", "handled"] },
} satisfies Record<Route, BarrelPattern>;

export type State = {
  route: Route;
  catapults: number;
  barrelsUntilMs: number;
  catapultCastPending: boolean;
  lastCatapultEffect: string | null;
  seal: number;
};
export const initialState = (): State => ({
  route: "unconfirmed",
  catapults: 0,
  barrelsUntilMs: 0,
  catapultCastPending: false,
  lastCatapultEffect: null,
  seal: 0,
});

function barrelWarning(route: Route, catapults: number) {
  const { opening, cycle } = patterns[route];
  const mech =
    catapults < opening.length
      ? opening[catapults]
      : cycle[(catapults - opening.length) % cycle.length];
  if (mech === "blue") {
    return callout("standOnBlue", { severity: "info" });
  }
  if (mech === "boulders") {
    return callout("avoidBoulders", { severity: "info" });
  }
  return undefined;
}

const geryon = "Geryon the Steer";
const sealRoutes = new Map<string, Route>([
  ["1068", "pump"],
  ["1070", "unconfirmed"],
  ["106D", "no-leak"],
]);

export const geryonTriggers = [
  {
    id: "geryon-seal",
    eventKind: "SystemLogMessage",
    match: { id: "7DC", param1: ["1068", "1070", "106D"] },
    updateState: ({ state, event }) => ({
      ...initialState(),
      route: sealRoutes.get(event.param1) ?? "unconfirmed",
      seal: state.seal + 1,
    }),
  },
  {
    id: "geryon-no-pump",
    eventKind: "StartsUsing",
    match: { abilityId: "74D6", source: geryon },
    updateState: ({ state }) => ({ ...state, route: "no-pump" }),
  },
  {
    id: "geryon-intake",
    eventKind: "MapEffect",
    match: { flags: "00020001", location: "09" },
    updateState: ({ state }) => ({ ...state, route: "intake" }),
  },
  {
    id: "geryon-boulder",
    eventKind: "MapEffect",
    match: { flags: "20000004", location: "0A" },
    updateState: ({ state }) => ({ ...state, route: "boulder" }),
  },
  {
    id: "geryon-leak",
    eventKind: "ActionEffect",
    match: { abilityId: "74D8", source: geryon },
    updateState: ({ state }) => ({ ...state, route: "leak" }),
  },
  {
    id: "geryon-route-effect-fallback",
    eventKind: "ActionEffect",
    match: { abilityId: ["74D9", "74DA"], source: geryon },
    condition: ({ state }) => state.route === "unconfirmed",
    updateState: ({ state, event }) => ({
      ...state,
      route: event.abilityId === "74D9" ? "intake" : "boulder",
    }),
  },
  onCast("colossal-strike", { abilityId: "74CF", source: geryon }, responses.tankBuster()),
  onCast("subterranean-shudder", { abilityId: "74D2", source: geryon }, responses.aoe()),
  {
    id: "exploding-catapult",
    eventKind: "StartsUsing",
    match: { abilityId: "74C7", source: geryon },
    response: responses.aoe(),
  },
  {
    id: "catapult-barrels",
    eventKind: "StartsUsing",
    match: { abilityId: "74C7", source: geryon },
    updateState: ({ state, nowMs }) => ({
      ...state,
      catapults: state.catapults + 1,
      barrelsUntilMs: nowMs + 17000,
      catapultCastPending: true,
    }),
    capture: ({ state }) => ({ seal: state.seal, index: state.catapults - 1 }),
    guard: ({ capture, state }) => capture.seal === state.seal,
    delayMs: 6500,
    postRun: ({ capture, state }) => {
      const warning = barrelWarning(state.route, capture.index);
      return { alerts: warning === undefined ? [] : [warning] };
    },
  } satisfies EncounterTrigger<State, { seal: number; index: number }>,
  {
    id: "catapult-effect",
    eventKind: "ActionEffect",
    match: { abilityId: "74C7", source: geryon },
    updateState: ({ state, event, nowMs }) => {
      const action = actionExecutionKey(event);
      if (action === state.lastCatapultEffect) {
        return state;
      }
      // The effect belongs to the counted cast while its barrel window is open.
      const counted = state.catapultCastPending && nowMs <= state.barrelsUntilMs;
      return {
        ...state,
        catapults: state.catapults + (counted ? 0 : 1),
        catapultCastPending: false,
        lastCatapultEffect: action,
      };
    },
  },
  onCast("shockwave", { abilityId: "74CE", source: geryon }, responses.knockback()),
  {
    id: "runaway-runoff",
    eventKind: "StartsUsing",
    match: { abilityId: "74D7", source: geryon },
    delayMs: 3000,
    alert: callout("knockbackOntoBlue"),
  },
  {
    id: "colossal-swing",
    eventKind: "StartsUsing",
    match: { abilityId: "74D1", source: geryon },
    postRun: ({ nowMs, state }) => ({
      alerts: [callout(nowMs < state.barrelsUntilMs ? "behindOnBlue" : "global.getBehind")],
    }),
  },
  onCast("colossal-launch", { abilityId: "74C8", source: geryon }, callout("standOnRed")),
  onCast(
    "colossal-charge-left",
    { abilityId: "74CD", source: geryon },
    callout("rightBlue", { severity: "info" }),
  ),
  onCast(
    "colossal-charge-right",
    { abilityId: "74CC", source: geryon },
    callout("leftBlue", { severity: "info" }),
  ),
  onCast(
    "gigantomill-left",
    { abilityId: "74CA", source: geryon },
    responses.goLeft({ severity: "info" }),
  ),
  onCast(
    "gigantomill-right",
    { abilityId: "74C9", source: geryon },
    responses.goRight({ severity: "info" }),
  ),
] satisfies EncounterTriggers<State>;
