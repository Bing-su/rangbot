import { type EncounterTrigger, callout, hasCoordinate } from "$src/content/api";

const sophia = "Sophia";
const clone = "Aion Teleos";
const quadrants = ["NW", "NE", "SW", "SE"] as const;
type Quadrant = (typeof quadrants)[number];
type CloneSpot = Quadrant | "center" | "unknown";

type CloneWave = {
  spots: Readonly<Record<string, CloneSpot>>;
  aeroTethersAfterMs: number | null;
  tethers: Readonly<Record<string, "thunder" | "aero">>;
  execute: { clearAtMs: number; resolved: boolean } | null;
};

type ScaleSide = "east" | "west";
type QuasarWave = {
  startedAtMs: number;
  tethers: readonly string[];
  earlySide: ScaleSide | null;
  castHandled: boolean;
};

export type SophiaState = {
  clones: CloneWave | null;
  scaleBase: number | null;
  quasar: QuasarWave | null;
};

const cloneCleanupMs = 5000;
const clonesPerWave = 4;

function activeClones(wave: CloneWave | null, nowMs: number): CloneWave | null {
  if (wave !== null && wave.execute !== null && nowMs >= wave.execute.clearAtMs) {
    return null;
  }
  return wave;
}

function cloneSpot(x: number | "", y: number | ""): CloneSpot {
  if (!hasCoordinate(x) || !hasCoordinate(y)) {
    return "unknown";
  }
  const column = Math.round(x);
  if (column === 0) {
    return "center";
  }
  if (y > 0) {
    return column < 0 ? "SW" : "SE";
  }
  return column < 0 ? "NW" : "NE";
}

function safeQuadrants(wave: CloneWave): readonly Quadrant[] {
  let knownTethers = 0;
  const unsafe = new Set<Quadrant>();
  for (const [id, spell] of Object.entries(wave.tethers)) {
    const spot = wave.spots[id];
    if (spot === undefined) {
      continue;
    }
    knownTethers += 1;
    // The center clones only ever copy Thunder II.
    if (spell === "thunder" || spot === "center") {
      continue;
    }
    if (spot === "unknown") {
      return [];
    }
    unsafe.add(spot);
  }
  return knownTethers === clonesPerWave ? quadrants.filter((spot) => !unsafe.has(spot)) : [];
}

export const cloneTriggers: readonly EncounterTrigger<SophiaState>[] = [
  {
    id: "record-clone-position",
    eventKind: "AddedCombatant",
    match: { name: clone },
    updateState: ({ state, event, world, nowMs }) => {
      const id = world.actor(event.id).id;
      if (id === undefined) {
        return state;
      }
      const spot = cloneSpot(event.x, event.y);
      const wave = activeClones(state.clones, nowMs);
      if (wave !== null && wave.execute !== null && wave.spots[id] !== undefined) {
        return state;
      }
      // A new spawn after Execute starts the next set even if the old resolution was missed.
      if (wave === null || wave.execute !== null) {
        return {
          ...state,
          clones: {
            spots: { [id]: spot },
            aeroTethersAfterMs: null,
            tethers: {},
            execute: null,
          },
        };
      }
      return { ...state, clones: { ...wave, spots: { ...wave.spots, [id]: spot } } };
    },
  },
  {
    id: "clear-disappeared-clones",
    eventKind: "RemovedCombatant",
    match: { name: clone },
    updateState: ({ state, event, world }) => {
      const wave = state.clones;
      const id = world.actor(event.id).id;
      if (
        wave === null ||
        wave.execute !== null ||
        id === undefined ||
        wave.spots[id] === undefined
      ) {
        return state;
      }
      // When both Execute rows are missing, the clones' disappearance supplies the boundary.
      const allRemoved = Object.keys(wave.spots).every(
        (cloneId) => world.actor(cloneId).generation === undefined,
      );
      return allRemoved ? { ...state, clones: null } : state;
    },
  },
  {
    id: "clone-thunder",
    eventKind: "StartsUsing",
    match: { abilityId: "7DA5", source: clone },
    updateState: ({ state, nowMs }) => {
      const wave = activeClones(state.clones, nowMs);
      if (wave === null || wave.aeroTethersAfterMs !== null) {
        return state;
      }
      // The one-second separation keeps the first group classified as Thunder.
      return { ...state, clones: { ...wave, aeroTethersAfterMs: nowMs + 1000 } };
    },
  },
  {
    id: "clone-tethers",
    eventKind: "Tether",
    match: { id: "002D" },
    updateState: ({ state, event, world, nowMs }) => {
      const wave = activeClones(state.clones, nowMs);
      const id = world.actor(event.sourceId).id;
      if (wave === null || id === undefined || wave.tethers[id] !== undefined) {
        return state;
      }
      const spell =
        wave.aeroTethersAfterMs !== null && nowMs >= wave.aeroTethersAfterMs ? "aero" : "thunder";
      return { ...state, clones: { ...wave, tethers: { ...wave.tethers, [id]: spell } } };
    },
  },
  {
    id: "light-dew",
    eventKind: "ActionEffect",
    match: { abilityId: "7D9D", source: sophia },
    condition: ({ state, nowMs }) => activeClones(state.clones, nowMs) !== null,
    alert: callout("avoidHeadLaser", { severity: "info" }),
  },
  {
    id: "execute",
    eventKind: "StartsUsing",
    match: { abilityId: "7DA4", source: sophia },
    postRun: ({ state, event, nowMs }) => {
      const wave = activeClones(state.clones, nowMs);
      if (wave === null) {
        return { diagnostic: "insufficientEvidence" };
      }
      const next = {
        ...state,
        clones: {
          ...wave,
          execute: { clearAtMs: nowMs + event.castTimeMs + cloneCleanupMs, resolved: false },
        },
      };
      const safe = safeQuadrants(wave);
      const [first, second] = safe;
      if (first === undefined || safe.length > 2) {
        return { state: next, diagnostic: "insufficientEvidence" };
      }
      const durationMs = event.castTimeMs;
      const alert =
        second === undefined
          ? callout("executeSingle", { durationMs, values: { first } })
          : callout("executeEither", { durationMs, values: { first, second } });
      return { state: next, alerts: [alert] };
    },
  },
  {
    id: "execute-resolved",
    eventKind: "ActionEffect",
    match: { abilityId: "7DA4", source: sophia },
    updateState: ({ state, nowMs }) => {
      const wave = state.clones;
      if (wave === null || wave.execute?.resolved === true) {
        return state;
      }
      return {
        ...state,
        clones: { ...wave, execute: { clearAtMs: nowMs + cloneCleanupMs, resolved: true } },
      };
    },
  },
];

const tetherCollectionMs = 500;
const tetherSuppressionMs = 5000;
const scaleCount = 8;
const scalesPerSide = 4;
const westScaleOffsets = new Map([
  [-4, 0],
  [-11, 1],
  [9, 2],
  [3, 3],
]);
const eastScaleOffsets = new Map([
  [3, 4],
  [9, 5],
  [-4, 6],
  [-11, 7],
]);

function scaleSide(id: string, base: number | null): ScaleSide | undefined {
  if (base === null) {
    return undefined;
  }
  const offset = Number.parseInt(id, 16) - base;
  if (!(offset >= 0 && offset < scaleCount)) {
    return undefined;
  }
  return offset < scalesPerSide ? "west" : "east";
}

type QuasarSplit =
  | { kind: "insufficient" | "balanced" | "meteor" }
  | { kind: "tilt"; side: ScaleSide; strength: "soft" | "hard" };

function classifyQuasarSplit(east: number, west: number): QuasarSplit {
  const fewest = Math.min(east, west);
  const most = Math.max(east, west);
  if (fewest === 0 || most > scalesPerSide) {
    return { kind: "insufficient" };
  }
  if (east === west && most <= 3) {
    return { kind: "balanced" };
  }
  // Three orange weights balance one blue weight, so 3:1 causes meteor baits.
  if (most === 3 && fewest === 1) {
    return { kind: "meteor" };
  }
  const side = east > west ? "east" : "west";
  if (most - fewest === 1) {
    return { kind: "tilt", side, strength: "soft" };
  }
  if (most === 4 && fewest === 2) {
    return { kind: "tilt", side, strength: "hard" };
  }
  return { kind: "insufficient" };
}

function quasarSplit(wave: QuasarWave, base: number | null): QuasarSplit {
  let east = 0;
  let west = 0;
  for (const id of wave.tethers) {
    const side = scaleSide(id, base);
    if (side === undefined) {
      return { kind: "insufficient" };
    }
    if (side === "east") {
      east += 1;
    } else {
      west += 1;
    }
  }
  return classifyQuasarSplit(east, west);
}

function tiltWarning(side: ScaleSide, strength: "soft" | "hard", durationMs: number, id?: string) {
  return callout(strength === "soft" ? "tiltSoft" : "tiltHard", {
    durationMs,
    id,
    values: { side },
  });
}

function earlyTiltId(wave: QuasarWave) {
  return `quasar-tilt-${wave.startedAtMs}`;
}

function resolveBlueCast(state: SophiaState, wave: QuasarWave, id: string) {
  const split = quasarSplit(wave, state.scaleBase);
  const next = { ...state, quasar: { ...wave, castHandled: true } };
  if (split.kind === "meteor") {
    return wave.earlySide === null ? {} : { state: next, retract: [earlyTiltId(wave)] };
  }
  const blueSide = scaleSide(id, state.scaleBase);
  if (blueSide === undefined) {
    return { diagnostic: "insufficientEvidence" as const };
  }
  // The blue cast identifies the unsafe side. A plausible early split may be missing a tether.
  const safeSide = blueSide === "west" ? "east" : "west";
  if (wave.earlySide !== null) {
    if (wave.earlySide === safeSide) {
      return { state: next };
    }
    return {
      state: next,
      retract: [earlyTiltId(wave)],
      alerts: [callout("tiltCorrection", { durationMs: 10000, values: { side: safeSide } })],
    };
  }
  if (split.kind === "insufficient" || !wave.tethers.includes(id)) {
    return { diagnostic: "insufficientEvidence" as const };
  }
  if (split.kind === "tilt" && split.side !== safeSide) {
    return { state: next, diagnostic: "insufficientEvidence" as const };
  }
  const strength = split.kind === "tilt" ? split.strength : "hard";
  return { state: next, alerts: [tiltWarning(safeSide, strength, 10000)] };
}

export const quasarTriggers: readonly EncounterTrigger<SophiaState>[] = [
  {
    id: "record-scale-positions",
    eventKind: "ActionEffect",
    match: { abilityId: ["7DA2", "7DA3"] },
    condition: ({ state }) => state.scaleBase === null,
    updateState: ({ state, event }) => {
      const { x, y } = event.sourceSnapshot;
      if (!hasCoordinate(x) || x === 0 || !hasCoordinate(y)) {
        return state;
      }
      const offsets = x < 0 ? westScaleOffsets : eastScaleOffsets;
      const offset = offsets.get(Math.floor(y));
      if (offset === undefined) {
        return state;
      }
      // Scale actors have consecutive IDs in the physical order recorded by the source.
      return { ...state, scaleBase: Number.parseInt(event.sourceId, 16) - offset };
    },
  },
  {
    id: "collect-quasar-tethers",
    eventKind: "Tether",
    match: { id: "0011" },
    condition: ({ state, nowMs }) => activeClones(state.clones, nowMs) === null,
    updateState: ({ state, event, world, nowMs }) => {
      const id = world.actor(event.sourceId).id ?? "";
      const wave = state.quasar;
      if (wave === null || nowMs - wave.startedAtMs >= tetherSuppressionMs) {
        return {
          ...state,
          quasar: { startedAtMs: nowMs, tethers: [id], earlySide: null, castHandled: false },
        };
      }
      if (wave.tethers.includes(id)) {
        return state;
      }
      return { ...state, quasar: { ...wave, tethers: [...wave.tethers, id] } };
    },
  },
  {
    id: "tilt-via-tethers",
    eventKind: "Tether",
    match: { id: "0011" },
    condition: ({ state, nowMs }) => activeClones(state.clones, nowMs) === null,
    delayMs: tetherCollectionMs,
    suppressMs: tetherSuppressionMs,
    postRun: ({ state, nowMs }) => {
      const wave = state.quasar;
      if (
        wave === null ||
        wave.castHandled ||
        nowMs - wave.startedAtMs < tetherCollectionMs ||
        activeClones(state.clones, nowMs) !== null
      ) {
        return {};
      }
      const split = quasarSplit(wave, state.scaleBase);
      if (split.kind === "insufficient") {
        return { diagnostic: "insufficientEvidence" };
      }
      if (split.kind !== "tilt") {
        return {};
      }
      return {
        state: { ...state, quasar: { ...wave, earlySide: split.side } },
        alerts: [tiltWarning(split.side, split.strength, 12000, earlyTiltId(wave))],
      };
    },
  },
  {
    id: "tilt-via-blue-cast",
    eventKind: "StartsUsing",
    match: { abilityId: "7DA3", source: sophia },
    postRun: ({ state, event, world, nowMs }) => {
      const wave = state.quasar;
      if (
        wave === null ||
        wave.castHandled ||
        nowMs - wave.startedAtMs < tetherCollectionMs ||
        activeClones(state.clones, nowMs) !== null
      ) {
        return {};
      }
      return resolveBlueCast(state, wave, world.actor(event.sourceId).id ?? "");
    },
  },
  {
    id: "clear-quasar-tethers",
    eventKind: "ActionEffect",
    match: { abilityId: "7DA3" },
    updateState: ({ state }) => ({ ...state, quasar: null }),
  },
];
