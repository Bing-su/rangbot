import {
  type Direction8,
  type EncounterDefinition,
  type RuleContext,
  beforeCastEnds,
  callout,
  direction8,
  headingBearingRadians,
  isYou,
  responses,
} from "$src/content/api";

import { arenaSplitTriggers } from "./arena-split";
import { r11sSettings, readR11sOptions } from "./settings";
import { type State, initialState } from "./state";
import { weaponTriggers } from "./weapons";

function dominationDanger(vertical: boolean, x: number, y: number): Direction8 | null {
  if (vertical) {
    if (x < 95) {
      return "W";
    }
    if (x > 105) {
      return "E";
    }
  } else {
    if (y < 95) {
      return "N";
    }
    if (y > 105) {
      return "S";
    }
  }
  return null;
}

const phaseActions: Readonly<Record<string, State["phase"]>> = {
  B43F: "arenaSplit",
  B448: "avalanche",
  B452: "ecliptic",
};
const phaseOrder: readonly State["phase"][] = ["one", "arenaSplit", "avalanche", "ecliptic"];
function observePhase({ event, state }: RuleContext<"StartsUsing" | "ActionEffect", State>) {
  const phase = phaseActions[event.abilityId];
  // These transitions occur once per pull; a delayed duplicate must not move progress backward.
  return phase === undefined || phaseOrder.indexOf(phase) <= phaseOrder.indexOf(state.phase)
    ? state
    : {
        ...state,
        phase,
        tethers: [],
        heartbreakerKnown:
          state.heartbreakerKnown || (phase === "ecliptic" && state.heartbreakerCount === 0),
      };
}

function fireballPosition({ state, world }: RuleContext<"StartsUsing", State>) {
  if (state.phase !== "ecliptic" || world.player.id === undefined) {
    return "";
  }
  if (state.tethers.includes(world.player.id)) {
    return "Behind";
  }
  // Only the complete set of four tether targets proves a player was not tethered.
  return state.tethers.length === 4 ? "Front" : "";
}

export const encounter = {
  id: "dt-raid-r11s",
  zoneId: "52D",
  settings: r11sSettings,
  initialState,
  resetOn: [{ eventKind: "ActorControl", match: { command: "4000000F" } }],
  triggers: [
    {
      id: "phase-tracker",
      eventGroup: "phaseTransition",
      match: { abilityId: ["B43F", "B448", "B452"], source: "The Tyrant" },
      events: {
        StartsUsing: { updateState: observePhase },
        ActionEffect: { updateState: observePhase },
      },
    },
    ...weaponTriggers,
    ...arenaSplitTriggers,
    {
      id: "crown-of-arcadia",
      eventKind: "StartsUsing",
      match: { abilityId: "B406", source: "The Tyrant" },
      response: responses.bigAoe(),
    },
    {
      id: "raw-steel-axe",
      eventKind: "StartsUsing",
      match: { abilityId: "B422" },
      alert: callout("rawSteelAxe", { severity: "info" }),
    },
    {
      id: "raw-steel-scythe",
      eventKind: "StartsUsing",
      match: { abilityId: "B423" },
      alert: callout("rawSteelScythe", { severity: "info" }),
    },
    {
      id: "void-stardust",
      eventKind: "StartsUsing",
      match: { abilityId: "B412", source: "The Tyrant" },
      alert: callout("baitPuddles", { severity: "info" }),
    },
    {
      id: "comet-spread-collect",
      eventKind: "headMarker",
      match: { markerId: "008B" },
      suppressMs: 1000,
      updateState: ({ state }) => ({ ...state, voidStardust: state.voidStardust ?? "spread" }),
    },
    {
      id: "comet-spread",
      eventKind: "headMarker",
      match: { markerId: "008B" },
      condition: ({ event, world }) => world.player.matches(event.targetId),
      response: responses.spread(),
    },
    {
      id: "crushing-comet-collect",
      eventKind: "StartsUsing",
      match: { abilityId: "B415", source: "The Tyrant" },
      updateState: ({ state }) => ({ ...state, voidStardust: state.voidStardust ?? "stack" }),
    },
    {
      id: "crushing-comet",
      eventKind: "StartsUsing",
      match: { abilityId: "B415", source: "The Tyrant" },
      response: responses.stack(),
    },
    {
      id: "assault-evolved-count",
      eventKind: "StartsUsing",
      match: { abilityId: ["B418", "B419", "B41A"], source: "The Tyrant" },
      condition: ({ state }) => state.voidStardust !== null,
      updateState: ({ state }) => ({
        ...state,
        assaultEvolvedCount: state.assaultEvolvedCount + 1,
      }),
    },
    {
      id: "void-stardust-end",
      eventKind: "StartsUsing",
      match: { abilityId: ["B418", "B419", "B41A"], source: "The Tyrant" },
      condition: ({ state }) => state.assaultEvolvedCount === 3,
      delayMs: ({ event }) => event.castTimeMs,
      suppressMs: 1000,
      postRun: ({ state }) => ({
        alerts: [
          callout(state.voidStardust === "spread" ? "puddlesThenStack" : "puddlesThenSpread", {
            severity: "info",
          }),
        ],
      }),
    },
    {
      id: "dance-of-domination",
      eventKind: "StartsUsing",
      match: { abilityId: "B7BB", source: "The Tyrant" },
      delayMs: 3700,
      alert: callout("danceAoe", { severity: "info", durationMs: 5000 }),
    },
    {
      id: "dance-safe-spots",
      eventKind: "StartsUsingExtra",
      match: { id: "B7BC" },
      postRun: ({ event, state }) => {
        const heading = direction8(headingBearingRadians(event.heading));
        if (heading.length !== 1 || state.domination.safe.length === 0) {
          return {};
        }
        const vertical = heading === "N" || heading === "S";
        const danger = dominationDanger(vertical, event.x, event.y);
        const safe = state.domination.safe.filter((direction) => direction !== danger);
        const domination = {
          vertical: state.domination.vertical + (vertical ? 1 : 0),
          horizontal: state.domination.horizontal + (vertical ? 0 : 1),
          safe,
        };
        const direction = safe[0];
        if (safe.length !== 1 || direction === undefined) {
          return { state: { ...state, domination } };
        }
        let key: string | undefined;
        if (domination.vertical === 1) {
          key = "danceNorthSouth";
        } else if (domination.horizontal === 1) {
          key = "danceEastWest";
        }
        return {
          state: { ...state, domination: { ...domination, safe: [] } },
          ...(key === undefined
            ? { diagnostic: "insufficientEvidence" as const }
            : { alerts: [callout(key, { severity: "info", values: { direction } })] }),
        };
      },
    },
    {
      id: "charybdistopia",
      eventKind: "StartsUsing",
      match: { abilityId: "B425", source: "The Tyrant" },
      alert: callout("hpTo1", { severity: "info" }),
    },
    {
      id: "maelstrom-count",
      eventKind: "AddedCombatant",
      match: { name: "Maelstrom" },
      updateState: ({ state }) => ({ ...state, maelstromCount: state.maelstromCount + 1 }),
      postRun: ({ state }) =>
        state.maelstromCount === 4 ? { alerts: [callout("baitGust", { severity: "info" })] } : {},
    },
    {
      id: "one-and-only",
      eventKind: "StartsUsing",
      match: { abilityId: "B429", source: "The Tyrant" },
      response: responses.bigAoe({ durationMs: 6000 }),
    },
    {
      id: "great-wall-of-fire",
      eventKind: "StartsUsing",
      match: { abilityId: "B42B", source: "The Tyrant" },
      alert: callout("sharedTankbuster", { severity: "info" }),
    },
    {
      id: "fire-and-fury",
      eventKind: "StartsUsing",
      match: { abilityId: "B42F", source: "The Tyrant" },
      alert: callout("goSides"),
    },
    {
      id: "meteor",
      eventKind: "headMarker",
      match: { markerId: "00F4" },
      condition: ({ event, state, world }) =>
        state.phase === "one" && world.player.matches(event.targetId),
      updateState: ({ state }) => ({ ...state, hasMeteor: true }),
      alert: callout("meteorOnYou", { severity: "alarm" }),
    },
    {
      id: "fireball-count",
      eventKind: "headMarker",
      match: { markerId: "020D" },
      updateState: ({ state }) => ({ ...state, fireballCount: state.fireballCount + 1 }),
    },
    {
      id: "fearsome-fireball",
      eventKind: "headMarker",
      match: { markerId: "020D" },
      condition: ({ state }) => !state.hasMeteor,
      delayMs: 100,
      postRun: ({ state, world }) => {
        const job = world.player.job();
        const tank = world.player.isRole("tank");
        if (job.kind !== "available" || job.definition === undefined) {
          return { diagnostic: "insufficientEvidence" };
        }
        let key = tank ? "tetherBusters" : "wildChargeBehindMeteor";
        if (state.fireballCount === 1) {
          key = tank ? "wildChargeFront" : "wildChargeBehindTank";
        }
        return { state: { ...state, hasMeteor: false }, alerts: [callout(key)] };
      },
    },
    {
      id: "meteor-cleanup",
      eventKind: "ActionEffect",
      match: { abilityId: "B435", source: "Comet" },
      condition: isYou,
      updateState: ({ state }) => ({ ...state, hasMeteor: false }),
    },
    {
      id: "triple-tyrannhilation",
      eventKind: "StartsUsing",
      match: { abilityId: "B43C", source: "The Tyrant" },
      alert: callout("losMeteors"),
    },
    {
      id: "flatliner",
      eventKind: "StartsUsing",
      match: { abilityId: "B43F", source: "The Tyrant" },
      alert: callout("flatliner", { severity: "info" }),
    },
    {
      id: "massive-meteor",
      eventKind: "headMarker",
      match: { markerId: "0131" },
      suppressMs: 1000,
      alert: callout("stackFive"),
    },
    {
      id: "avalanche-west",
      eventKind: "StartsUsing",
      match: { abilityId: ["B44E", "B450"], source: "The Tyrant" },
      alert: callout("towerWest", { severity: "info" }),
    },
    {
      id: "avalanche-east",
      eventKind: "StartsUsing",
      match: { abilityId: ["B44A", "B44C"], source: "The Tyrant" },
      alert: callout("towerEast", { severity: "info" }),
    },
    {
      id: "avalanche-north",
      eventKind: "StartsUsing",
      match: { abilityId: ["B44B", "B451"], source: "The Tyrant" },
      delayMs: beforeCastEnds(6000),
      alert: callout("global.dirN", { severity: "info" }),
    },
    {
      id: "avalanche-south",
      eventKind: "StartsUsing",
      match: { abilityId: ["B44D", "B44F"], source: "The Tyrant" },
      delayMs: beforeCastEnds(6000),
      alert: callout("global.dirS", { severity: "info" }),
    },
    {
      id: "atomic-impact",
      eventKind: "headMarker",
      match: { markerId: "001E" },
      condition: ({ event, world }) => world.player.matches(event.targetId),
      updateState: ({ state }) => ({ ...state, hasAtomic: true }),
    },
    {
      id: "mammoth-meteor",
      eventKind: "StartsUsingExtra",
      match: { id: "B453" },
      delayMs: 100,
      suppressMs: 1000,
      postRun: ({ event, state }) => {
        if (!state.hasAtomic) {
          return { alerts: [callout("mammothMiddle", { severity: "info" })] };
        }
        if (event.x === 100 || event.y === 100) {
          return { diagnostic: "insufficientEvidence" };
        }
        const meteorIsEast = event.x > 100;
        const meteorIsSouth = event.y > 100;
        const safeOnNorthwestSoutheast = meteorIsEast !== meteorIsSouth;
        return {
          alerts: [
            callout(
              safeOnNorthwestSoutheast ? "mammothNorthwestSoutheast" : "mammothNortheastSouthwest",
              { severity: "info" },
            ),
          ],
        };
      },
    },
    {
      id: "cosmic-kiss-towers",
      eventKind: "StartsUsing",
      match: { abilityId: "B456", source: "The Tyrant" },
      condition: ({ state }) => !state.hasAtomic,
      suppressMs: 1000,
      alert: callout("global.getTowers", { severity: "info" }),
    },
    {
      id: "two-way-fireball",
      eventKind: "StartsUsing",
      match: { abilityId: "B7BD", source: "The Tyrant" },
      postRun: (context) => ({
        alerts: [
          callout(`twoWay${fireballPosition(context)}`, {
            values: { axis: readR11sOptions(context.context.options).twoWayFireballBaitDir },
          }),
        ],
      }),
    },
    {
      id: "four-way-fireball",
      eventKind: "StartsUsing",
      match: { abilityId: "B45A", source: "The Tyrant" },
      postRun: (context) => ({
        alerts: [callout(`fourWay${fireballPosition(context)}`)],
      }),
    },
    {
      id: "heartbreaker",
      eventKind: "StartsUsing",
      match: { abilityId: "B45D", source: "The Tyrant" },
      updateState: ({ state, world }) => ({
        ...state,
        heartbreakerCount: state.heartbreakerCount + 1,
        heartbreakerKnown:
          state.heartbreakerKnown ||
          (state.heartbreakerCount === 0 && world.combatStart() !== undefined),
      }),
      postRun: ({ state }) => {
        if (!state.heartbreakerKnown) {
          return { alerts: [callout("heartbreakerUnknown", { severity: "info" })] };
        }
        if (state.heartbreakerCount > 3) {
          return {};
        }
        return {
          alerts: [
            callout("heartbreaker", {
              severity: "info",
              values: { count: state.heartbreakerCount + 4 },
            }),
          ],
        };
      },
    },
  ],
} satisfies EncounterDefinition<State, { phaseTransition: "StartsUsing" | "ActionEffect" }>;
