import { registry } from "$src/content/registry";
import { replay } from "$src/engine/replay";
import type { hostClient } from "$src/host/host-client";
import { drawOverlay } from "$src/lib/overlay/draw-overlay";
import type { OverlayFrame } from "$src/lib/overlay/overlay-frame";
import { settings } from "$src/settings/settings";
import { settingsStore } from "$src/settings/settings-store";
import { speech } from "$src/speech";
import { z } from "zod";

type Probe = Awaited<ReturnType<typeof hostClient.probe>>;
type HostEvidence = Extract<Probe, { status: "received" }>["evidence"];
type Evidence = Readonly<Record<string, boolean | number | string | null>>;

const checks = [
  "connection",
  "input",
  "packets",
  "overlay",
  "audio",
  "lifecycle",
  "settings",
] as const;
type Check = (typeof checks)[number];
type Result = {
  readonly testId: string;
  readonly mode: "live" | "sample";
  readonly status: "passed" | "failed" | "unavailable" | "manual" | "pending";
  readonly code: string;
  readonly durationMs: number;
  readonly fixtureId?: string;
  readonly expected?: Evidence;
  readonly actual?: Evidence;
  readonly logIds?: readonly string[];
  readonly stage?: "decode" | "deliver";
};

type Run = {
  readonly schemaVersion: 1;
  readonly runId: string;
  readonly selection: Check | "all";
  readonly startedAt: string;
  readonly environment: {
    readonly actVersion: string | null;
    readonly pluginVersion: string | null;
    readonly gameBuild: string | null;
    readonly region: string | null;
  };
  readonly results: readonly (Result & { readonly recordedAt: string })[];
};

type Observations = {
  readonly inputSource: string | undefined;
  readonly inputSequence: number | undefined;
  readonly firstProcessed: number | undefined;
  readonly processedThrough: number | undefined;
  readonly rejectedSequence: number | undefined;
  readonly disconnected: boolean;
  readonly lostSource: string | undefined;
  readonly recovered: boolean;
};

const live = (
    testId: string,
    status: Result["status"],
    code: string,
    actual?: Evidence,
  ): Result => {
    const result: Result = { code, durationMs: 0, mode: "live", status, testId };
    return actual === undefined ? result : { ...result, actual };
  },
  sample = (
    testId: string,
    fixtureId: string,
    expected: Evidence,
    measure: () => Evidence,
  ): Result => {
    const start = performance.now();
    try {
      const actual = measure();
      const passed = Object.entries(expected).every(([key, value]) => actual[key] === value);
      return {
        actual,
        code: passed ? "MATCH" : "SAMPLE_MISMATCH",
        durationMs: Math.round(performance.now() - start),
        expected,
        fixtureId,
        mode: "sample",
        status: passed ? "passed" : "failed",
        testId,
      };
    } catch {
      // Keep errors machine-readable and omit exception strings that may include private data.
      return {
        code: "SAMPLE_ERROR",
        durationMs: Math.round(performance.now() - start),
        expected,
        fixtureId,
        mode: "sample",
        status: "failed",
        testId,
      };
    }
  },
  timeline = () => {
    const encounter = registry.find(({ id }) => id === "summerford");
    if (encounter === undefined) {
      throw new Error("Missing diagnostic encounter");
    }
    const sourceId = "diagnostic-summerford";
    const { frames, current } = replay.runOrdered(
      encounter.encounter,
      sourceId,
      [
        { elapsedMs: 0, kind: "zoneSnapshot", sequence: 1, sourceId, zoneId: "86" },
        {
          elapsedMs: 0,
          imported: false,
          kind: "log",
          line: "[12:00:00.000] ChatLog 00:0038::rangbot start",
          sequence: 2,
          sourceId,
        },
        { elapsedMs: 1000, kind: "tick", sequence: 3, sourceId },
        { elapsedMs: 1100, kind: "sourceLost", sequence: 4, sourceId },
      ],
      { logLanguage: "en" },
    );
    return {
      alerted:
        frames[2]?.state.session.alerts.some(
          ({ messageKey }) => messageKey === "gatherAtCenter",
        ) === true,
      cleared: current.session.cleared,
      remainingAlerts: current.session.alerts.length,
    };
  },
  settingsRoundTrip = () => {
    const baseline = settings.decode(undefined);
    if (baseline.kind !== "missing") {
      throw new Error("Missing settings defaults");
    }
    let stored: string | null = null;
    const save = settingsStore.save(() => ({ setItem: (_key, value) => (stored = value) }), {
      ...baseline.value,
      contentLanguage: "ko",
      logLanguage: "unknown",
      uiLanguage: "en",
    });
    const restored = settingsStore.load(() => ({ getItem: () => stored }));
    const denied = settingsStore.save(() => {
      throw new Error("Storage unavailable");
    }, baseline.value);
    const legacyRaw = 'version = 1\nuiLanguage = "ko"';
    const legacy = settings.decode(legacyRaw);
    return {
      denied,
      unsupportedPreserved: legacy.kind === "unsupported" && legacy.raw === legacyRaw,
      languagesIndependent:
        restored.kind === "loaded" &&
        restored.value.uiLanguage === "en" &&
        restored.value.contentLanguage === "ko" &&
        restored.value.logLanguage === "unknown",
      save,
    };
  },
  connection = (probe: Probe): Result[] => {
    const statuses = {
      invalid: "failed",
      received: "passed",
      sendFailed: "failed",
      timeout: "failed",
      unavailable: "unavailable",
    } as const;
    return [
      live("connection.webview", statuses[probe.status], `PROBE_${probe.status.toUpperCase()}`),
    ];
  },
  input = (host: HostEvidence | undefined, observed: Observations): Result[] => {
    const current =
      host?.inputSource !== undefined &&
      host.inputSource !== null &&
      host.inputSource === observed.inputSource;
    const sequence = current ? observed.inputSequence : undefined;
    const receipt = sequence === undefined ? "pending" : "passed";
    return [
      live(
        "input.subscription",
        host?.processSubscribed === true ? "passed" : "unavailable",
        "PROCESS_SUBSCRIPTION",
        {
          attached: host?.processSubscribed ?? false,
          gameBuild: host?.gameBuild ?? null,
          region: host?.region ?? null,
        },
      ),
      live("input.engine-receipt", current ? receipt : "unavailable", "ENGINE_INPUT", {
        sequence: sequence ?? null,
      }),
    ];
  },
  packetDelivery = (
    family: HostEvidence["packetFamilies"][number],
    observed: Observations | undefined,
  ): Result => {
    const sequence = family.lastSequence;
    const firstSequence = family.firstSequence;
    const testId = `packets.deliver.${family.family}`;
    const actual = {
      firstSequence,
      queued: family.queued,
      queueRejected: family.queueRejected,
      sequence,
    };
    let status: Result["status"] = "pending";
    let code = "PACKET_DELIVERY_PENDING";
    if (family.queueRejected > 0) {
      status = "failed";
      code = "PACKET_QUEUE_REJECTED";
    } else if (
      firstSequence !== null &&
      sequence !== null &&
      observed?.rejectedSequence !== undefined &&
      observed.rejectedSequence >= firstSequence &&
      observed.rejectedSequence <= sequence
    ) {
      status = "failed";
      code = "PACKET_ENGINE_REJECTED";
    } else if (
      firstSequence !== null &&
      sequence !== null &&
      observed?.firstProcessed !== undefined &&
      observed.processedThrough !== undefined &&
      firstSequence >= observed.firstProcessed &&
      sequence <= observed.processedThrough
    ) {
      status = "passed";
      code = "PACKET_ENGINE_RECEIVED";
    }
    return { ...live(testId, status, code, actual), stage: "deliver" };
  },
  packetDecode = (family: HostEvidence["packetFamilies"][number], current: boolean): Result => {
    let status: Result["status"] = "pending";
    let code = family.received === 0 ? "PACKET_NOT_OBSERVED" : "PACKET_NO_OUTPUT";
    if (family.lengthMismatches > 0) {
      status = "failed";
      code = "PACKET_LENGTH_MISMATCH";
    } else if (family.decodeRejected > 0) {
      status = "failed";
      code = "PACKET_PAYLOAD_REJECTED";
    } else if (!current) {
      status = "unavailable";
      code = "PACKET_SOURCE_UNAVAILABLE";
    } else if (family.produced > 0) {
      status = "passed";
      code = "PACKET_DECODED";
    }
    return {
      ...live(`packets.decode.${family.family}`, status, code, {
        actualPayloadBytes: family.lastMismatchBytes ?? family.actualPayloadBytes,
        family: family.family,
        decodeRejected: family.decodeRejected,
        lengthMismatches: family.lengthMismatches,
        noOutput: family.noOutput,
        opcode: family.opcode,
        produced: family.produced,
        received: family.received,
      }),
      expected: { minimumPayloadBytes: family.minimumPayloadBytes },
      stage: "decode",
      logIds: family.decodeLogId === null ? [] : [`host:${family.decodeLogId}`],
    };
  },
  packetReplay = (host: HostEvidence): Result => {
    const result = (status: Result["status"], code: string, actual?: Evidence): Result => ({
      ...live("packets.capture-replay", status, code, actual),
      mode: "sample",
    });
    if (host.replayStatus === "Failed") {
      return result("failed", "CAPTURE_INVALID");
    }
    const evidence = host.replayEvidence;
    if (evidence === null) {
      return result(host.replayStatus === "Running" ? "pending" : "manual", "CAPTURE_SELECT_FILE");
    }
    if (!evidence.profileMatched) {
      return result("unavailable", "CAPTURE_PROFILE_UNAVAILABLE", evidence);
    }
    if (evidence.rejected > 0 || evidence.lengthMismatch > 0) {
      return result("failed", "CAPTURE_DECODE_REJECTED", evidence);
    }
    if (evidence.truncated > 0) {
      return result("pending", "CAPTURE_PARTIAL", evidence);
    }
    return result(evidence.produced > 0 ? "passed" : "pending", "CAPTURE_REPLAYED", evidence);
  },
  captureChecks = (host: HostEvidence): Result[] => {
    const status = { captureStatus: host.captureStatus };
    const save = host.captureSaved ? "passed" : "manual";
    return [
      live(
        "packets.capture-start",
        host.captureStarted ? "passed" : "manual",
        "CAPTURE_START",
        status,
      ),
      live(
        "packets.capture-stop",
        host.captureStopped ? "passed" : "manual",
        "CAPTURE_STOP",
        status,
      ),
      live(
        "packets.capture-save",
        host.captureStatus === "SaveFailed" ? "failed" : save,
        "CAPTURE_SAVE",
        status,
      ),
      packetReplay(host),
    ];
  },
  packetContinuity = (host: HostEvidence, observed: Observations | undefined): Result[] => {
    const headerStatus = host.packetHeaderChecks > 0 ? "passed" : "pending";
    const recovered =
      observed?.recovered === true &&
      observed.lostSource === host.gameSourceLost &&
      host.packetCallbacks > 0;
    const continuityStatus = observed === undefined ? "unavailable" : headerStatus;
    const territoryStatus = host.territoryResets > 0 ? "passed" : "pending";
    return [
      live(
        "packets.frame-header",
        host.packetInvalidFrames > 0 ? "failed" : continuityStatus,
        "PACKET_FRAME_HEADER",
        {
          checked: host.packetHeaderChecks,
          invalid: host.packetInvalidFrames,
        },
      ),
      live("packets.reconnect", recovered ? "passed" : "manual", "OBSERVE_PACKET_RECONNECT"),
      live(
        "packets.territory-reset",
        observed === undefined ? "unavailable" : territoryStatus,
        "TERRITORY_RESET",
        {
          resets: host.territoryResets,
        },
      ),
    ];
  },
  packets = (host: HostEvidence | undefined, observed: Observations): Result[] => {
    if (host === undefined) {
      return [live("packets.subscription", "unavailable", "HOST_UNAVAILABLE")];
    }
    const statuses = {
      Active: "passed",
      ProfileUnavailable: "unavailable",
      Unavailable: "unavailable",
      WaitingForBuild: "pending",
    } as const;
    const profile = host.packetProfile;
    const reception = host.packetCallbacks > 0 ? "passed" : "pending";
    const current = host.inputSource !== null && host.inputSource === observed.inputSource;
    const receipt = current ? observed : undefined;
    const subscription = host.packetAttachFailures > 0 ? "failed" : "unavailable";
    const families = host.packetFamilies.flatMap((family) => [
      packetDecode(family, current),
      packetDelivery(family, receipt),
    ]);
    return [
      {
        ...live(
          "packets.subscription",
          host.packetSubscribed ? "passed" : subscription,
          "PACKET_SUBSCRIPTION",
          {
            attached: host.packetSubscribed,
            attempts: host.packetAttachAttempts,
            failures: host.packetAttachFailures,
          },
        ),
        logIds: host.packetAttachLogId === null ? [] : [`host:${host.packetAttachLogId}`],
      },
      live("packets.profile", statuses[profile], host.packetProfileIssue ?? "PACKET_PROFILE", {
        profile,
      }),
      live(
        "packets.receive",
        host.packetSubscribed && current ? reception : "unavailable",
        "PACKET_CALLBACKS",
        {
          received: host.packetCallbacks,
        },
      ),
      ...packetContinuity(host, receipt),
      ...families,
      ...host.unsupportedFamilies.map((family) =>
        live(`packets.decode.${family}`, "unavailable", "PACKET_PROFILE_FAMILY_UNAVAILABLE"),
      ),
      ...captureChecks(host),
    ];
  },
  overlayImage = async (frame: OverlayFrame) => {
    const canvas = document.createElement("canvas"),
      surface = document.createElement("canvas");
    await drawOverlay(surface, frame);
    // The one-shot diagnostic protocol has a fixed size; live output uses raw shared surfaces.
    canvas.width = (380 * frame.scale) / 100;
    canvas.height = (440 * frame.scale) / 100;
    const context = canvas.getContext("2d");
    context?.drawImage(surface, 0, 0);
    if (context === null || context.getImageData(10, 10, 1, 1).data[3] === 0) {
      throw new Error("Sample timeline was not painted");
    }
    return {
      height: canvas.height,
      image: canvas.toDataURL("image/png").slice("data:image/png;base64,".length),
      width: canvas.width,
    };
  },
  canvas = async (frame: OverlayFrame): Promise<Result> => {
    const start = performance.now();
    try {
      const rendered = document.createElement("canvas");
      // Check the live renderer's physical bounds, not the fixed-size diagnostic PNG protocol.
      await drawOverlay(rendered, frame);
      return {
        ...sample("overlay.canvas", "overlay.preview", frame.surfaceSizes.timeline, () => ({
          height: rendered.height,
          width: rendered.width,
        })),
        durationMs: Math.round(performance.now() - start),
      };
    } catch {
      return {
        code: "CANVAS_ERROR",
        durationMs: Math.round(performance.now() - start),
        fixtureId: "overlay.preview",
        mode: "sample",
        status: "failed",
        testId: "overlay.canvas",
      };
    }
  },
  overlay = (
    host: HostEvidence | undefined,
    expected: OverlayFrame["surfaceSizes"]["timeline"],
  ): Result[] => {
    const timelineResult = sample(
      "overlay.timeline",
      "summerford.source-loss",
      { alerted: true, cleared: true, remainingAlerts: 0 },
      timeline,
    );
    if (host === undefined) {
      return [timelineResult, live("overlay.window", "unavailable", "HOST_UNAVAILABLE")];
    }
    const actual = { width: host.overlayWidth, height: host.overlayHeight };
    const sizeStatus =
      actual.width === expected.width && actual.height === expected.height ? "passed" : "failed";
    const positionStatus = host.overlayPositionVisible === true ? "passed" : "failed";
    return [
      timelineResult,
      live("overlay.window", host.overlayReady ? "passed" : "failed", "NATIVE_WINDOW", actual),
      {
        ...live(
          "overlay.scale",
          host.overlayReady ? sizeStatus : "unavailable",
          "NATIVE_SCALE",
          actual,
        ),
        expected,
      },
      live(
        "overlay.frame-receipt",
        host.overlayFrameSequence === null ? "pending" : "passed",
        "NATIVE_FRAME",
        {
          sequence: host.overlayFrameSequence,
        },
      ),
      live("overlay.game-display", host.overlayReady ? "manual" : "unavailable", "GAME_DISPLAY"),
      live(
        "overlay.position",
        host.overlayPositionVisible === null ? "unavailable" : positionStatus,
        "NATIVE_POSITION",
        {
          visible: host.overlayPositionVisible,
        },
      ),
    ];
  },
  lifecycle = (host: HostEvidence | undefined, observed: Observations): Result[] => {
    const lossSourceMatches =
        observed.lostSource !== undefined && host?.gameSourceLost === observed.lostSource,
      activeSourceMatches =
        observed.inputSource !== undefined && host?.inputSource === observed.inputSource,
      gameLoss = observed.disconnected && lossSourceMatches,
      disconnected = gameLoss ? "passed" : "manual",
      reconnected = gameLoss && observed.recovered && activeSourceMatches ? "passed" : "manual";
    // Export correlation checks so operators can share evidence without sharing source identifiers.
    return [
      live(
        "lifecycle.disconnect",
        host === undefined ? "unavailable" : disconnected,
        "OBSERVE_DISCONNECT",
        {
          browserClearedOnLoss: observed.disconnected,
          hostObservedGameLoss: host?.gameSourceLost !== undefined && host.gameSourceLost !== null,
          lossSourceMatches,
        },
      ),
      live(
        "lifecycle.reconnect",
        host === undefined ? "unavailable" : reconnected,
        "OBSERVE_RECONNECT",
        {
          receivedFromNewSource: observed.recovered,
          activeSourceMatches,
          latestGameInputSequence: observed.inputSequence ?? null,
        },
      ),
      live("lifecycle.act-reenable", host === undefined ? "unavailable" : "manual", "ACT_REENABLE"),
    ];
  },
  audio = (host: HostEvidence | undefined): Result[] => {
    if (host === undefined) {
      return [live("audio.output", "unavailable", "HOST_UNAVAILABLE")];
    }
    const constructor = z.function();
    const speechAvailable =
      speech.available() && constructor.safeParse(globalThis.SpeechSynthesisUtterance).success;
    const soundAvailable = constructor.safeParse(globalThis.Audio).success;
    return [
      live("audio.api", speechAvailable && soundAvailable ? "passed" : "unavailable", "AUDIO_API", {
        sound: soundAvailable,
        speech: speechAvailable,
      }),
      live("audio.output", "manual", "AUDIBLE_OUTPUT"),
    ];
  },
  collect = (
    check: Check,
    probe: Probe,
    observed: Observations,
    size: OverlayFrame["surfaceSizes"]["timeline"],
  ): Result[] => {
    const host = probe.status === "received" ? probe.evidence : undefined;
    switch (check) {
      case "connection":
        return connection(probe);
      case "input":
        return input(host, observed);
      case "packets":
        return packets(host, observed);
      case "overlay":
        return overlay(host, size);
      case "audio":
        return audio(host);
      case "lifecycle":
        return lifecycle(host, observed);
      case "settings":
        return [
          sample(
            "settings.round-trip",
            "settings.isolated",
            { denied: false, languagesIndependent: true, unsupportedPreserved: true, save: true },
            settingsRoundTrip,
          ),
          live("settings.restart", host === undefined ? "unavailable" : "manual", "ACT_RESTART"),
        ];
      default:
        throw new Error("Unknown diagnostic check");
    }
  },
  environment = (host?: HostEvidence): Run["environment"] => ({
    actVersion: host?.actVersion ?? null,
    gameBuild: host?.gameBuild ?? null,
    pluginVersion: host?.pluginVersion ?? null,
    region: host?.region ?? null,
  }),
  actDiagnostics = { canvas, checks, collect, environment, overlayImage };

export { actDiagnostics };
export type { Check, Observations, Result, Run };
