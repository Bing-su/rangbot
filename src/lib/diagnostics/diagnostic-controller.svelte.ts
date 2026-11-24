import { hostClient } from "$src/host/host-client";
import { actDiagnostics } from "$src/lib/diagnostics/act-diagnostics";
import type { Check, Observations, Result, Run } from "$src/lib/diagnostics/act-diagnostics";
import type { OverlayFrame } from "$src/lib/overlay/overlay-frame";
import type { settingsController } from "$src/lib/settings/settings-controller.svelte";

type PreviewKind = "overlay" | "speech" | "sound";
type PreviewReport = (status: Run["results"][number]["status"], code: string) => void;
interface Options {
  preferences: ReturnType<typeof settingsController.create>;
  observations: () => Observations;
  frame: () => OverlayFrame;
  preview: (kind: PreviewKind, report: PreviewReport) => Promise<void>;
}
interface DiagnosticState {
  tab: string;
  recordExecution: boolean;
  runs: Run[];
  running: boolean;
  hostInfo: Run["environment"] | undefined;
  logFilter: { runId: string; testId: string } | undefined;
  hostLogEntries: Parameters<Parameters<typeof hostClient.listenPluginLog>[0]>[0];
}
const readDiagnosticHost = async (waitForPackets: boolean) => {
  const initial = await hostClient.probe();
  if (
    waitForPackets &&
    initial.status === "received" &&
    initial.evidence.packetProfile === "Active" &&
    initial.evidence.packetCallbacks === 0
  ) {
    // Allow the current connection a bounded receive window without starting a capture.
    await new Promise((resolve) => setTimeout(resolve, 1500));
    return hostClient.probe();
  }
  return initial;
};

// Keep run history outside mounted panels so switching tabs preserves diagnostic evidence.
const create = (options: Options) => {
  const state = $state<DiagnosticState>({
    tab: "test",
    recordExecution: false,
    runs: [],
    running: false,
    hostInfo: undefined,
    logFilter: undefined,
    hostLogEntries: [],
  });
  const executeDiagnostic = async (check?: Check) => {
    if (state.running) {
      return;
    }
    state.running = true;
    const runId = crypto.randomUUID();
    const startedAt = new Date().toISOString();
    const start = performance.now();
    try {
      const probe = await readDiagnosticHost(check === undefined || check === "packets").catch(
        () => ({ status: "sendFailed" as const }),
      );
      const elapsed = Math.round(performance.now() - start);
      const results = (check === undefined ? actDiagnostics.checks : [check]).flatMap((item) => {
        const collected = actDiagnostics.collect(
          item,
          probe,
          options.observations(),
          options.preferences.state.surfaceSizes.timeline,
        );
        const recordedAt = new Date().toISOString();
        return collected.map((result) => ({ result, recordedAt }));
      });
      if (check === undefined || check === "overlay") {
        results.push({
          result: await actDiagnostics.canvas(options.frame()),
          recordedAt: new Date().toISOString(),
        });
      }
      const stamped: Run["results"][number][] = [];
      for (const { result, recordedAt } of results) {
        stamped.push({
          ...result,
          recordedAt,
          durationMs: result.testId === "connection.webview" ? elapsed : result.durationMs,
          logIds: [`${runId}:${result.testId}`, ...(result.logIds ?? [])],
        });
      }
      const selection = check ?? "all";
      const run: Run = {
        environment: actDiagnostics.environment(
          probe.status === "received" ? probe.evidence : undefined,
        ),
        results: stamped,
        runId,
        schemaVersion: 1,
        selection,
        startedAt,
      };
      state.runs = [run, ...state.runs.filter((previous) => previous.selection !== selection)];
      state.logFilter = undefined;
    } finally {
      state.running = false;
    }
  };

  const showDiagnosticLog = (runId: string, testId: string) => {
    state.logFilter = { runId, testId };
    state.tab = "log";
  };

  const showPluginInfo = async (section: string) => {
    if (section !== "info") {
      return;
    }
    const reply = await hostClient.probe().catch(() => ({ status: "sendFailed" as const }));
    state.hostInfo = actDiagnostics.environment(
      reply.status === "received" ? reply.evidence : undefined,
    );
  };

  const recordDiagnosticAction = (runId: string, result: Result) => {
    const next: Run[] = [];
    for (const run of state.runs) {
      if (run.runId === runId) {
        const entry = {
          ...result,
          recordedAt: new Date().toISOString(),
          logIds: [`${runId}:${result.testId}`],
        };
        next.push({
          ...run,
          results: [...run.results.filter(({ testId }) => testId !== result.testId), entry],
        });
      } else {
        next.push(run);
      }
    }
    state.runs = next;
  };

  const previewDiagnostic = async (runId: string, kind: PreviewKind) => {
    const start = performance.now();
    const report = (status: Run["results"][number]["status"], code: string) =>
      recordDiagnosticAction(runId, {
        code,
        durationMs: Math.round(performance.now() - start),
        mode: "live",
        status,
        testId: kind === "overlay" ? "overlay.preview" : `audio.${kind}`,
      });
    await options.preview(kind, report);
  };
  const start = () =>
    hostClient.listenPluginLog((entries) => {
      state.hostLogEntries = entries;
    });
  return {
    state,
    start,
    executeDiagnostic,
    showDiagnosticLog,
    showPluginInfo,
    recordDiagnosticAction,
    previewDiagnostic,
  };
};
const diagnosticController = { create };
export { diagnosticController };
export type { PreviewKind, PreviewReport };
