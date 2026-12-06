import { contentHex } from "$src/engine/log/hex-field";
import type { LogEvent } from "$src/engine/log/log-event";

type Snapshot = Extract<
  LogEvent,
  { kind: "StatusEffect" | "StatusList3" | "StatusEffectListForay3" }
>;
type Receipt = Readonly<{ elapsedMs: number; sequence: number }>;
type Observation = Receipt & Readonly<{ coverage: "unknown"; event: Readonly<Snapshot> }>;
type Snapshots = Readonly<Partial<Record<string, Observation>>>;

const empty: Snapshots = Object.freeze({}),
  targetOf = (event: Snapshot): string => {
    if (event.kind === "StatusEffect") {
      return event.targetId;
    }
    return event.id;
  },
  // Keep the original words and family separate; a partial list cannot establish absence.
  record = (snapshots: Snapshots, event: Snapshot, receipt: Receipt): Snapshots =>
    Object.freeze({
      ...snapshots,
      [`${event.kind}:${contentHex(targetOf(event), 8)}`]: Object.freeze({
        coverage: "unknown" as const,
        elapsedMs: receipt.elapsedMs,
        event,
        sequence: receipt.sequence,
      }),
    }),
  clearTarget = (snapshots: Snapshots, actorId: string): Snapshots => {
    const suffix = `:${contentHex(actorId, 8)}`,
      keys = Object.keys(snapshots).filter((key) => key.endsWith(suffix));
    if (keys.length === 0) {
      return snapshots;
    }
    return Object.freeze(
      Object.fromEntries(Object.entries(snapshots).filter(([key]) => !keys.includes(key))),
    );
  },
  observe = (snapshots: Snapshots, event: LogEvent, receipt: Receipt): Snapshots => {
    if (
      event.kind === "AddedCombatant" ||
      event.kind === "RemovedCombatant" ||
      (event.kind === "CombatantMemory" && event.change !== "Change")
    ) {
      return clearTarget(snapshots, event.id);
    }
    if (
      event.kind === "StatusEffect" ||
      event.kind === "StatusList3" ||
      event.kind === "StatusEffectListForay3"
    ) {
      return record(snapshots, event, receipt);
    }
    return snapshots;
  },
  lookup = (snapshots: Snapshots, actorId: string, family: Snapshot["kind"]) =>
    snapshots[`${family}:${contentHex(actorId, 8)}`],
  statusSnapshotEvidence = { empty, lookup, observe };

export { statusSnapshotEvidence };
