import {
  type ActorReference,
  type EncounterDefinition,
  type EncounterTrigger,
  type RuleContext,
  callout,
  defineEncounter,
  isYou,
  onCast,
  responses,
} from "$src/content/api";

import { torchCallout, ventCallout } from "./positions";

const source = "Hephaistos";
const torchQueryTimeoutMs = 500;
type State = {
  vents: readonly ActorReference[];
  torches: readonly ActorReference[];
  torchWaveStartedAt: number | null;
};

function activeVents({ state, world }: Pick<RuleContext<"StartsUsing", State>, "state" | "world">) {
  return state.vents.filter((vent) => world.actor(vent.id).matchesReference(vent));
}

const cthonicVent = {
  id: "cthonic-vent",
  eventKind: "StartsUsing",
  match: { abilityId: "78F5", source: "Suneater" },
  suppressMs: 1000,
  capture: (context) => ({ vents: activeVents(context) }),
  guard: (context) => {
    const vents = activeVents(context);
    const { vents: captured } = context.capture;
    return (
      captured.length === vents.length &&
      captured.every((vent, index) => {
        const current = vents[index];
        return current?.id === vent.id && current.generation === vent.generation;
      })
    );
  },
  request: ({ capture, nowMs }) =>
    capture.vents.length === 2
      ? {
          actorIds: capture.vents.map(({ id }) => id),
          notBeforeMs: nowMs,
          maxAgeMs: 500,
          timeoutMs: 500,
        }
      : undefined,
  postRun: ({ query }) => {
    const alert = query?.kind === "positions" ? ventCallout(query.positions) : undefined;
    return alert === undefined ? { diagnostic: "insufficientEvidence" } : { alerts: [alert] };
  },
  task: { cancelOn: { triggerId: "finish-vent-wave" } },
} satisfies EncounterTrigger<State, { vents: readonly ActorReference[] }>;

export const encounter = defineEncounter({
  id: "ew-raid-p8n",
  zoneId: "43F",
  initialState: (): State => ({ vents: [], torches: [], torchWaveStartedAt: null }),
  triggers: [
    onCast("raidwide", { abilityId: ["7905", "78FE", "79AB"], source }, responses.aoe()),
    {
      id: "scorching-fang",
      eventKind: "StartsUsing",
      match: { abilityId: "78EE", source },
      alert: callout("global.sides"),
    },
    {
      id: "suns-pinion",
      eventKind: "StartsUsing",
      match: { abilityId: "78EF", source },
      suppressMs: 1000,
      alert: callout("goMiddle"),
    },
    onCast("flameviper", { abilityId: "7908", source }, responses.tankCleave()),
    {
      id: "petrifaction",
      eventKind: "StartsUsing",
      match: { abilityId: "78FC", source: "Gorgon" },
      suppressMs: 1000,
      alert: callout("global.lookAway", { severity: "info" }),
    },
    {
      id: "gorgon-add",
      eventKind: "ActionEffect",
      match: { abilityId: "78FC", source: "Gorgon" },
      suppressMs: 1000,
      alert: callout("global.killAdds", { severity: "info" }),
    },
    {
      id: "abyssal-fires",
      eventKind: "StartsUsing",
      match: { abilityId: "78F1", source },
      suppressMs: 1000,
      alert: callout("goMiddle"),
    },
    {
      id: "collect-vents",
      eventKind: "AddedCombatant",
      match: { npcNameId: "11404" },
      updateState: (context) => {
        const { state, event, world } = context;
        const vent = world.actor(event.id).reference;
        if (vent === null) {
          return state;
        }
        const vents = activeVents(context);
        if (vents.some(({ id }) => id === vent.id)) {
          return state;
        }
        return { ...state, vents: [...vents, vent] };
      },
    },
    cthonicVent,
    {
      id: "finish-vent-wave",
      eventKind: "ActionEffect",
      match: { abilityId: "78F6", source: "Suneater" },
    },
    {
      id: "clear-torches",
      eventKind: "StartsUsing",
      match: { abilityId: ["78F7", "71DE"], source },
      updateState: ({ state, nowMs }) => ({ ...state, torches: [], torchWaveStartedAt: nowMs }),
    },
    {
      id: "collect-torch",
      eventKind: "StartsUsing",
      match: { abilityId: "78F8", source },
      updateState: ({ state, event, world, nowMs }) => {
        const torch = world.actor(event.sourceId).reference;
        if (torch === null || state.torches.some(({ id }) => id === torch.id)) {
          return state;
        }
        return {
          ...state,
          torches: [...state.torches, torch],
          torchWaveStartedAt: state.torchWaveStartedAt ?? nowMs,
        };
      },
    },
    {
      id: "torch-flame",
      eventKind: "StartsUsing",
      match: { abilityId: "78F8", source },
      delayMs: 500,
      suppressMs: 1000,
      guard: ({ state, world }) =>
        state.torchWaveStartedAt !== null &&
        state.torches.length > 0 &&
        state.torches.every((torch) => world.actor(torch.id).matchesReference(torch)),
      request: ({ state }) =>
        state.torches.length > 0 && state.torchWaveStartedAt !== null
          ? {
              actorIds: state.torches.map(({ id }) => id),
              notBeforeMs: state.torchWaveStartedAt,
              maxAgeMs: 500,
              timeoutMs: torchQueryTimeoutMs,
            }
          : undefined,
      watch: {
        intervalMs: 100,
        timeoutMs: torchQueryTimeoutMs,
        // The engine verifies the requested IDs. A growing batch needs a new request.
        until: ({ query, state }) =>
          query?.kind === "positions" && query.positions.length === state.torches.length,
        onExpire: () => ({ diagnostic: "insufficientEvidence" }),
      },
      postRun: ({ query }) => {
        const alert = query?.kind === "positions" ? torchCallout(query.positions) : undefined;
        return alert === undefined ? { diagnostic: "insufficientEvidence" } : { alerts: [alert] };
      },
      task: { cancelOn: { triggerId: "clear-torches" } },
    },
    {
      id: "hemitheos-flare",
      eventKind: "StartsUsing",
      match: { abilityId: "7907", source },
      condition: isYou,
      response: responses.spread(),
    },
  ],
} satisfies EncounterDefinition<State>);
