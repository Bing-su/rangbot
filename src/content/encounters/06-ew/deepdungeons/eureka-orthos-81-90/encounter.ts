import {
  type Direction8,
  type EncounterDefinition,
  type EncounterTrigger,
  type RuleContext,
  bearingRadians,
  callout,
  defineEncounter,
  direction4,
  hasCoordinate,
  headingBearingRadians,
  matchTable,
  onCast,
  responses,
  rotate8,
} from "$src/content/api";

const administrator = "Administrator";
const alpha = "Interceptor α";
const beta = "Interceptor β";
const gamma = "Interceptor γ";
const specter = "Orthos Specter";
const arenaCenter = { x: -300, y: -300 };
const empty = () => ({ mechanic: null });
const ordinalMarkers = matchTable("markerId", [
  ["0186", "first"],
  ["0187", "second"],
  ["0188", "third"],
]);
const interceptionDurationMs = 12000;
const salvoDurationMs = 8000;

type Component = "egg" | "cube" | "ball";
const componentCasts = matchTable<Component>("abilityId", [
  ["7ADB", "egg"],
  ["7ADC", "cube"],
  ["7ADD", "ball"],
]);
type MarkerSlot = NonNullable<ReturnType<typeof ordinalMarkers.get>>;
type MarkedComponent = { actors: readonly string[]; component: Component };
type Cardinal = ReturnType<typeof direction4>;
type EggPose = { location: Cardinal; heading: Cardinal };
type Egg = { actor: string; pose: EggPose | null; castEndsMs: number };
type Mechanic =
  | {
      kind: "interception";
      expiresAtMs: number;
      order: Partial<Record<MarkerSlot, MarkedComponent>>;
    }
  | { kind: "salvo"; expiresAtMs: number; egg: Egg | null };
type State = { mechanic: Mechanic | null };

function collectComponent(target: string, component: Component): EncounterTrigger<State> {
  return {
    id: `interception-${component}`,
    eventKind: "headMarker",
    match: { markerId: ordinalMarkers.keys, target },
    updateState: ({ state, event, world, nowMs }) => {
      const { mechanic } = state;
      const slot = ordinalMarkers.get(event.markerId);
      const actor = world.actor(event.targetId).id;
      if (mechanic?.kind !== "interception" || slot === undefined || actor === undefined) {
        return state;
      }
      if (nowMs >= mechanic.expiresAtMs) {
        return empty();
      }
      const existing = mechanic.order[slot];
      const actorHasOtherSlot = Object.entries(mechanic.order).some(
        ([otherSlot, mark]) => otherSlot !== slot && mark.actors.includes(actor),
      );
      if (actorHasOtherSlot || (existing !== undefined && existing.component !== component)) {
        return empty();
      }
      // The two cube interceptors can both identify the same step.
      const actors = existing?.actors ?? [];
      if (actors.includes(actor)) {
        return state;
      }
      return {
        mechanic: {
          ...mechanic,
          order: { ...mechanic.order, [slot]: { actors: [...actors, actor], component } },
        },
      };
    },
  };
}

function announceInterception({ event, state, nowMs }: RuleContext<"StartsUsing", State>) {
  const { mechanic } = state;
  if (mechanic?.kind !== "interception") {
    return {};
  }
  const { first, second, third } = mechanic.order;
  if (
    nowMs >= mechanic.expiresAtMs ||
    first === undefined ||
    second === undefined ||
    third === undefined ||
    first.component !== componentCasts.get(event.abilityId)
  ) {
    return { state: empty(), diagnostic: "insufficientEvidence" } as const;
  }
  return {
    state: empty(),
    alerts: [
      callout("interceptionSequence", {
        severity: "info",
        durationMs: interceptionDurationMs,
        values: { first: first.component, second: second.component, third: third.component },
      }),
    ],
  };
}

function adjacentCorner(first: Direction8, second: Direction8): Direction8 | undefined {
  if (rotate8(first, 2) === second) {
    return rotate8(first, 1);
  }
  return rotate8(second, 2) === first ? rotate8(second, 1) : undefined;
}

function salvoCallout(first: EggPose, second: EggPose) {
  const firstInward = rotate8(first.location, 4) === first.heading;
  const secondInward = rotate8(second.location, 4) === second.heading;
  const between = firstInward && secondInward;
  const opposite = rotate8(first.heading, 4) === second.heading;
  if (!between && (!opposite || firstInward === secondInward)) {
    return undefined;
  }
  // In the opposed layout the safe corner is next to the inward-facing egg and across from the other.
  const [near, far] = firstInward ? [first, second] : [second, first];
  const safe = adjacentCorner(near.location, between ? far.location : rotate8(far.location, 4));
  if (safe === undefined) {
    return undefined;
  }
  return callout(between ? "betweenEggs" : "safeCorner", {
    severity: "info",
    durationMs: salvoDurationMs,
    values: { safe },
  });
}

function eggPose({ x, y, heading }: RuleContext<"StartsUsing", State>["event"]): EggPose | null {
  if (!hasCoordinate(x) || !hasCoordinate(y) || !hasCoordinate(heading)) {
    return null;
  }
  const bearing = bearingRadians(arenaCenter, { x, y });
  if (bearing === undefined) {
    return null;
  }
  return { location: direction4(bearing), heading: direction4(headingBearingRadians(heading)) };
}

function collectEgg({ event, state, world, nowMs }: RuleContext<"StartsUsing", State>) {
  const { mechanic } = state;
  if (mechanic?.kind !== "salvo") {
    return {};
  }
  if (nowMs >= mechanic.expiresAtMs) {
    return { state: empty(), diagnostic: "insufficientEvidence" } as const;
  }
  const actor = world.actor(event.sourceId).id;
  if (actor === undefined || mechanic.egg?.actor === actor) {
    return {};
  }
  const pose = eggPose(event);
  if (mechanic.egg === null) {
    const egg = { actor, pose, castEndsMs: nowMs + event.castTimeMs };
    return { state: { mechanic: { ...mechanic, egg } } };
  }
  // Two distinct casts consume the pair even when the geometry of one egg is unavailable.
  // Salvo fires both eggs together. Their observed cast windows must overlap.
  if (nowMs >= mechanic.egg.castEndsMs || mechanic.egg.pose === null || pose === null) {
    return { state: empty(), diagnostic: "insufficientEvidence" } as const;
  }
  const alert = salvoCallout(mechanic.egg.pose, pose);
  return {
    state: empty(),
    alerts: alert === undefined ? [] : [alert],
  };
}

export const encounter = defineEncounter({
  id: "ew-deep-dungeon-eureka-orthos-81-90",
  zoneId: "453",
  initialState: empty,
  resetOn: [
    { combatTransition: "changed" },
    { eventKind: "ActorControl", match: { command: ["4000000F", "40000010"] } },
  ],
  triggers: [
    onCast(
      "glass-punch",
      { abilityId: "7FF7", source: "Orthoiron Corse" },
      callout("global.awayFromFront"),
    ),
    onCast("moldy-sneeze", { abilityId: "7FED", source: "Orthos Gourmand" }, responses.getBehind()),
    onCast(
      "demon-eye",
      { abilityId: "7FF9", source: "Orthos Catoblepas" },
      callout("global.lookAway"),
    ),
    onCast("hex-eye", { abilityId: "7FDB", source: "Orthos Hecteyes" }, callout("global.lookAway")),
    onCast(
      "hypnotize",
      { abilityId: "7FE1", source: "Orthos Deepeye" },
      callout("global.lookAway"),
    ),
    onCast("triple-trial", { abilityId: "7FE4", source: "Orthos Spartoi" }, responses.getBehind()),
    onCast("left-sweep", { abilityId: "8008", source: specter }, responses.goRight()),
    onCast("right-sweep", { abilityId: "8009", source: specter }, responses.goLeft()),
    onCast("ringing-burst", { abilityId: "8007", source: specter }, callout("global.getIn")),
    onCast("surrounding-burst", { abilityId: "8006", source: specter }, callout("global.getOut")),
    onCast("scream", { abilityId: "8004", source: "Orthos Wraith" }, callout("global.getOut")),
    onCast(
      "blustering-blink",
      { abilityId: "7FF4", source: "Orthos Ahriman" },
      callout("global.awayFromFront"),
    ),
    onCast("nicker", { abilityId: "8000", source: "Orthos Pegasus" }, callout("global.getOut")),
    onCast(
      "peripheral-lasers",
      { abilityId: "7AD7", source: administrator },
      callout("global.getUnder"),
    ),
    onCast(
      "cross-lasers",
      { abilityId: "7AD8", source: administrator },
      callout("bossIntercardinal"),
    ),
    onCast("laserstream", { abilityId: "7AE0", source: administrator }, responses.bigAoe()),
    {
      id: "interceptor-cleanup",
      eventKind: "StartsUsing",
      match: { abilityId: ["7AD7", "7AD8", "7AD9", "7ADE", "7AE0"], source: administrator },
      updateState: empty,
    },
    {
      id: "interception-start",
      eventKind: "StartsUsing",
      match: { abilityId: "7ADA", source: administrator },
      updateState: ({ event, nowMs }) => ({
        // Use the authored sequence duration as the evidence horizon after the observed cast.
        mechanic: {
          kind: "interception",
          expiresAtMs: nowMs + event.castTimeMs + interceptionDurationMs,
          order: {},
        },
      }),
    },
    collectComponent(alpha, "egg"),
    collectComponent(beta, "cube"),
    collectComponent(gamma, "ball"),
    {
      id: "interception-sequence",
      eventKind: "StartsUsing",
      match: { abilityId: componentCasts.keys },
      postRun: announceInterception,
    },
    {
      id: "salvo-start",
      eventKind: "StartsUsing",
      match: { abilityId: "7ADF", source: administrator },
      updateState: ({ event, nowMs }) => ({
        mechanic: {
          kind: "salvo",
          expiresAtMs: nowMs + event.castTimeMs + salvoDurationMs,
          egg: null,
        },
      }),
    },
    {
      id: "salvo-eggs",
      eventKind: "StartsUsing",
      match: { abilityId: "8040", source: alpha },
      postRun: collectEgg,
    },
  ],
} satisfies EncounterDefinition<State>);
