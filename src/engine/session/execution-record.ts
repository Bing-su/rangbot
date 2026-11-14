import type { sessionState } from "./session-state";

type Session = ReturnType<typeof sessionState.create>;
type RecordedAlert = { contentId: string | undefined; messageKey: string; dueMs: number };
interface ExecutionRecord {
  sequence: Session["sequence"];
  inputKind: Session["inputKind"];
  receivedAtMs: number;
  cleared: boolean;
  trace: Session["ruleTrace"];
  requests: (Pick<
    Session["positionRequests"][number],
    "requestId" | "issuedSequence" | "maxAgeMs" | "timeoutMs" | "expiresAtMs" | "notBeforeMs"
  > & { selection: string; required: readonly string[] | undefined })[];
  alerts: RecordedAlert[];
  changes: (
    | { id: string; kind: "retract" }
    | { id: string; kind: "upsert"; alert: RecordedAlert }
  )[];
  failures: Session["contentFailures"];
}

// Record decisions, not world snapshots, captured values, names or raw combat logs.
const recordAlert = ({
  contentId,
  messageKey,
  dueMs,
}: Session["alerts"][number]): RecordedAlert => ({ contentId, messageKey, dueMs });
const executionRecord = (frame: Session): ExecutionRecord => {
  return {
    sequence: frame.sequence,
    inputKind: frame.inputKind,
    receivedAtMs: frame.elapsedMs,
    cleared: frame.cleared,
    trace: frame.ruleTrace,
    requests: frame.positionRequests.map(
      ({
        requestId,
        issuedSequence,
        maxAgeMs,
        timeoutMs,
        expiresAtMs,
        notBeforeMs,
        ...selection
      }) => {
        let kind = "name";
        if ("actorIds" in selection) {
          kind = "actors";
        } else if ("bnpcId" in selection) {
          kind = "npc";
        }
        return {
          requestId,
          issuedSequence,
          maxAgeMs,
          timeoutMs,
          expiresAtMs,
          notBeforeMs,
          required: "required" in selection ? selection.required : undefined,
          selection: kind,
        };
      },
    ),
    alerts: frame.alerts.map(recordAlert),
    changes: frame.alertChanges.map((change) =>
      change.kind === "upsert"
        ? { id: change.id, kind: change.kind, alert: recordAlert(change.alert) }
        : { id: change.id, kind: change.kind },
    ),
    failures: frame.contentFailures,
  };
};

export { executionRecord };
