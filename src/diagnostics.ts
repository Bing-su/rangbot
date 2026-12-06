import { executionRecord } from "$src/engine/session/execution-record";

type DiagnosticKind =
  | "engineExecution"
  | "contentError"
  | "connecting"
  | "connected"
  | "timeout"
  | "reconnecting"
  | "inputError"
  | "inputPreparationError"
  | "inputLost"
  | "timelineUnresolved"
  | "timelineSkipped"
  | "timelineError"
  | "overlayError"
  | "speechError"
  | "soundError"
  | "settingsError";

interface DiagnosticEntry {
  readonly kind: DiagnosticKind;
  readonly level: "info" | "warning" | "error";
  readonly time: number;
  readonly detail?: string;
  readonly execution?: ReturnType<typeof executionRecord>;
  readonly failures?: ReturnType<typeof executionRecord>["failures"];
}

interface AlertEntry {
  readonly display: boolean;
  readonly key: string;
  readonly severity: "info" | "alert" | "alarm" | undefined;
  readonly time: number;
}

const limit = 100,
  appendEntry = (
    entries: readonly DiagnosticEntry[],
    entry: DiagnosticEntry,
  ): DiagnosticEntry[] => {
    // Frequent successful decisions must not evict errors or connection history.
    const execution = entry.kind === "engineExecution";
    const sameGroup = (item: DiagnosticEntry) => (item.kind === "engineExecution") === execution;
    let discard = entries.filter(sameGroup).length - limit + 1;
    const retained = entries.filter((item) => {
      if (discard > 0 && sameGroup(item)) {
        discard -= 1;
        return false;
      }
      return true;
    });
    return [...retained, entry];
  },
  append = (
    entries: readonly DiagnosticEntry[],
    kind: DiagnosticKind,
    time: number,
    detail?: string,
  ) => {
    let level: DiagnosticEntry["level"] = "info";
    if (
      kind === "timeout" ||
      kind === "inputLost" ||
      kind === "timelineUnresolved" ||
      kind === "timelineSkipped"
    ) {
      level = "warning";
    }
    if (
      kind === "inputError" ||
      kind === "inputPreparationError" ||
      kind === "contentError" ||
      kind === "timelineError" ||
      kind === "overlayError" ||
      kind === "speechError" ||
      kind === "soundError" ||
      kind === "settingsError"
    ) {
      level = "error";
    }
    const entry = { kind, level, time };
    return appendEntry(entries, detail === undefined ? entry : { ...entry, detail });
  },
  appendAlert = (entries: readonly AlertEntry[], entry: AlertEntry) =>
    [...entries, entry].slice(-limit),
  appendExecution = (
    entries: DiagnosticEntry[],
    frame: Parameters<typeof executionRecord>[0],
    time: number,
    recordExecution = false,
  ): DiagnosticEntry[] => {
    if (!recordExecution) {
      return frame.contentFailures.length > 0
        ? appendEntry(entries, {
            kind: "contentError",
            level: "error",
            time,
            failures: frame.contentFailures,
          })
        : entries;
    }
    if (
      frame.ruleTrace.length +
        frame.alerts.length +
        frame.alertChanges.length +
        frame.contentFailures.length +
        frame.positionRequests.length ===
        0 &&
      !frame.cleared
    ) {
      return entries;
    }
    return appendEntry(entries, {
      kind:
        frame.contentFailures.length > 0 ? ("contentError" as const) : ("engineExecution" as const),
      level: frame.contentFailures.length > 0 ? ("error" as const) : ("info" as const),
      time,
      execution: executionRecord(frame),
    });
  },
  diagnostics = { append, appendAlert, appendExecution };

export { diagnostics };
