import { type EncounterTriggers, callout, produce } from "$src/content/api";
import { hasCoordinate } from "$src/content/geometry";

import { solveMana, sphereTypes } from "./mana-model";
import type { State } from "./state";

export const manaTriggers = [
  {
    id: "mana-spheres",
    eventGroup: "manaSpheres",
    events: {
      AddedCombatant: {
        match: { name: "Mana Sphere" },
        updateState: ({ event, state, world }) => {
          const id = world.actor(event.id).id;
          const element = sphereTypes.get(event.npcBaseId);
          if (id === undefined || element === undefined) {
            return state;
          }
          return {
            ...state,
            mana: {
              ...state.mana,
              spheres: { ...state.mana.spheres, [id]: { element, point: null } },
            },
          };
        },
      },
      AbilityExtra: {
        match: { id: "B4FD" },
        postRun: ({ event, state, world }) => {
          const id = world.actor(event.sourceId).id;
          const sphere = id === undefined ? undefined : state.mana.spheres[id];
          if (
            id === undefined ||
            sphere === undefined ||
            !hasCoordinate(event.x) ||
            !hasCoordinate(event.y)
          ) {
            return { diagnostic: "insufficientEvidence" };
          }
          const spheres = {
            ...state.mana.spheres,
            [id]: { ...sphere, point: { x: event.x, y: event.y } },
          };
          const plan = state.mana.plan ?? solveMana(spheres) ?? null;
          return { state: { ...state, mana: { spheres, plan } } };
        },
      },
      RemovedCombatant: {
        condition: ({ event, state, world }) => {
          const id = world.actor(event.id).id;
          return id !== undefined && state.mana.spheres[id] !== undefined;
        },
        updateState: ({ event, state, world }) =>
          produce(state, (draft) => {
            const id = world.actor(event.id).id;
            if (id !== undefined) {
              Reflect.deleteProperty(draft.mana.spheres, id);
            }
          }),
      },
    },
  },
  {
    id: "black-hole-shapes",
    eventKind: "ActionEffect",
    match: { abilityId: "B4FD", source: "Mana Sphere" },
    delayMs: 200,
    suppressMs: 9999000,
    postRun: ({ state }) => {
      const mutation = state.mutation;
      if (mutation === null) {
        return { diagnostic: "insufficientEvidence" };
      }
      const plan = state.mana.plan;
      return {
        alerts: [
          callout(`manaShapes${mutation}${plan === null ? "" : "Plan"}`, {
            severity: "info",
            durationMs: 8300,
            values:
              plan === null
                ? {}
                : {
                    popSide: plan.popSide,
                    blackHole: plan.blackHole,
                    firstElement: plan.elements[0],
                    secondElement: plan.elements[1],
                  },
          }),
        ],
      };
    },
  },
  {
    id: "first-black-hole",
    eventKind: "ActionEffect",
    match: { abilityId: "B507", source: "Lindwurm" },
    suppressMs: 9999000,
    postRun: ({ state }) =>
      state.mutation === null
        ? { diagnostic: "insufficientEvidence" }
        : {
            alerts: [
              callout(`manaBlackHole${state.mutation}${state.mana.plan === null ? "" : "Plan"}`, {
                durationMs: 15000,
                values: { blackHole: state.mana.plan?.blackHole ?? "unknown" },
              }),
            ],
          },
  },
  {
    id: "blood-wakening-followup",
    eventKind: "ActionEffect",
    match: { abilityId: ["B501", "B502", "B503", "B504"], source: "Lindwurm" },
    suppressMs: 9999000,
    postRun: ({ state }) => {
      const hole = state.mana.plan?.blackHole;
      return {
        alerts: [
          callout(hole === undefined ? "manaMove" : "manaMovePlan", {
            values: { next: hole === "E" ? "W" : "E" },
          }),
        ],
      };
    },
  },
  {
    id: "netherworld-near-far",
    eventKind: "StartsUsing",
    match: { abilityId: ["B52B", "B52C"], source: "Lindwurm" },
    postRun: ({ event, state }) => {
      if (state.mutation === null) {
        return { diagnostic: "insufficientEvidence" };
      }
      const key = `manaNetherworld${state.mutation}${event.abilityId === "B52B" ? "Near" : "Far"}`;
      return { alerts: [callout(key, { speechKey: `${key}Speech` })] };
    },
  },
] satisfies EncounterTriggers<
  State,
  { manaSpheres: "AddedCombatant" | "AbilityExtra" | "RemovedCombatant" }
>;
