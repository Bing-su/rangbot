import type { sessionState } from "./session-state";

type Session = ReturnType<typeof sessionState.create>;
type OwnedOutputs = Pick<Session, "outputOwners" | "alertChanges">;

// Keep keyed alert correction and owner closure consistent across rules and cues.
const maximumOwnedEntries = 4096;

const outputKey = (owner: string, id: string) => JSON.stringify(["encounter", owner, id]);

const retract = (target: OwnedOutputs, ownerId: string, id: string) => {
  const key = outputKey(ownerId, id);
  if (target.outputOwners.get(key)?.active === true) {
    target.outputOwners.set(key, { ownerId, active: false });
    target.alertChanges.push({ id: key, kind: "retract" });
  }
};

const upsert = (
  target: OwnedOutputs,
  ownerId: string,
  key: string,
  alert: ReturnType<typeof sessionState.createAlert>,
) => {
  const id = outputKey(ownerId, key),
    previous = target.outputOwners.get(id);
  const replacement = previous?.active === true ? "updated" : "restored";
  target.outputOwners.set(id, { ownerId, active: true });
  target.alertChanges.push({
    id,
    kind: "upsert",
    operation: previous === undefined ? "emitted" : replacement,
    alert: previous === undefined ? alert : { ...alert, speechKey: undefined, sound: undefined },
  });
};

const retractClosedOutputs = (target: OwnedOutputs, previous: Pick<Session, "outputOwners">) => {
  for (const [id, output] of previous.outputOwners) {
    if (
      output.active &&
      !target.outputOwners.has(id) &&
      !target.alertChanges.some((change) => change.id === id && change.kind === "retract")
    ) {
      target.alertChanges.push({ id, kind: "retract" });
    }
  }
};

const deliverKeyedCues = (
  target: OwnedOutputs & Pick<Session, "pending" | "elapsedMs">,
  active: (id: string) => boolean,
  throughMs = target.elapsedMs,
) => {
  target.pending = target.pending.filter(({ outputId, timelineOwner, dueMs, ...alert }) => {
    if (outputId === undefined || timelineOwner === undefined || dueMs > throughMs) {
      return true;
    }
    if (active(timelineOwner.scopeId)) {
      const key = outputKey(timelineOwner.scopeId, outputId);
      if (target.outputOwners.has(key) || target.outputOwners.size < maximumOwnedEntries) {
        upsert(target, timelineOwner.scopeId, outputId, { ...alert, dueMs, timelineOwner });
      }
    }
    return false;
  });
};

const ruleOutputs = {
  maximumOwnedEntries,
  outputKey,
  retract,
  upsert,
  retractClosedOutputs,
  deliverKeyedCues,
};
export { ruleOutputs };
