import {
  type EncounterDefinition,
  type Point2,
  type RuleContext,
  callout,
  defineEncounter,
  hasCoordinate,
  isYou,
  onCast,
  responses,
} from "$src/content/api";

const elf = "Dark Elf";
const antlion = "Damcyan Antlion";
const durante = "Durante";
const orb = "Aetheric Charge";

const staffSampleAgeMs = 10_000;
const observationWindowMs = 2500;
const collectDelayMs = 500;

type StaffSample = { actorId: string; atMs: number; point: Point2 | null };
type OrbBatch = { startedAtMs: number; points: Record<string, Point2 | null> };

type State = {
  staff: readonly StaffSample[];
  duranteSealMs: number | null;
  unsplitExplosionMs: number | null;
  laterFounts: boolean;
  fountAtMs: number | null;
  orbs: OrbBatch | null;
};

const initialState = (duranteSealMs: number | null = null): State => ({
  staff: [],
  duranteSealMs,
  unsplitExplosionMs: null,
  laterFounts: false,
  fountAtMs: null,
  orbs: null,
});

function roundedPosition({
  x,
  y,
}: {
  x?: number | "" | undefined;
  y?: number | "" | undefined;
}): Point2 | null {
  return hasCoordinate(x) && hasCoordinate(y) ? { x: Math.round(x), y: Math.round(y) } : null;
}

function rememberStaff({ event, nowMs, state }: RuleContext<"StartsUsing", State>): State {
  const staff = state.staff.filter(
    ({ actorId, atMs }) => actorId !== event.sourceId && nowMs - atMs <= staffSampleAgeMs,
  );
  staff.push({ actorId: event.sourceId, atMs: nowMs, point: roundedPosition(event) });
  return { ...state, staff };
}

function staffSafeSpot({ nowMs, state }: RuleContext<"StartsUsing", State>) {
  // Staff damage covers its row and column. An inner square is guaranteed by the source pattern.
  const safeX = new Set([-405, -397]);
  const safeY = new Set([-235, -227]);
  for (const { atMs, point } of state.staff) {
    if (nowMs - atMs > staffSampleAgeMs) {
      continue;
    }
    if (point === null) {
      return "checkStaffLanes";
    }
    safeX.delete(point.x);
    safeY.delete(point.y);
  }
  if (safeX.size !== 1 || safeY.size !== 1) {
    return "checkStaffLanes";
  }
  if (safeX.has(-405)) {
    return safeY.has(-235) ? "staffNorthwest" : "staffSouthwest";
  }
  return safeY.has(-235) ? "staffNortheast" : "staffSoutheast";
}

function rememberOrb({ event, nowMs, state }: RuleContext<"AddedCombatant", State>): State {
  const startedAtMs = state.orbs?.startedAtMs ?? nowMs;
  const points = { ...state.orbs?.points, [event.id]: roundedPosition(event) };
  return { ...state, orbs: { startedAtMs, points } };
}

function verticalFountSafeSpot(coordinates: readonly Point2[]) {
  const ySum = coordinates.reduce((sum, { y }) => sum + y + 422, 0);
  if (ySum > 10) {
    return "global.direction.N";
  }
  if (ySum < -10) {
    return "global.direction.S";
  }
  return Math.abs(ySum) <= 2 ? "fountMiddle" : "watchOrbs";
}

function fountSafeSpot(points: readonly (Point2 | null)[]) {
  const coordinates = points.filter((point) => point !== null);
  const distinct = new Set(coordinates.map(({ x, y }) => `${x}:${y}`));
  if (distinct.size !== 5) {
    return "watchOrbs";
  }
  const horizontal = coordinates.filter(({ y }) => y === -422);
  const vertical = coordinates.filter(({ x }) => x === 0);
  // The line crosses the center and ends 12.8 units from it. The remaining two orbs split.
  const hLine =
    horizontal.length === 3 && [-13, 0, 13].every((x) => horizontal.some((point) => point.x === x));
  const vLine =
    vertical.length === 3 &&
    [-435, -422, -409].every((y) => vertical.some((point) => point.y === y));
  if (hLine && !vLine) {
    const xSum = coordinates.reduce((sum, { x }) => sum + x, 0);
    if (xSum > 5) {
      return "global.direction.W";
    }
    if (xSum < -5) {
      return "global.direction.E";
    }
  }
  if (vLine && !hLine) {
    return verticalFountSafeSpot(coordinates);
  }
  return "watchOrbs";
}

function callFountPattern({ state }: RuleContext<"AddedCombatant", State>) {
  const next = { ...state, orbs: null };
  const { fountAtMs, orbs } = state;
  if (
    orbs === null ||
    fountAtMs === null ||
    Math.abs(orbs.startedAtMs - fountAtMs) > observationWindowMs
  ) {
    return { state: next };
  }
  const points = Object.values(orbs.points);
  if (points.length !== 5) {
    return { state: next };
  }
  return {
    state: next,
    alerts: [callout(fountSafeSpot(points), { severity: "info" })],
  };
}

function earlyFount({ state }: RuleContext<"ActionEffect", State>) {
  const { duranteSealMs, unsplitExplosionMs, fountAtMs, laterFounts } = state;
  if (laterFounts || fountAtMs === null) {
    return {};
  }
  if (unsplitExplosionMs !== null) {
    const gap = fountAtMs - unsplitExplosionMs;
    // Source: 31.8s to the second summon, 55.5s to the third. Contrapasso also clears this evidence.
    if (gap >= 20_000 && gap < 45_000) {
      return { alerts: [callout("fountMiddle", { severity: "info" })] };
    }
  }
  // First summon at 35.5s, second at 76.1s. Without an opening seal the cast alone is ambiguous.
  const opening =
    unsplitExplosionMs === null && duranteSealMs !== null && fountAtMs - duranteSealMs < 55_800;
  return { alerts: [callout(opening ? "awayFromOrbs" : "watchOrbs", { severity: "info" })] };
}

export const encounter = defineEncounter({
  id: "ew-dungeon-the-lunar-subterrane",
  zoneId: "48C",
  initialState,
  triggers: [
    {
      id: "arena-seal",
      eventKind: "SystemLogMessage",
      match: { id: "7DC", param1: ["1153", "1154", "1155"] },
      updateState: ({ event, nowMs }) => initialState(event.param1 === "1155" ? nowMs : null),
    },
    onCast("abyssal-outburst", { abilityId: "87DE", source: elf }, responses.aoe()),
    {
      id: "void-dark-spread",
      eventKind: "StartsUsing",
      match: { abilityId: "87E4", source: elf },
      condition: isYou,
      response: responses.spread(),
    },
    onCast("staff-smite", { abilityId: "8984", source: elf }, responses.tankBuster()),
    onCast("pink-sigil", { abilityId: "87DB", source: elf }, callout("blueSquareSafe")),
    onCast("blue-sigil", { abilityId: "87DC", source: elf }, callout("pinkTriangleSafe")),
    {
      id: "ruinous-hex-staves",
      eventKind: "StartsUsing",
      match: { abilityId: ["89B6", "87DF"], source: "Hexing Staff" },
      updateState: rememberStaff,
    },
    {
      id: "ruinous-confluence",
      eventKind: "StartsUsing",
      match: { abilityId: "8985", source: elf },
      delayMs: collectDelayMs,
      task: { policy: "replacePending", cancelOn: { triggerId: "arena-seal" } },
      postRun: (context) => ({
        state: { ...context.state, staff: [] },
        alerts: [callout(staffSafeSpot(context))],
      }),
    },
    {
      id: "doom",
      eventKind: "GainsEffect",
      match: { effectId: "D24" },
      condition: ({ world }) => world.player.hasCapability("cleanse"),
      alert: callout("cleanseDoom"),
      resolve: ({ event }) => ({ player: event.target }),
    },
    onCast("sandblast", { abilityId: "87FD", source: antlion }, responses.aoe()),
    onCast("earthen-geyser", { abilityId: "8806", source: antlion }, responses.stack()),
    {
      id: "pound-sand",
      eventKind: "ActionEffect",
      match: { abilityId: "8806", source: antlion },
      condition: isYou,
      alert: callout("global.getOut"),
    },
    onCast("old-magic", { abilityId: "88C3", source: durante }, responses.aoe()),
    {
      id: "fallen-grace",
      eventKind: "StartsUsing",
      match: { abilityId: "8C2A", source: durante },
      condition: isYou,
      response: responses.spread(),
    },
    {
      id: "antipodal-assault",
      eventKind: "ActionEffect",
      match: { abilityId: "38FC", source: durante },
      response: responses.stack(),
    },
    {
      id: "hard-slash",
      eventKind: "ActionEffect",
      match: { abilityId: "88C0", source: durante },
      suppressMs: 5000,
      alert: callout("sidesOnWall"),
    },
    onCast("twilight-phase", { abilityId: "8CD8", source: durante }, callout("global.sides")),
    onCast(
      "dark-impact",
      { abilityId: "88BA", source: durante },
      callout("global.getBehindAndOut"),
    ),
    onCast("arcane-edge", { abilityId: "88C2", source: durante }, responses.tankBuster()),
    {
      id: "first-unsplit-explosion",
      eventKind: "ActionEffect",
      match: { abilityId: "88BE", source: orb },
      updateState: ({ nowMs, state }) => ({
        ...state,
        unsplitExplosionMs: nowMs,
        laterFounts: false,
      }),
    },
    {
      id: "later-fount-evidence",
      eventKind: "ActionEffect",
      match: { abilityId: ["8C41", "88BD"], source: durante },
      updateState: ({ state }) => ({ ...state, laterFounts: true, unsplitExplosionMs: null }),
    },
    {
      id: "forsaken-fount-cast",
      eventKind: "StartsUsing",
      match: { abilityId: "88BB", source: durante },
      updateState: ({ event, nowMs, state }) => ({ ...state, fountAtMs: nowMs + event.castTimeMs }),
    },
    {
      id: "forsaken-fount-effect",
      eventKind: "ActionEffect",
      match: { abilityId: "88BB", source: durante },
      updateState: ({ nowMs, state }) => ({ ...state, fountAtMs: nowMs }),
      delayMs: 1000,
      task: { policy: "keepPending", cancelOn: { triggerId: "arena-seal" } },
      postRun: earlyFount,
    },
    {
      id: "forsaken-fount-orbs",
      eventKind: "AddedCombatant",
      match: { name: orb },
      condition: ({ state }) => state.laterFounts,
      updateState: rememberOrb,
      delayMs: collectDelayMs,
      task: { policy: "keepPending", cancelOn: { triggerId: "arena-seal" } },
      postRun: callFountPattern,
    },
  ],
} satisfies EncounterDefinition<State>);
