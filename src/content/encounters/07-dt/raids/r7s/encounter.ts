import {
  type EncounterDefinition,
  type EncounterTriggers,
  type RuleContext,
  callout,
  defineEncounter,
  responses,
} from "$src/content/api";

type Move = "In" | "Out";
type Side = "left" | "right";
type State = {
  hits: number | null;
  seeds: string[];
  stone: Move | null;
  pairedPhase: "first" | "later" | null;
  pairedWeapons: { sword: Side; resolved: boolean } | null;
};

const boss = "Brute Abombinator";
const info = { severity: "info" } as const;
const pollen = ["05", "09", "0D", "11", "15", "19", "1D", "21"] as const;
const pollenNE = new Set(["05", "09", "15", "19"]);
const simple = [
  ["quarry", "A575", "quarry", "info"],
  ["glower", "A94C", "glower", "alert"],
  ["demolition", "A596", "tethers", "info"],
  ["slaminator", "A5AE", "tower", "info"],
  ["lariat-right", "A5A8", "lariatRight", "alert"],
  ["lariat-left", "A5AA", "lariatLeft", "alert"],
  ["powerslam", "A59E", "global.bigAoe", "alert"],
] as const;

function observeLaterWeapons({ state }: RuleContext<"StartsUsing" | "ActionEffect", State>) {
  return { ...state, pairedPhase: "later" as const, hits: 8 };
}

function observeFirstWeapons({ state }: RuleContext<"StartsUsing" | "ActionEffect", State>) {
  return {
    ...state,
    hits: Math.max(7, state.hits ?? 7),
    pairedPhase: state.pairedPhase ?? ("first" as const),
  };
}

export const encounter = defineEncounter({
  id: "dt-raid-r7s",
  zoneId: "4ED",
  initialState: () => ({
    hits: null,
    seeds: [],
    stone: null,
    pairedPhase: null,
    pairedWeapons: null,
  }),
  resetOn: [{ eventKind: "ActorControl", match: { command: "4000000F" } }],
  triggers: [
    ...simple.map(([id, abilityId, key, severity]): EncounterTriggers<State>[number] => ({
      id,
      eventKind: "StartsUsing",
      match: { abilityId, source: boss },
      alert: callout(key, { severity }),
    })),
    {
      id: "brutal-impact",
      eventKind: "StartsUsing",
      match: { abilityId: "A55B", source: boss },
      postRun: ({ state, world }) => {
        const hits = state.hits ?? (world.combatStart() === undefined ? null : 6);
        return {
          state: { ...state, hits: hits === null ? null : Math.min(hits + 1, 8) },
          alerts: [
            hits === null
              ? callout("global.aoe", info)
              : callout("brutal", { ...info, values: { count: hits } }),
          ],
        };
      },
    },
    {
      id: "first-weapons-cast",
      eventKind: "StartsUsing",
      match: { abilityId: ["A57C", "A59E"], source: boss },
      updateState: observeFirstWeapons,
    },
    {
      id: "brutal-impact-recovery",
      eventKind: "ActionEffect",
      match: { abilityId: ["A57C", "A59E"], source: boss },
      updateState: observeFirstWeapons,
    },
    {
      id: "later-weapons-cast",
      eventKind: "StartsUsing",
      match: { abilityId: ["A5B0", "A90A"], source: boss },
      updateState: observeLaterWeapons,
    },
    {
      id: "later-weapons-action",
      eventKind: "ActionEffect",
      match: { abilityId: ["A5B0", "A90A"], source: boss },
      updateState: observeLaterWeapons,
    },
    {
      id: "stoneringer",
      eventKind: "StartsUsing",
      match: { abilityId: ["A55D", "A55E", "A57F", "A580"], source: boss },
      postRun: ({ state, event }) => {
        const stone = event.abilityId === "A55D" || event.abilityId === "A57F" ? "Out" : "In";
        const later = event.abilityId === "A57F" || event.abilityId === "A580";
        return {
          state: { ...state, stone },
          alerts: [
            callout(later ? `later${stone}` : `move${stone}`, {
              ...info,
              durationMs: event.castTimeMs + 10000,
            }),
          ],
        };
      },
    },
    {
      id: "smash",
      eventKind: "StartsUsing",
      match: { abilityId: ["A55F", "A560"], source: boss },
      postRun: ({ event, state, world }) => {
        const role = world.player.role();
        const tank = role === "tank";
        const inside = tank === (event.abilityId === "A55F");
        const roleKey = tank ? "smashTank" : "smashParty";
        const key = role === undefined ? "smashUnknown" : roleKey;
        const values =
          role === undefined
            ? { stone: state.stone ?? "Unknown" }
            : { stone: state.stone ?? "Unknown", move: inside ? "In" : "Out" };
        return {
          state: { ...state, stone: null },
          alerts: [callout(key, { durationMs: event.castTimeMs + 2000, values })],
        };
      },
    },
    {
      id: "pollen",
      eventKind: "MapEffect",
      match: { location: pollen, flags: "00020001" },
      postRun: ({ event }) => ({
        alerts: [callout(pollenNE.has(event.location) ? "pollenNE" : "pollenNW", info)],
      }),
    },
    {
      id: "sinister-seeds",
      eventKind: "StartsUsing",
      match: { abilityId: "A56E", source: boss },
      condition: ({ event, state }) => !state.seeds.includes(event.targetId),
      postRun: ({ event, state, world }) => {
        const seeds = [...state.seeds, event.targetId];
        const complete = seeds.length === 4;
        const next = { ...state, seeds: complete ? [] : seeds };
        if (world.player.matches(event.targetId)) {
          return { state: next, alerts: [callout("seed", info)] };
        }
        if (complete && !seeds.some((id) => world.player.matches(id))) {
          return { state: next, alerts: [callout("puddles")] };
        }
        return { state: next };
      },
    },
    {
      id: "sinister-seeds-resolved",
      eventKind: "ActionEffect",
      match: { abilityId: "A56E", source: boss },
      condition: ({ state }) => state.seeds.length > 0,
      updateState: ({ state }) => ({ ...state, seeds: [] }),
    },
    {
      id: "impact",
      eventKind: "ActionEffect",
      match: { abilityId: "A56E", source: boss },
      condition: ({ state }) => state.hits !== null && state.hits < 8,
      suppressMs: 1000,
      alert: callout("global.healerGroups"),
    },
    {
      id: "explosion",
      eventKind: "StartsUsing",
      match: { abilityId: "A576", source: boss },
      suppressMs: 10000,
      postRun: ({ event }) => ({
        alerts: [callout("explosion", { durationMs: event.castTimeMs + 5000 })],
      }),
    },
    {
      id: "pulp",
      eventKind: "headMarker",
      match: { markerId: "00A1" },
      alert: callout("pulp", info),
      resolve: ({ event }) => ({ target: event.target }),
    },
    {
      id: "neo-bombarian",
      eventKind: "StartsUsing",
      match: { abilityId: "A57C", source: boss },
      postRun: ({ event }) => ({
        alerts: [callout("neo", { durationMs: event.castTimeMs, countdownMs: event.castTimeMs })],
      }),
    },
    {
      id: "brutish-swing",
      eventKind: "StartsUsing",
      match: { abilityId: ["A592", "A593", "A5A3", "A5A5"], source: boss },
      postRun: ({ state, event }) => {
        const inside = event.abilityId === "A593" || event.abilityId === "A5A5";
        const wall = inside ? "wallIn" : "wallOut";
        const weapons = state.pairedWeapons;
        const next = {
          ...state,
          stone: null,
          pairedWeapons: weapons === null ? null : { ...weapons, resolved: true },
        };
        if (event.abilityId === "A592" || event.abilityId === "A593") {
          return { state: next, alerts: [callout(wall)] };
        }
        if (weapons === null) {
          return { state: next, alerts: [callout(wall)] };
        }
        if (weapons.resolved) {
          return {
            state: next,
            alerts: [callout(state.pairedPhase === "first" ? `${wall}.spread` : wall)],
          };
        }
        const left = inside === (weapons.sword === "left");
        const side = left ? "left" : "right";
        const followup = state.pairedPhase === "first" ? "raidwide" : "lariat";
        return { state: next, alerts: [callout(`${wall}.${followup}.${side}`)] };
      },
    },
    {
      id: "revenge-of-the-vines",
      eventKind: "StartsUsing",
      match: { abilityId: "A587", source: boss },
      response: responses.bigAoe(),
    },
    {
      id: "thorny-tether",
      eventKind: "Tether",
      match: { id: "0152" },
      alert: callout("tankTether", info),
      resolve: ({ event }) => ({ target: event.target }),
    },
    {
      id: "flare",
      eventKind: "headMarker",
      match: { markerId: "0147" },
      postRun: ({ event, world }) => ({
        alerts: [callout(world.player.matches(event.targetId) ? "flare" : "avoidFlare")],
      }),
    },
    {
      id: "strange-seeds",
      eventKind: "StartsUsing",
      match: { abilityId: "A598", source: boss },
      condition: ({ event, world }) => world.player.matches(event.targetId),
      alert: callout("seed"),
    },
    {
      id: "tendrils",
      eventKind: "StartsUsing",
      match: { abilityId: ["A599", "A59A", "A59C", "A59D"], source: boss },
      suppressMs: 1000,
      alert: callout("tendrils", info),
    },
    {
      id: "killer-seeds",
      eventKind: "StartsUsing",
      match: { abilityId: "A59B", source: boss },
      suppressMs: 1000,
      alert: callout("global.stackWithPartner"),
    },
    {
      id: "paired-stoneringer",
      eventKind: "StartsUsing",
      match: { abilityId: ["A5A0", "A5A1"], source: boss },
      updateState: ({ event, state }) => ({
        ...state,
        // Every paired-weapon sequence follows the seven-hit Brutal Impact.
        hits: 8,
        pairedPhase: state.pairedWeapons?.resolved === true ? "later" : state.pairedPhase,
        pairedWeapons: { sword: event.abilityId === "A5A0" ? "left" : "right", resolved: false },
      }),
    },
    {
      id: "debris",
      eventKind: "StartsUsing",
      match: { abilityId: "A5B0", source: boss },
      condition: ({ world }) => {
        const job = world.player.job();
        const category = job.kind === "available" ? job.definition?.category : undefined;
        return (
          category === "healer" || category === "physicalRanged" || category === "magicalRanged"
        );
      },
      alert: callout("tethers", info),
    },
  ],
} satisfies EncounterDefinition<State>);
