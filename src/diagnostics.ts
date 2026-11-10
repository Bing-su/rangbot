type DiagnosticKind =
  | "connecting"
  | "connected"
  | "timeout"
  | "reconnecting"
  | "inputError"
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
}

interface AlertEntry {
  readonly display: boolean;
  readonly key: string;
  readonly severity: "info" | "alert" | "alarm" | undefined;
  readonly time: number;
}

const limit = 100,
  append = (entries: readonly DiagnosticEntry[], kind: DiagnosticKind, time: number) => {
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
      kind === "timelineError" ||
      kind === "overlayError" ||
      kind === "speechError" ||
      kind === "soundError" ||
      kind === "settingsError"
    ) {
      level = "error";
    }
    return [...entries, { kind, level, time }].slice(-limit);
  },
  appendAlert = (entries: readonly AlertEntry[], entry: AlertEntry) =>
    [...entries, entry].slice(-limit),
  diagnostics = { append, appendAlert };

export { diagnostics };
