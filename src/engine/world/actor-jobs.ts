import { normalizeActorId } from "$src/engine/actor-id";
import type { LogEvent } from "$src/engine/log/log-event";
import type { overlayEvent } from "$src/engine/overlay/overlay-event";
import { z } from "zod";

type Receipt = Readonly<{ elapsedMs: number; sequence: number }>;
type JobSource =
  | "playerStats"
  | "repository"
  | "addedCombatant"
  | "combatantMemory"
  | "partyRoster";
type JobObservation = Receipt & Readonly<{ job: number; source: JobSource }>;
type ActorRecord = Readonly<{ generation: number; observation?: JobObservation; removed?: true }>;
type Records = Readonly<Partial<Record<string, ActorRecord>>>;
type Issue = Receipt & Readonly<{ reason: string; actorId?: string }>;
type State = Readonly<{ records: Records; issues: readonly Issue[] }>;
type Roster = Extract<z.output<typeof overlayEvent.schema>, { type: "PartyChanged" }>;

const jobSchema = z.number().int().min(0).max(255),
  decimalJob = z.string().regex(/^\d+$/).transform(Number).pipe(jobSchema),
  hexJob = z
    .string()
    .regex(/^[0-9a-f]+$/i)
    .transform((value) => Number.parseInt(value, 16))
    .pipe(jobSchema),
  empty: State = Object.freeze({ records: Object.freeze({}), issues: Object.freeze([]) }),
  establishPlayer = (previous: State, id: string, sequence: number): State => {
    const record = previous.records[id];
    if (record !== undefined && !record.removed) {
      return previous;
    }
    return Object.freeze({
      ...previous,
      records: Object.freeze({
        ...previous.records,
        [id]: Object.freeze({ generation: sequence }),
      }),
    });
  },
  withoutJob = (record: ActorRecord): ActorRecord => {
    const { observation: _job, ...identity } = record;
    return Object.freeze(identity);
  },
  put = (records: Records, id: string, observation: JobObservation): Records =>
    Object.freeze({
      ...records,
      [id]: Object.freeze({
        generation: records[id]?.removed
          ? observation.sequence
          : (records[id]?.generation ?? observation.sequence),
        observation,
      }),
    }),
  withdrawRoster = (previous: State, issue?: Issue): State =>
    Object.freeze({
      records: Object.freeze(
        Object.fromEntries(
          Object.entries(previous.records).map(([id, record]) => [
            id,
            record?.observation?.source === "partyRoster" ? withoutJob(record) : record,
          ]),
        ),
      ),
      issues: Object.freeze(issue === undefined ? [] : [Object.freeze(issue)]),
    }),
  observeRoster = (previous: State, event: Roster, receipt: Receipt): State => {
    const members = event.party.map(({ id, job }) => ({ actorId: normalizeActorId(id), job })),
      ids = new Set(
        members.flatMap((member) => (member.actorId === undefined ? [] : [member.actorId])),
      );
    // Withdraw only roster-dependent values; a newer memory/log observation survives roster omission.
    const records: Partial<Record<string, ActorRecord>> = Object.fromEntries(
      Object.entries(previous.records).map(([id, record]) => [
        id,
        record?.observation?.source === "partyRoster" && !ids.has(id) ? withoutJob(record) : record,
      ]),
    );
    for (const member of members) {
      if (member.actorId !== undefined) {
        // Mutate only the private batch; older snapshots and their records remain immutable.
        records[member.actorId] = Object.freeze({
          generation: records[member.actorId]?.removed
            ? receipt.sequence
            : (records[member.actorId]?.generation ?? receipt.sequence),
          observation: Object.freeze({ ...receipt, job: member.job, source: "partyRoster" }),
        });
      }
    }
    return Object.freeze({ records: Object.freeze(records), issues: Object.freeze([]) });
  },
  observePlayer = (
    previous: State,
    id: string,
    job: number,
    receipt: Receipt,
    source: "playerStats" | "repository",
  ): State => {
    const key = normalizeActorId(id);
    return key === undefined
      ? previous
      : Object.freeze({
          records: put(previous.records, key, Object.freeze({ ...receipt, job, source })),
          issues: Object.freeze([]),
        });
  },
  jobFields = (
    event: Extract<LogEvent, { kind: "AddedCombatant" | "CombatantMemory" }>,
  ): readonly string[] => {
    if (event.kind === "AddedCombatant") {
      return event.job === "" ? [] : [event.job];
    }
    return event.entries.filter(([key]) => key === "Job").map(([, value]) => value);
  },
  observeJobField = (
    previous: State,
    id: string,
    event: Extract<LogEvent, { kind: "AddedCombatant" | "CombatantMemory" }>,
    receipt: Receipt,
  ): State => {
    const isAdd = event.kind === "AddedCombatant" || event.change === "Add",
      fields = jobFields(event),
      records: Records = isAdd
        ? { ...previous.records, [id]: Object.freeze({ generation: receipt.sequence }) }
        : previous.records;
    if (fields.length === 0) {
      return Object.freeze({ records: Object.freeze(records), issues: Object.freeze([]) });
    }
    const decoded = (event.kind === "AddedCombatant" ? hexJob : decimalJob).safeParse(fields[0]);
    if (fields.length !== 1 || !decoded.success) {
      const record: ActorRecord = records[id] ?? { generation: receipt.sequence };
      return Object.freeze({
        records: Object.freeze({ ...records, [id]: withoutJob(record) }),
        issues: Object.freeze([
          Object.freeze({
            ...receipt,
            actorId: id,
            reason: "Invalid or duplicate actor Job field",
          }),
        ]),
      });
    }
    return Object.freeze({
      records: put(
        records,
        id,
        Object.freeze({
          ...receipt,
          job: decoded.data,
          source: event.kind === "AddedCombatant" ? "addedCombatant" : "combatantMemory",
        }),
      ),
      issues: Object.freeze([]),
    });
  },
  observeLog = (previous: State, event: LogEvent, receipt: Receipt): State => {
    if (
      event.kind !== "AddedCombatant" &&
      event.kind !== "RemovedCombatant" &&
      event.kind !== "CombatantMemory"
    ) {
      return previous;
    }
    const id = normalizeActorId(event.id);
    if (id === undefined) {
      return previous;
    }
    if (
      event.kind === "RemovedCombatant" ||
      (event.kind === "CombatantMemory" && event.change === "Remove")
    ) {
      return Object.freeze({
        records: Object.freeze({
          ...previous.records,
          [id]: Object.freeze({ generation: receipt.sequence, removed: true as const }),
        }),
        issues: Object.freeze([]),
      });
    }
    return observeJobField(previous, id, event, receipt);
  },
  actorJobs = { empty, establishPlayer, observeLog, observePlayer, observeRoster, withdrawRoster };

export { actorJobs };
export type { JobObservation, State as ActorJobs };
