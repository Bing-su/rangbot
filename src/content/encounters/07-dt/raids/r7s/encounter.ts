import {
  type EncounterDefinition,
  type EncounterTriggers,
  callout,
  responses,
} from "$src/content/api";

type Move = "In" | "Out";
type Side = "left" | "right";
type State = {
  hits: number;
  seeds: string[];
  stone: Move | null;
  paired: number;
  sword: Side | null;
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
] as const;

export const encounter = {
  id: "dt-raid-r7s",
  zoneId: "4ED",
  initialState: () => ({ hits: 6, seeds: [], stone: null, paired: 0, sword: null }),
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
      postRun: ({ state }) => ({
        state: { ...state, hits: Math.min(state.hits + 1, 8) },
        alerts: [callout("brutal", { ...info, values: { count: state.hits } })],
      }),
    },
    {
      id: "brutal-impact-recovery",
      eventKind: "ActionEffect",
      match: { abilityId: ["A57C", "A59E"], source: boss },
      updateState: ({ state }) => ({ ...state, hits: Math.max(7, state.hits) }),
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
        const job = world.player.job();
        const role = job.kind === "available" ? job.definition?.combatRole : undefined;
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
      id: "impact",
      eventKind: "ActionEffect",
      match: { abilityId: "A56E", source: boss },
      condition: ({ state }) => state.hits < 8,
      suppressMs: 1000,
      alert: callout("healers"),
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
        const next = { ...state, stone: null, sword: null };
        if (event.abilityId === "A592" || event.abilityId === "A593") {
          return { state: next, alerts: [callout(wall)] };
        }
        if (state.sword === null) {
          return { state: next, alerts: [callout(state.paired <= 1 ? `${wall}.spread` : wall)] };
        }
        const left = inside === (state.sword === "left");
        const side = left ? "left" : "right";
        const followup = state.paired <= 1 ? "raidwide" : "lariat";
        return { state: next, alerts: [callout(`${wall}.${followup}.${side}`)] };
      },
    },
    {
      id: "vines-and-powerslam",
      eventKind: "StartsUsing",
      match: { abilityId: ["A587", "A59E"], source: boss },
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
      alert: callout("partner"),
    },
    {
      id: "paired-stoneringer",
      eventKind: "StartsUsing",
      match: { abilityId: ["A5A0", "A5A1"], source: boss },
      updateState: ({ event, state }) => ({
        ...state,
        paired: state.paired + 1,
        sword: event.abilityId === "A5A0" ? "left" : "right",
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
} satisfies EncounterDefinition<State>;
