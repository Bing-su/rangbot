import type { diagnostics } from "$src/diagnostics";
import { chatRules } from "$src/engine/chat/chat-rules";
import { type RouteDefinition, router } from "$src/engine/encounter-router";
import { createReplayRecorder } from "$src/engine/replay-recording";
import type { SessionContextInput } from "$src/engine/session/session-schema";
import { hostClient } from "$src/host/host-client";
import type { Observations } from "$src/lib/diagnostics/act-diagnostics";
import type { PluginLanguage } from "$src/settings/language-preferences";
import { isEqual } from "es-toolkit";
import { buildRevision } from "virtual:rangbot-build";

type LiveState = ReturnType<typeof router.create>;
type RoutedFrame = ReturnType<typeof router.step>;
type LiveInput = Parameters<Parameters<typeof hostClient.listenInput>[0]>[0];
type RecordInput = Exclude<LiveInput, "invalid" | { kind: "inputStarted" | "inputConfigError" }>;
type Counts = Parameters<Parameters<typeof hostClient.listen>[0]>[0];
type Recorder = ReturnType<typeof createReplayRecorder>;
type RecordingState = Readonly<{ status: Recorder["status"] | "idle" | "armed"; bytes: number }>;

interface ConnectionOptions {
  encounters: () => readonly RouteDefinition[];
  context: () => SessionContextInput;
  contentLanguage: () => string;
  diagnostic: (
    kind: ReturnType<typeof diagnostics.append>[number]["kind"],
    detail?: string,
  ) => void;
  connected: () => void;
  cleared: () => void;
  frame: (next: RoutedFrame, event: RecordInput) => void;
}

export type ConnectionStatus =
  | "waitingForAct"
  | "unavailable"
  | "connecting"
  | "waiting"
  | "ready"
  | "lost";
interface LiveConnection {
  readonly status: ConnectionStatus;
  start: (options: ConnectionOptions) => () => void;
  setContext: (context: SessionContextInput) => void;
  recordNextSession: () => void;
  stopRecording: () => void;
  discardRecording: () => void;
  recordingSnapshot: () => ReturnType<Recorder["snapshot"]> | undefined;
  readonly recording: RecordingState;
  readonly state: LiveState | undefined;
  readonly failed: boolean;
  readonly revision: number;
  readonly detectedLogLanguage: PluginLanguage | undefined;
  readonly canControlOverlays: boolean;
  readonly counts: Counts | undefined;
  readonly observed: Observations;
}

const pendingQueries = (state: LiveState | undefined) =>
  state?.sessions.flatMap(({ session }) =>
    session.logRuleTasks.flatMap((task) => task.query?.id ?? []),
  ) ?? [];

const cancelPositionQueries = (previous: LiveState | undefined, current?: LiveState) => {
  if (previous === undefined) {
    return;
  }
  const pending = new Set(pendingQueries(current));
  for (const id of pendingQueries(previous)) {
    if (previous.sourceId !== current?.sourceId || !pending.has(id)) {
      hostClient.cancelPositionQuery(previous.sourceId, id);
    }
  }
};

const requestPositions = (previous: LiveState, next: RoutedFrame) => {
  cancelPositionQueries(previous, next.state);
  if (next.state.session.zoneId === undefined) {
    return;
  }
  for (const request of next.state.session.positionRequests) {
    hostClient.requestPositions(next.state.sourceId, next.state.session.zoneId, request);
  }
};

// Own the host subscription and clock together so unmounting also stops recovery attempts.
const createLiveConnection = (): LiveConnection => {
  let recorder: Recorder | undefined;
  let requestedRecording = false;
  let recordedLanguage: string | undefined;
  let recording = $state<RecordingState>({ status: "idle", bytes: 0 });
  const refreshRecording = () => {
    recording = {
      status: requestedRecording ? "armed" : (recorder?.status ?? "idle"),
      bytes: recorder?.bytes ?? 0,
    };
  };
  const closeRecording = () => {
    recorder?.stop();
    refreshRecording();
  };
  const beginRecording = (current: LiveState, contentLanguage: () => string) => {
    closeRecording();
    if (!requestedRecording) {
      return;
    }
    requestedRecording = false;
    try {
      recordedLanguage = contentLanguage();
      recorder = createReplayRecorder({
        revision: buildRevision,
        contentLanguage: recordedLanguage,
        formatVersion: 1,
        encounterIds: current.entries.map(({ id }) => id),
        sourceId: current.sourceId,
        context: current.sourceSession.context,
      });
      refreshRecording();
    } catch {
      recorder = undefined;
      recording = { status: "invalidInput", bytes: 0 };
    }
  };
  let state: LiveState | undefined = $state(),
    detectedLogLanguage: PluginLanguage | undefined = $state(),
    failed = $state(false),
    connectingSince: number | undefined = $state(),
    revision = $state(0),
    counts: Counts | undefined = $state(),
    observed: Observations = $state({
      disconnected: false,
      firstProcessed: undefined,
      inputSequence: undefined,
      inputSource: undefined,
      lostSource: undefined,
      processedThrough: undefined,
      recovered: false,
      rejectedSequence: undefined,
    });
  const setContext = (context: SessionContextInput) => {
    if (state !== undefined) {
      const next = router.setContext(state, context);
      if (!isEqual(state.sourceSession.context, next.sourceSession.context)) {
        closeRecording();
      }
      state = next;
    }
  };
  const start = (options: ConnectionOptions) => {
    let lastInputAt = 0,
      reconnectPending = false,
      lastReconnectAttempt: number | undefined,
      prepared: ReturnType<typeof router.prepare> | undefined,
      preparationError: string | undefined;
    const inputTimeoutMs = 3000;
    const clear = () => {
      closeRecording();
      cancelPositionQueries(state);
      state = undefined;
      detectedLogLanguage = undefined;
      observed = {
        ...observed,
        firstProcessed: undefined,
        inputSequence: undefined,
        processedThrough: undefined,
      };
      options.cleared();
      failed = true;
    };
    const reportInputFailure = () => {
      if (preparationError === undefined) {
        options.diagnostic("inputError");
      } else {
        options.diagnostic("inputPreparationError", preparationError);
        preparationError = undefined;
      }
    };
    const fail = () => {
      reportInputFailure();
      // Retry on a heartbeat after cooldown even if a bad record already cleared state.
      reconnectPending = true;
      lastReconnectAttempt = performance.now();
      clear();
    };
    const requestStart = () => {
      try {
        // Content is fixed for this subscription; a new source gets only fresh runtime state and current context.
        prepared ??= router.prepare(options.encounters());
        router.createPrepared(prepared, "validation", options.context());
        return hostClient.requestStart(
          chatRules.fromSessions(prepared.map(({ initialSession }) => initialSession)),
        );
      } catch (error) {
        preparationError = error instanceof Error ? error.message : String(error);
        return false;
      }
    };
    const connect = (sourceId: string, logLanguage: PluginLanguage | undefined) => {
      detectedLogLanguage = logLanguage;
      connectingSince = undefined;
      options.diagnostic("connected");
      reconnectPending = false;
      lastReconnectAttempt = undefined;
      observed = {
        ...observed,
        firstProcessed: undefined,
        inputSequence: undefined,
        inputSource: sourceId,
        processedThrough: undefined,
        recovered: false,
        rejectedSequence: undefined,
      };
      lastInputAt = performance.now();
      try {
        if (prepared === undefined) {
          throw new Error("Input started before content preparation");
        }
        state = router.createPrepared(prepared, sourceId, options.context());
      } catch {
        fail();
        return;
      }
      failed = false;
      beginRecording(state, options.contentLanguage);
      options.connected();
    };
    const observeInput = (next: RoutedFrame, event: RecordInput) => {
      lastInputAt = performance.now();
      if (next.outcome === "discontinuity" || event.kind === "sourceLost") {
        const sourceLost =
          event.kind === "sourceLost" &&
          next.state.session.cleared &&
          next.state.session.alerts.length === 0;
        observed = {
          ...observed,
          disconnected: sourceLost || observed.disconnected,
          firstProcessed: undefined,
          inputSequence: undefined,
          lostSource: sourceLost ? event.sourceId : observed.lostSource,
          processedThrough: undefined,
          recovered: false,
        };
        return;
      }
      observed = {
        ...observed,
        firstProcessed: observed.firstProcessed ?? event.sequence,
        processedThrough: event.sequence,
      };
      const record = next.state.session.record,
        message = next.state.session.messages[0]?.event.type;
      // Wrapped LogLine input carries the same game evidence as its numbered record.
      const gameLog =
        record !== undefined &&
        !["32", "249", "250", "251", "252", "253", "254", "256"].includes(record.lineType);
      const gameEvent =
        event.kind === "overlayEvent" &&
        message !== undefined &&
        !["LogLine", "GameVersion", "BroadcastMessage", "ImportedLogLines", "CombatData"].includes(
          message,
        );
      if (next.outcome === "processed" && (gameLog || gameEvent)) {
        observed = {
          ...observed,
          inputSequence: event.sequence,
          recovered: observed.disconnected && observed.lostSource !== event.sourceId,
        };
      }
    };
    const applyRecord = (current: LiveState, event: RecordInput) => {
      const next = router.step(current, event);
      if (recorder?.status === "recording" && options.contentLanguage() !== recordedLanguage) {
        closeRecording();
      }
      if (recorder?.status === "recording") {
        recorder.append(event, current.sourceSession.context.logLanguage);
        refreshRecording();
        if (event.kind === "sourceLost") {
          closeRecording();
        }
      }
      options.frame(next, event);
      state = next.state;
      requestPositions(current, next);
      observeInput(next, event);
      if (event.kind === "sourceLost") {
        detectedLogLanguage = undefined;
      }
    };
    const receive = (event: LiveInput) => {
      if (event === "invalid" || event.kind === "inputConfigError") {
        if (event !== "invalid") {
          preparationError = event.detail;
        }
        revision += 1;
        connectingSince = undefined;
        fail();
        return;
      }
      // A lost source cannot restore territory state or keep the connection alive.
      if (event.sourceId === observed.lostSource) {
        return;
      }
      if (event.kind === "inputStarted") {
        revision += 1;
        connect(event.sourceId, event.logLanguage ?? undefined);
        return;
      }
      if (state === undefined || event.sourceId !== state.sourceId) {
        return;
      }
      // Ignore other sources before invalidating the pending image for this source.
      revision += 1;
      try {
        applyRecord(state, event);
      } catch {
        observed = { ...observed, rejectedSequence: event.sequence };
        fail();
      }
    };
    const observeLogLanguage = (update: NonNullable<Counts["gameLogLanguage"]>) => {
      if (state?.sourceId !== update.sourceId || observed.lostSource === update.sourceId) {
        return;
      }
      const detected = update.locale ?? undefined;
      if (detected !== detectedLogLanguage) {
        detectedLogLanguage = detected;
        const logLanguage = options.context().logLanguage;
        // Automatic observations are recorded at the next input. User edits still end recording.
        if (logLanguage !== state.sourceSession.context.logLanguage) {
          state = router.setContext(state, { ...state.sourceSession.context, logLanguage });
        }
      }
    };
    const heartbeat = (value: Counts) => {
      counts = value;
      if (value.gameLogLanguage !== undefined) {
        observeLogLanguage(value.gameLogLanguage);
      }
      if (
        reconnectPending &&
        connectingSince === undefined &&
        (lastReconnectAttempt === undefined ||
          performance.now() - lastReconnectAttempt >= inputTimeoutMs)
      ) {
        lastReconnectAttempt = performance.now();
        connectingSince = lastReconnectAttempt;
        options.diagnostic("reconnecting");
        if (!requestStart()) {
          connectingSince = undefined;
          reportInputFailure();
        }
      }
    };
    const checkTimeout = () => {
      if (
        (state !== undefined && performance.now() - lastInputAt > inputTimeoutMs) ||
        (connectingSince !== undefined && performance.now() - connectingSince > inputTimeoutMs)
      ) {
        connectingSince = undefined;
        options.diagnostic("timeout");
        reconnectPending = true;
        lastReconnectAttempt = undefined;
        clear();
      }
    };
    const stopHost = hostClient.listen(heartbeat);
    const stopInput = hostClient.listenInput(
      receive,
      () => {
        connectingSince = performance.now();
        options.diagnostic("connecting");
      },
      requestStart,
    );
    const watchdog = globalThis.setInterval(checkTimeout, 250);
    return () => {
      closeRecording();
      cancelPositionQueries(state);
      stopHost();
      stopInput();
      globalThis.clearInterval(watchdog);
    };
  };
  return {
    start,
    setContext,
    recordNextSession: () => {
      closeRecording();
      requestedRecording = true;
      refreshRecording();
    },
    stopRecording: () => {
      requestedRecording = false;
      closeRecording();
    },
    recordingSnapshot: () => recorder?.snapshot(),
    discardRecording: () => {
      requestedRecording = false;
      recorder = undefined;
      refreshRecording();
    },
    get recording(): RecordingState {
      return recording;
    },
    get state(): LiveState | undefined {
      return state;
    },
    get failed(): boolean {
      return failed;
    },
    get revision(): number {
      return revision;
    },
    get status(): ConnectionStatus {
      if (connectingSince !== undefined) {
        return "connecting";
      }
      if (failed || (observed.disconnected && observed.lostSource === observed.inputSource)) {
        return "lost";
      }
      if (!state) {
        return counts ? "unavailable" : "waitingForAct";
      }
      return observed.inputSequence === undefined ? "waiting" : "ready";
    },
    get detectedLogLanguage() {
      return detectedLogLanguage;
    },
    get canControlOverlays() {
      return counts !== undefined && this.status !== "unavailable";
    },
    get counts(): Counts | undefined {
      return counts;
    },
    get observed(): Observations {
      return observed;
    },
  };
};

export { createLiveConnection };
export type { RecordInput, RoutedFrame };
