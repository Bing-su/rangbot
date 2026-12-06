import { normalizeActorId } from "$src/engine/actor-id";
import { contentHex } from "$src/engine/log/hex-field";
import type { LogEvent } from "$src/engine/log/log-event";
import type { overlayInput } from "$src/engine/overlay/overlay-input";
import { produce } from "immer";

import { type JobObservation, actorJobs } from "./actor-jobs";
import { actorPositions } from "./actor-positions";
import { actorView } from "./actor-view";
import { observationFreshness } from "./observation-freshness";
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
type CombatTransition = "entered" | "left" | undefined;
type World = Readonly<{
  actorJobs?: typeof actorJobs.empty;
  actorPositions?: typeof actorPositions.empty;
  combat?: Observation<"InCombat"> & {
    readonly transition: CombatTransition;
    readonly start?: Readonly<{ elapsedMs: number; sequence: number }>;
  };
  gauge?: Observation<"JobGaugeChanged"> & Readonly<{ decoded: Message["gauge"] }>;
  unboundJob?: JobObservation;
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

function detectCombatTransition(previous: boolean | undefined, current: boolean): CombatTransition {
  if (previous === undefined || previous === current) {
    return undefined;
  }
  return current ? "entered" : "left";
}

function combatTransition(current: World, sequence: number | undefined): CombatTransition {
  const combat = current.combat;
  return combat !== undefined && combat.sequence === sequence ? combat.transition : undefined;
}

const empty: World = Object.freeze({}),
  observe = (previous: World, source: ObservationSource, message: Message | undefined): World => {
    const { elapsedMs, kind, sequence } = source,
      event = message?.event;
    // Keep the original receipt time across ticks so consumers can distinguish old evidence.
    if (event?.type === "InCombat") {
      const transition = detectCombatTransition(
        previous.combat?.event.inGameCombat,
        event.inGameCombat,
      );
      const start = transition === "entered" ? { elapsedMs, sequence } : previous.combat?.start;
      const observation = { elapsedMs, event, kind, sequence, transition };
      return Object.freeze({
        ...previous,
        combat: Object.freeze(
          event.inGameCombat && start !== undefined
            ? { ...observation, start: Object.freeze(start) }
            : observation,
        ),
      });
    }
    if (event?.type === "ChangeMap") {
      return Object.freeze({
        ...previous,
        map: Object.freeze({ elapsedMs, event, kind, sequence }),
      });
    }
    if (event?.type === "PartyChanged") {
      const roster = produce(event, (draft) => {
        for (const member of draft.party) {
          member.id = contentHex(member.id, 8);
        }
      });
      return Object.freeze({
        ...previous,
        actorJobs: actorJobs.observeRoster(previous.actorJobs ?? actorJobs.empty, roster, source),
        party: Object.freeze({ elapsedMs, event: roster, kind, sequence }),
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
        members: Object.freeze(members.map((id) => contentHex(id, 8))),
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
      nextSnapshots = statusSnapshots.observe(snapshots, event, source),
      previousJobs = previous.actorJobs ?? actorJobs.empty,
      nextJobs = actorJobs.observeLog(previousJobs, event, source);
    if (
      nextPositions === positions &&
      nextEffects === effects &&
      nextSnapshots === snapshots &&
      nextJobs === previousJobs
    ) {
      return previous;
    }
    const next = { ...previous };
    if (nextJobs !== previousJobs) {
      next.actorJobs = nextJobs;
    }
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
    const {
        gauge: _gauge,
        unboundJob: _unboundJob,
        party: _party,
        partyList,
        player: _player,
        actorJobs: observedJobs,
        ...environment
      } = previous,
      retained =
        identity === "established"
          ? actorJobs.withdrawRoster(observedJobs ?? actorJobs.empty)
          : actorJobs.empty;
    // A numbered list can arrive after territory entry but before the initial player ID.
    if (identity === "established" && partyList !== undefined) {
      return Object.freeze({ ...environment, actorJobs: retained, partyList });
    }
    return Object.freeze({ ...environment, actorJobs: retained });
  },
  observePlayer = (
    previous: World,
    id: string | undefined,
    { elapsedMs, sequence }: Readonly<{ elapsedMs: number; sequence: number | undefined }>,
  ): World => {
    if (id === undefined || sequence === undefined) {
      return previous;
    }
    const actorId = normalizeActorId(id);
    return actorId === undefined
      ? previous
      : Object.freeze({
          ...previous,
          // A primary-player observation establishes identity before any job is known.
          actorJobs: actorJobs.establishPlayer(
            previous.actorJobs ?? actorJobs.empty,
            actorId,
            sequence,
          ),
          player: Object.freeze({ elapsedMs, id: actorId, sequence }),
        });
  },
  observeLocalJob = (
    previous: World,
    job: number,
    source: Pick<ObservationSource, "elapsedMs" | "sequence">,
    jobSource: "playerStats" | "repository",
  ): World => {
    if (previous.player?.id !== undefined) {
      return Object.freeze({
        ...previous,
        actorJobs: actorJobs.observePlayer(
          previous.actorJobs ?? actorJobs.empty,
          previous.player.id,
          job,
          source,
          jobSource,
        ),
      });
    }
    const { elapsedMs, sequence } = source;
    return Object.freeze({
      ...previous,
      unboundJob: Object.freeze({ elapsedMs, job, source: jobSource, sequence }),
    });
  },
  withdrawRoster = (
    previous: World,
    receipt: Pick<ObservationSource, "elapsedMs" | "sequence">,
    reason?: string,
  ): World => {
    const { party: _party, ...remaining } = previous;
    return Object.freeze({
      ...remaining,
      actorJobs: actorJobs.withdrawRoster(
        previous.actorJobs ?? actorJobs.empty,
        reason === undefined ? undefined : { ...receipt, reason },
      ),
    });
  },
  queries = (current: World, elapsedMs: number, encounterSequenceFloor = 0) =>
    Object.freeze({
      player: actorView(
        current.actorJobs ?? actorJobs.empty,
        current.player?.id,
        elapsedMs,
        current.unboundJob,
      ),
      actor: (id: string | undefined) =>
        actorView(
          current.actorJobs ?? actorJobs.empty,
          id === undefined ? undefined : normalizeActorId(id),
          elapsedMs,
        ),
      jobDiagnostics: () => (current.actorJobs ?? actorJobs.empty).issues,
      actorPosition: (
        actorId: string,
        { maxAgeMs, scope = "encounter" }: { maxAgeMs: number; scope?: "encounter" | "territory" },
      ) =>
        actorPositions.lookup(current.actorPositions ?? actorPositions.empty, actorId, {
          elapsedMs,
          maxAgeMs,
          minimumSequence: scope === "encounter" ? encounterSequenceFloor : 0,
        }),
      combatState: (maxAgeMs?: number) => observationFreshness(current.combat, elapsedMs, maxAgeMs),
      combatStart: () => {
        const start = current.combat?.start;
        return start !== undefined && start.sequence >= encounterSequenceFloor ? start : undefined;
      },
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
      latestStatusApplication: (targetId: string, effectIds: readonly string[]) =>
        statusEffects.latestApplication(
          current.statusEffects ?? statusEffects.empty,
          targetId,
          effectIds,
        ),
    }),
  world = {
    combatTransition,
    clearPlayer,
    empty,
    observe,
    observeActor,
    observeLocalJob,
    observePartyList,
    observePlayer,
    queries,
    withdrawRoster,
  };

export { world };
