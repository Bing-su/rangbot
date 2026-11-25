import {
  type EncounterTrigger,
  type EncounterTriggers,
  type RuleContext,
  callout,
} from "$src/content/api";
import type { State } from "$src/content/encounters/07-dt/eureka/occult-crescent-south-horn/state";

export const starsTrio = ["Phobos", "Nereid", "Triton"] as const;
type Target = { id: string; name: string };
type Volley = "slice" | "combined";
export type StarsTargets = {
  volley: Volley;
  slice: Target[];
  fire: Record<string, Target>;
};

export function initialStarsTargets(): StarsTargets {
  return { volley: "slice", slice: [], fire: {} };
}

function hasLocalTarget(targets: readonly Target[], world: RuleContext["world"]): boolean {
  return targets.some(({ id }) => world.player.matches(id));
}

function targetNames(targets: readonly Target[]) {
  const [first, second, third] = targets;
  if (first === undefined || second === undefined || third === undefined) {
    return undefined;
  }
  return { first: first.name, second: second.name, third: third.name };
}

const combinedFire = {
  id: "dead-stars-firestrike-with-cleaves",
  eventKind: "ActionEffect",
  match: { source: [...starsTrio, "Frozen Phobos"], abilityId: "A607" },
  condition: ({ event, state }) =>
    state.starTargets.volley !== "combined" ||
    !Object.hasOwn(state.starTargets.fire, event.sourceId),
  updateState: ({ event, state }) => {
    const fire = state.starTargets.volley === "combined" ? { ...state.starTargets.fire } : {};
    fire[event.sourceId] = { id: event.targetId, name: event.target };
    return {
      ...state,
      starTargets: {
        ...state.starTargets,
        volley: "combined",
        fire,
      },
    };
  },
  capture: ({ state }) => ({ complete: Object.keys(state.starTargets.fire).length === 3 }),
  delayMs: 100,
  postRun: ({ capture, state, world }) => {
    if (!capture.complete || state.starTargets.volley !== "combined") {
      return undefined;
    }
    const strikes = Object.values(state.starTargets.fire);
    const values = targetNames(strikes);
    if (values === undefined) {
      return undefined;
    }
    if (hasLocalTarget(strikes, world)) {
      return { alerts: [callout("starsLineStackAvoidCleave")] };
    }
    return hasLocalTarget(state.starTargets.slice, world)
      ? undefined
      : { alerts: [callout("starsLineStacks", { severity: "info", values })] };
  },
} satisfies EncounterTrigger<State, { complete: boolean }>;

export const starTargetTriggers = [
  {
    id: "dead-stars-slice-and-strike-start",
    eventKind: "StartsUsing",
    match: { source: [...starsTrio, "Frozen Phobos"], abilityId: "A605" },
    condition: ({ state }) => state.starTargets.volley !== "combined",
    updateState: ({ state }) => ({
      ...state,
      starTargets: { volley: "combined", slice: [], fire: {} },
    }),
  },
  {
    id: "dead-stars-slice-mark",
    eventKind: "headMarker",
    match: { markerId: "01D7" },
    condition: ({ event, state }) =>
      !state.starTargets.slice.some(({ id }) => id === event.targetId) &&
      state.starTargets.slice.length < 3,
    postRun: ({ event, state, world }) => {
      const targets = state.starTargets;
      const slice = [...targets.slice, { id: event.targetId, name: event.target }];
      const next = { ...state, starTargets: { ...targets, slice } };
      const values = targetNames(slice);
      if (values === undefined) {
        return { state: next };
      }
      if (hasLocalTarget(slice, world)) {
        const key =
          targets.volley === "slice" ? "global.tankCleaveOnYou" : "starsCleaveAvoidLineStack";
        return { state: next, alerts: [callout(key)] };
      }
      return targets.volley === "combined"
        ? { state: next }
        : { state: next, alerts: [callout("starsCleaves", { severity: "info", values })] };
    },
  },
  {
    id: "dead-stars-cleave-resolved",
    eventKind: "ActionEffect",
    match: { source: starsTrio, abilityId: "A602" },
    condition: ({ state }) => state.starTargets.volley === "slice",
    updateState: ({ state }) => ({
      ...state,
      starTargets: { ...state.starTargets, slice: [] },
    }),
  },
  {
    id: "dead-stars-firestrike",
    eventKind: "ActionEffect",
    match: { source: starsTrio, abilityId: "A604" },
    condition: ({ event, state }) => !Object.hasOwn(state.starTargets.fire, event.sourceId),
    postRun: ({ event, state, world }) => {
      const fire = {
        ...state.starTargets.fire,
        [event.sourceId]: { id: event.targetId, name: event.target },
      };
      const next = { ...state, starTargets: { ...state.starTargets, fire } };
      const strikes = Object.values(fire);
      const values = targetNames(strikes);
      if (values === undefined) {
        return { state: next };
      }
      const alert = hasLocalTarget(strikes, world)
        ? callout("starsLineStackOnYou")
        : callout("starsLineStacks", { severity: "info", values });
      return { state: next, alerts: [alert] };
    },
  },
  combinedFire,
] satisfies EncounterTriggers<State>;
