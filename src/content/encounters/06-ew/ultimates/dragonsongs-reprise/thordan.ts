import {
  type ActorReference,
  type Direction8,
  type EncounterTrigger,
  type EncounterTriggers,
  type Point2,
  type RuleContext,
  callout,
  directions8,
  isYou,
  onCast,
  positionEvidence,
  responses,
  rotate8,
} from "$src/content/api";
import type { PositionOutcome } from "$src/engine/input/position-query";
import { sortBy } from "es-toolkit";

import {
  type State,
  adelphel,
  janlenoux,
  markerId,
  markers,
  octant,
  thordan,
  timing,
} from "./state";

const diveKnights = ["Ser Vellguine", "Ser Paulecrain", "Ser Ignasse"];
const rageKnights = [adelphel, janlenoux];
const knightNames = [...diveKnights, ...rageKnights];
type CastContext = RuleContext<"ActionEffect", State>;
type KnightsCapture = { sampleFromMs: number };
type KnightQuery = Pick<CastContext, "state" | "world"> & {
  capture: KnightsCapture;
  query?: PositionOutcome;
};

function selectedKnights(
  { state, world }: Pick<CastContext, "state" | "world">,
  names: readonly string[],
  allowMultiple: boolean,
) {
  return names.flatMap((name) => {
    const live = (state.knights[name] ?? []).filter((actor) =>
      world.actor(actor.id).matchesReference(actor),
    );
    if (!allowMultiple && live.length !== 1) {
      return [];
    }
    const [first] = sortBy(live, ["id"]);
    return first === undefined ? [] : [first];
  });
}

function knightRequest(context: KnightQuery, names: readonly string[], allowMultiple = false) {
  const actors = selectedKnights(context, names, allowMultiple);
  if (actors.length !== names.length) {
    return undefined;
  }
  return {
    actorIds: actors.map(({ id }) => id),
    notBeforeMs: context.capture.sampleFromMs,
    ...timing,
  };
}

function knightPositions(
  context: KnightQuery,
  names: readonly string[],
  allowMultiple = false,
): Point2[] {
  return selectedKnights(context, names, allowMultiple).flatMap((actor) => {
    const position = positionEvidence(
      context.world,
      actor,
      {
        ...timing,
        notBeforeMs: context.capture.sampleFromMs,
      },
      context.query,
    );
    return position === undefined ? [] : [position];
  });
}

const orderedOctants: readonly Direction8[] = ["NW", ...directions8.slice(0, -1)];

const spiral = {
  id: "spiral-thrust-safe",
  eventKind: "ActionEffect",
  match: { abilityId: "63D3", source: thordan },
  condition: ({ state }) => state.phase === "thordan",
  suppressMs: 1000,
  delayMs: 5000,
  capture: ({ nowMs }) => ({ sampleFromMs: nowMs + 5000 }),
  request: (context) => knightRequest(context, diveKnights),
  guard: ({ state }) => state.phase === "thordan",
  postRun: (context) => {
    const positions = knightPositions(context, diveKnights);
    if (positions.length !== 3) {
      return {};
    }
    const blocked = new Set(
      positions.flatMap((position) => {
        const dir = octant(position);
        return dir === undefined ? [] : [dir, rotate8(dir, 4)];
      }),
    );
    const safe = orderedOctants.filter((dir) => !blocked.has(dir));
    const [dir1, dir2] = safe;
    return {
      alerts:
        safe.length === 2 && dir1 !== undefined && dir2 !== undefined
          ? [callout("spiral.safeSpots", { severity: "info", values: { dir1, dir2 } })]
          : [],
    };
  },
} satisfies EncounterTrigger<State, KnightsCapture>;

const rage = {
  id: "dragon-rage-location",
  eventKind: "ActionEffect",
  match: { abilityId: "63D7", source: "Ser Guerrique" },
  condition: ({ state }) => state.phase === "thordan",
  suppressMs: 1000,
  capture: ({ nowMs }) => ({ sampleFromMs: nowMs }),
  request: (context) => knightRequest(context, rageKnights),
  guard: ({ state }) => state.phase === "thordan",
  postRun: (context) => {
    const [left, right] = knightPositions(context, rageKnights).map(octant);
    if (left === undefined || right === undefined) {
      return {};
    }
    const middle = directions8.find(
      (dir) =>
        (rotate8(dir, -1) === left && rotate8(dir, 1) === right) ||
        (rotate8(dir, -1) === right && rotate8(dir, 1) === left),
    );
    return {
      alerts:
        middle === undefined
          ? []
          : [
              callout("rage.thordanLocation", {
                severity: "info",
                durationMs: 7000,
                speechKey: undefined,
                values: { dir: rotate8(middle, 4) },
              }),
            ],
    };
  },
} satisfies EncounterTrigger<State, KnightsCapture>;

const sanctity = {
  id: "sanctity-direction",
  eventKind: "ActionEffect",
  match: { abilityId: "63E1", source: thordan },
  condition: ({ state }) => state.phase === "thordan",
  suppressMs: 1000,
  delayMs: 4700,
  capture: ({ nowMs }) => ({ sampleFromMs: nowMs + 4700 }),
  request: (context) => knightRequest(context, [janlenoux], true),
  guard: ({ state }) => state.phase === "thordan",
  postRun: (context) => {
    const [knight] = knightPositions(context, [janlenoux], true);
    let key = "sanctity.unknown";
    if (knight !== undefined && knight.x !== 100) {
      key = knight.x < 100 ? "sanctity.clockwise" : "sanctity.counterclock";
    }
    return { alerts: [callout(key, { severity: "info", durationMs: 13000 })] };
  },
} satisfies EncounterTrigger<State, KnightsCapture>;

function collectKnight(name: string): EncounterTrigger<State> {
  return {
    id: `knight-${name.slice(4).toLowerCase()}`,
    eventKind: "AddedCombatant",
    match: { name },
    updateState: ({ state, event, world }) => {
      const instance = world.actor(event.id).reference;
      if (instance === null) {
        return state;
      }
      const others = (state.knights[name] ?? []).filter(({ id }) => id !== instance.id);
      const actors: readonly ActorReference[] = [...others, instance];
      return { ...state, knights: { ...state.knights, [name]: actors } };
    },
  };
}

function swords({ state, event, world }: RuleContext<"headMarker", State>, marker: number) {
  const target = { id: event.targetId, name: event.target };
  const one = marker === markers.swordOne;
  const swordOne = one ? target : state.swordOne;
  const swordTwo = one ? state.swordTwo : target;
  const alerts = [];
  if (world.player.matches(event.targetId)) {
    alerts.push(callout(one ? "sword.sword1" : "sword.sword2", { severity: "alarm" }));
  }
  if (swordOne !== null && swordTwo !== null) {
    alerts.push(
      callout("swordNames.text", {
        severity: "info",
        speechKey: undefined,
        values: { name1: swordOne.name, name2: swordTwo.name },
      }),
    );
    return { state: { ...state, swordOne: null, swordTwo: null }, alerts };
  }
  return { state: { ...state, swordOne, swordTwo }, alerts };
}

function meteors({ state, event, world }: RuleContext<"headMarker", State>) {
  const targets = state.meteors;
  if (targets.some(({ id }) => id === event.targetId)) {
    return {};
  }
  const seen = [...targets, { id: event.targetId, name: event.target }];
  const alerts = [];
  if (world.player.matches(event.targetId)) {
    alerts.push(callout("meteor.meteorOnYou"));
  }
  const [player1, player2] = sortBy(seen, ["name"]);
  if (seen.length === 2 && player1 !== undefined && player2 !== undefined) {
    const first = world.actor(player1.id).role();
    const second = world.actor(player2.id).role();
    let key = "meteorRole.unknownMeteors";
    if (first !== undefined && second !== undefined && (first === "dps") === (second === "dps")) {
      key = first === "dps" ? "meteorRole.dpsMeteors" : "meteorRole.tankHealerMeteors";
    }
    alerts.push(
      callout(key, {
        severity: "info",
        durationMs: 10000,
        values: { player1: player1.name, player2: player2.name },
      }),
    );
  }
  return { state: { ...state, meteors: seen }, alerts };
}

export const thordanTriggers: EncounterTriggers<State> = [
  ...knightNames.map(collectKnight),
  spiral,
  rage,
  sanctity,
  {
    id: "thordan-markers",
    eventKind: "headMarker",
    condition: ({ state }) => state.phase === "thordan",
    postRun: (context) => {
      const marker = markerId(context);
      if (marker === markers.tripleLeap && isYou(context)) {
        return { alerts: [callout("leap.leapOnYou")] };
      }
      if (marker === markers.swordOne || marker === markers.swordTwo) {
        return swords(context, marker);
      }
      return marker === markers.meteor ? meteors(context) : {};
    },
  },
  onCast("ancient-quaga", { abilityId: "63C6", source: thordan }, responses.aoe()),
  {
    id: "heavenly-heel",
    eventKind: "StartsUsing",
    match: { abilityId: "63C7", source: thordan },
    postRun: (context) => {
      const result = responses.tankBusterSwap({ swapWithoutTarget: true }).evaluate(context);
      const [alert] = result.alerts ?? [];
      return { alerts: alert === undefined ? [] : [{ ...alert, severity: "alert" }] };
    },
  },
  onCast(
    "dragon-gaze",
    { abilityId: "63D0", source: thordan },
    callout("global.lookAway", { durationMs: 5000 }),
  ),
  onCast("swing-right", { abilityId: "63C0", source: thordan }, callout("swingRight.text")),
  onCast("swing-left", { abilityId: "63C1", source: thordan }, callout("swingLeft.text")),
];
