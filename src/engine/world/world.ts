import { jobRole } from "$src/engine/job-role";
import type { LogEvent } from "$src/engine/log/log-event";
import type { overlayInput } from "$src/engine/overlay/overlay-input";

import { actorPositions } from "./actor-positions";
import { statusEffects } from "./status-effects";
import { statusSnapshotEvidence as statusSnapshots } from "./status-snapshot-evidence";

type Message = NonNullable<ReturnType<typeof overlayInput.read>>;
type Event = Message["event"];
type ObservationSource = Readonly<{
  elapsedMs: number;
  kind: "log" | "overlayEvent";
  sequence: number;
}>;
type Observation<Type extends Event["type"]> = ObservationSource &
  Readonly<{
    event: Readonly<Extract<Event, { type: Type }>>;
  }>;
type LocalJob = ObservationSource &
  Readonly<{
    job: number;
    role: ReturnType<typeof jobRole>;
  }>;

type World = Readonly<{
  actorPositions?: typeof actorPositions.empty;
  combat?: Observation<"InCombat">;
  gauge?: Observation<"JobGaugeChanged"> & Readonly<{ decoded: Message["gauge"] }>;
  localJob?: LocalJob;
  map?: Observation<"ChangeMap">;
  party?: Observation<"PartyChanged">;
  partyList?: Readonly<{
    elapsedMs: number;
    members: readonly string[];
    partyCount: number;
    sequence: number;
  }>;
  player?: Readonly<{ elapsedMs: number; id: string; sequence: number }>;
  statusEffects?: typeof statusEffects.empty;
  statusSnapshots?: typeof statusSnapshots.empty;
}>;

const empty: World = Object.freeze({}),
  observe = (previous: World, source: ObservationSource, message: Message | undefined): World => {
    const { elapsedMs, kind, sequence } = source,
      event = message?.event;
    // Keep the original receipt time across ticks so consumers can distinguish old evidence.
    if (event?.type === "InCombat") {
      return Object.freeze({
        ...previous,
        combat: Object.freeze({ elapsedMs, event, kind, sequence }),
      });
    }
    if (event?.type === "ChangeMap") {
      return Object.freeze({
        ...previous,
        map: Object.freeze({ elapsedMs, event, kind, sequence }),
      });
    }
    if (event?.type === "PartyChanged") {
      return Object.freeze({
        ...previous,
        party: Object.freeze({ elapsedMs, event, kind, sequence }),
      });
    }
    if (event?.type === "JobGaugeChanged") {
      return Object.freeze({
        ...previous,
        // Preserve ingress's layout decision with the raw capture.
        gauge: Object.freeze({ decoded: message?.gauge, elapsedMs, event, kind, sequence }),
      });
    }
    return previous;
  },
  observePartyList = (
    previous: World,
    source: Pick<ObservationSource, "elapsedMs" | "sequence">,
    event: Extract<LogEvent, { kind: "party" }>,
  ): World => {
    const { elapsedMs, sequence } = source,
      { members, partyCount } = event;
    // The numbered list may contain alliance IDs; the count cannot identify which IDs belong to the local party.
    return Object.freeze({
      ...previous,
      partyList: Object.freeze({
        elapsedMs,
        members: Object.freeze([...members]),
        partyCount,
        sequence,
      }),
    });
  },
  observeActor = (
    previous: World,
    event: LogEvent,
    source: Pick<ObservationSource, "elapsedMs" | "sequence">,
  ): World => {
    const positions = previous.actorPositions ?? actorPositions.empty,
      effects = previous.statusEffects ?? statusEffects.empty,
      snapshots = previous.statusSnapshots ?? statusSnapshots.empty,
      nextPositions = actorPositions.observe(positions, event, source),
      nextEffects = statusEffects.observe(effects, event, source),
      nextSnapshots = statusSnapshots.observe(snapshots, event, source);
    if (nextPositions === positions && nextEffects === effects && nextSnapshots === snapshots) {
      return previous;
    }
    const next = { ...previous };
    if (nextPositions !== positions) {
      next.actorPositions = nextPositions;
    }
    if (nextEffects !== effects) {
      next.statusEffects = nextEffects;
    }
    if (nextSnapshots !== snapshots) {
      next.statusSnapshots = nextSnapshots;
    }
    return Object.freeze(next);
  },
  clearPlayer = (previous: World, identity: "established" | "lostOrReplaced"): World => {
    // A snapshot observed without the new identity cannot be attributed to that player.
    const { gauge, localJob, party, partyList, player, ...environment } = previous;
    if (
      gauge === undefined &&
      localJob === undefined &&
      party === undefined &&
      partyList === undefined &&
      player === undefined
    ) {
      return previous;
    }
    // A numbered list can arrive after territory entry but before the initial player ID.
    if (identity === "established" && partyList !== undefined) {
      return Object.freeze({ ...environment, partyList });
    }
    return Object.freeze(environment);
  },
  observePlayer = (
    previous: World,
    id: string | undefined,
    { elapsedMs, sequence }: Readonly<{ elapsedMs: number; sequence: number | undefined }>,
  ): World => {
    if (id === undefined || sequence === undefined) {
      return previous;
    }
    return Object.freeze({ ...previous, player: Object.freeze({ elapsedMs, id, sequence }) });
  },
  observeLocalJob = (previous: World, job: number, source: ObservationSource): World => {
    const { elapsedMs, kind, sequence } = source;
    return Object.freeze({
      ...previous,
      localJob: Object.freeze({ elapsedMs, job, kind, role: jobRole(job), sequence }),
    });
  },
  freshness = <Sample extends ObservationSource>(
    observation: Sample | undefined,
    elapsedMs: number,
    maxAgeMs?: number,
  ) => {
    if (maxAgeMs !== undefined && (!Number.isSafeInteger(maxAgeMs) || maxAgeMs < 0)) {
      throw new RangeError("Observation freshness must be a nonnegative integer in milliseconds");
    }
    if (observation === undefined) {
      return Object.freeze({ kind: "unobserved" as const });
    }
    const ageMs = elapsedMs - observation.elapsedMs;
    if (maxAgeMs !== undefined && ageMs > maxAgeMs) {
      return Object.freeze({ ageMs, kind: "stale" as const, observation });
    }
    return Object.freeze({ ageMs, kind: "available" as const, observation });
  },
  queries = (current: World, elapsedMs: number) =>
    Object.freeze({
      actorPosition: (actorId: string, maxAgeMs: number) =>
        actorPositions.lookup(current.actorPositions ?? actorPositions.empty, actorId, {
          elapsedMs,
          maxAgeMs,
        }),
      combatState: (maxAgeMs?: number) => freshness(current.combat, elapsedMs, maxAgeMs),
      localJob: (maxAgeMs?: number) => freshness(current.localJob, elapsedMs, maxAgeMs),
      jobGauge: () => current.gauge,
      // Numbered membership and callback roster have different coverage.
      partyMembership: () => current.partyList,
      partyRoster: () => current.party,
      primaryPlayer: () => current.player,
      statusEffect: (
        identity: Parameters<typeof statusEffects.lookup>[1],
        applicationSequence?: number,
      ) =>
        statusEffects.lookup(current.statusEffects ?? statusEffects.empty, identity, {
          applicationSequence,
          elapsedMs,
        }),
      statusSnapshot: (actorId: string, family: Parameters<typeof statusSnapshots.lookup>[2]) =>
        statusSnapshots.lookup(current.statusSnapshots ?? statusSnapshots.empty, actorId, family),
    }),
  world = {
    clearPlayer,
    empty,
    observe,
    observeActor,
    observeLocalJob,
    observePartyList,
    observePlayer,
    queries,
  };

export { world };
