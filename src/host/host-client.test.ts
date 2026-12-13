import configErrors from "$project/tests/fixtures/input-config-errors.json";
import wire from "$project/tests/fixtures/overlay-input.json";
import type { InputFixture } from "$project/tests/helpers/input-fixture";
import { afterEach, describe, expect, it, vi } from "vite-plus/test";

import { hostClient } from "./host-client";

vi.setConfig({ testTimeout: 5000 });

describe("experimental host messages", () => {
  afterEach(() => vi.unstubAllGlobals());
  it.each([
    [
      () => hostClient.requestStart([{ code: "003a", mode: "exact", text: "Ready" }]),
      'rangbot:start:[{"code":"003A","mode":"exact","text":"Ready"}]',
    ],
    [() => hostClient.setScale(125), "rangbot:scale:125"],
    [() => hostClient.setPositioning("cancel", "alerts"), "rangbot:position:alerts:cancel"],
    [() => hostClient.previewSurface("alerts"), "rangbot:surface-preview:alerts"],
    [
      () =>
        hostClient.restorePosition({ left: -10, top: 20 }, "alerts", { width: 300, height: 200 }),
      "rangbot:position:alerts:set:-10,20,300,200",
    ],
    [
      () => hostClient.requestPacketCapture({ build: "7.3", region: "Global", groups: ["Actor"] }),
      "rangbot:capture:start:7.3:Global:Actor",
    ],
  ] as const)("preserves command encoding and reports send failures: %s", (send, encoded) => {
    vi.stubGlobal("chrome", undefined);
    expect(send()).toBe(false);
    const events = new EventTarget(),
      postMessage = vi.fn<(message: string) => void>();
    vi.stubGlobal("chrome", {
      webview: {
        addEventListener: events.addEventListener.bind(events),
        removeEventListener: events.removeEventListener.bind(events),
        postMessage,
      },
    });
    expect(send()).toBe(true);
    expect(postMessage).toHaveBeenCalledExactlyOnceWith(encoded);
    postMessage.mockImplementation(() => {
      throw new Error("Disconnected");
    });
    expect(send()).toBe(false);
  });
  it("keeps invalid settings and oversized start payloads out of the transport", () => {
    const events = new EventTarget(),
      postMessage = vi.fn<(message: string) => void>();
    vi.stubGlobal("chrome", {
      webview: {
        addEventListener: events.addEventListener.bind(events),
        removeEventListener: events.removeEventListener.bind(events),
        postMessage,
      },
    });
    expect(hostClient.requestStart(null)).toBe(false);
    expect(
      hostClient.requestStart(
        Array.from({ length: 256 }, () => ({ code: "0038", mode: "exact", text: "x".repeat(256) })),
      ),
    ).toBe(false);
    expect(hostClient.setScale(126)).toBe(false);
    expect(hostClient.restorePosition({ left: 0.5, top: 0 })).toBe(false);
    expect(
      hostClient.restorePosition({ left: 0, top: 0 }, "alerts", { width: 1, height: 200 }),
    ).toBe(false);
    expect(postMessage).not.toHaveBeenCalled();
  });
  it("validates preview and capture messages and removes both listeners", () => {
    const events = new EventTarget(),
      preview = vi.fn<Parameters<typeof hostClient.listenSurfacePreview>[0]>(),
      capture = vi.fn<Parameters<typeof hostClient.listenPacketCapture>[0]>(),
      replay = vi.fn<Parameters<typeof hostClient.listenPacketCapture>[1]>(),
      emit = (data: InputFixture) => events.dispatchEvent(new MessageEvent("message", { data }));
    vi.stubGlobal("chrome", {
      webview: {
        addEventListener: events.addEventListener.bind(events),
        removeEventListener: events.removeEventListener.bind(events),
      },
    });
    const stopPreview = hostClient.listenSurfacePreview(preview),
      stopCapture = hostClient.listenPacketCapture(capture, replay),
      status = {
        kind: "packetCaptureStatus",
        status: "Idle",
        build: null,
        region: null,
        groups: [],
        captureOnlyGroups: [],
        layouts: null,
        samples: [],
      };
    emit({ kind: "surfacePreviewStatus", surface: "alerts", ok: true });
    emit({ kind: "surfacePreviewStatus", surface: "unknown", ok: true });
    emit(status);
    emit({ ...status, status: "unknown" });
    emit({ kind: "packetReplayStatus", status: "Completed" });
    emit({ kind: "packetReplayStatus", status: "unknown" });
    stopPreview();
    stopCapture();
    emit({ kind: "surfacePreviewStatus", surface: "alerts", ok: true });
    emit(status);
    emit({ kind: "packetReplayStatus", status: "Completed" });
    expect(preview).toHaveBeenCalledExactlyOnceWith("alerts", true);
    expect(capture).toHaveBeenCalledExactlyOnceWith(status);
    expect(replay).toHaveBeenCalledExactlyOnceWith("Completed");
  });
  it("matches the current diagnostic request and removes the response listener", async () => {
    const target = new EventTarget();
    const remove = vi.fn<EventTarget["removeEventListener"]>(
      target.removeEventListener.bind(target),
    );
    const evidence = {
      actVersion: "3.8",
      captureStarted: false,
      captureStopped: false,
      captureSaved: false,
      captureStatus: "Idle",
      gameSourceLost: null,
      packetProfileIssue: null,
      packetAttachAttempts: 1,
      packetAttachFailures: 0,
      packetAttachLogId: null,
      packetHeaderChecks: 0,
      territoryResets: 0,
      unsupportedFamilies: [],
      packetInvalidFrames: 0,
      gameBuild: null,
      inputSource: null,
      kind: "hostDiagnostics",
      overlayWidth: null,
      overlayHeight: null,
      overlayPositionVisible: null,
      overlayFrameSequence: null,
      overlayReady: true,
      packetCallbacks: 0,
      packetFamilies: [],
      packetProfile: "WaitingForBuild",
      packetSubscribed: true,
      pluginVersion: "1.0",
      processSubscribed: true,
      region: null,
      replayEvidence: {
        build: "2026.11.03.0000.0000",
        elapsedMs: 60,
        emittingPackets: 1,
        lengthMismatch: 1,
        noOutput: 0,
        packets: 3,
        produced: 2,
        profileMatched: true,
        region: "Korean",
        regionSource: "operator",
        rejected: 0,
        truncated: 0,
        unknownOpcode: 1,
      },
      replayStatus: "Completed",
    };
    vi.stubGlobal("chrome", {
      webview: {
        addEventListener: target.addEventListener.bind(target),
        postMessage: (message: string) => {
          const requestId = message.split(":").at(-1);
          target.dispatchEvent(
            new MessageEvent("message", {
              data: { ...evidence, overlayReady: false, requestId: "old" },
            }),
          );
          target.dispatchEvent(new MessageEvent("message", { data: { ...evidence, requestId } }));
        },
        removeEventListener: remove,
      },
    });
    await expect(hostClient.probe()).resolves.toMatchObject({ evidence, status: "received" });
    expect(remove).toHaveBeenCalledOnce();
  });
  it("passes producer JSON text intact and reports invalid overlay event envelopes", () => {
    const target = new EventTarget(),
      receive = vi.fn<Parameters<typeof hostClient.listenInput>[0]>();
    vi.stubGlobal("chrome", {
      webview: {
        addEventListener: target.addEventListener.bind(target),
        postMessage: () => undefined,
        removeEventListener: target.removeEventListener.bind(target),
      },
    });
    const stop = hostClient.listenInput(
      receive,
      () => undefined,
      () => true,
    );
    target.dispatchEvent(new MessageEvent<unknown>("message", { data: wire[0] }));
    expect(receive).toHaveBeenLastCalledWith(wire[0]);
    target.dispatchEvent(
      new MessageEvent("message", { data: { kind: "overlayStatus", ok: true } }),
    );
    expect(receive).toHaveBeenCalledOnce();
    target.dispatchEvent(
      new MessageEvent("message", { data: { ...wire[0], payload: { type: "PartyChanged" } } }),
    );
    expect(receive).toHaveBeenLastCalledWith("invalid");
    const started = { kind: "inputStarted", sourceId: "test" };
    target.dispatchEvent(new MessageEvent("message", { data: started }));
    expect(receive).toHaveBeenLastCalledWith(started);
    target.dispatchEvent(new MessageEvent("message", { data: { ...started, sourceId: "" } }));
    expect(receive).toHaveBeenLastCalledWith("invalid");
    target.dispatchEvent(new MessageEvent("message", { data: { kind: "inputConfigError" } }));
    const rejections = Object.values(configErrors).map(({ expected }) => expected);
    for (const data of rejections) {
      target.dispatchEvent(new MessageEvent("message", { data }));
    }
    expect(receive.mock.calls.map(([event]) => event)).toEqual([
      wire[0],
      "invalid",
      started,
      "invalid",
      "invalid",
      ...rejections,
    ]);
    stop();
  });
  it("accepts a native-table position reply larger than the former 8 KiB limit", () => {
    const target = new EventTarget(),
      receive = vi.fn<Parameters<typeof hostClient.listenInput>[0]>(),
      result = {
        kind: "positions",
        positions: Array.from({ length: 629 }, (_, index) => ({
          actorId: (index + 1).toString(16).padStart(8, "0").toUpperCase(),
          sampledAtMs: 10,
          x: 1,
          y: 2,
        })),
      },
      payload = JSON.stringify({ requestId: "2:0", result }),
      header = { kind: "positionQueryResult", sourceId: "positions", sequence: 3, elapsedMs: 10 };
    vi.stubGlobal("chrome", {
      webview: {
        addEventListener: target.addEventListener.bind(target),
        postMessage: () => undefined,
        removeEventListener: target.removeEventListener.bind(target),
      },
    });
    const stop = hostClient.listenInput(
      receive,
      () => undefined,
      () => true,
    );
    target.dispatchEvent(new MessageEvent("message", { data: { ...header, payload } }));
    expect(payload.length).toBeGreaterThan(8192);
    const directReply = { ...header, requestId: "2:0", result };
    expect(receive).toHaveBeenLastCalledWith(directReply);
    receive.mockClear();
    target.dispatchEvent(new MessageEvent("message", { data: directReply }));
    expect(receive).toHaveBeenCalledExactlyOnceWith(directReply);
    target.dispatchEvent(
      new MessageEvent("message", { data: { ...header, payload: " ".repeat(256 * 1024 + 1) } }),
    );
    expect(receive).toHaveBeenLastCalledWith("invalid");
    stop();
  });

  it("removes the listener when the view is disposed", () => {
    const target = new EventTarget(),
      receive = vi.fn<Parameters<typeof hostClient.listen>[0]>(),
      expectedCount = 1,
      bridge = {
        addEventListener: target.addEventListener.bind(target),
        removeEventListener: target.removeEventListener.bind(target),
      },
      verify = () => {
        const stop = hostClient.listen(receive);
        target.dispatchEvent(
          new MessageEvent("message", { data: { imported: 0, kind: "spikeCounts", live: 0 } }),
        );
        expect(receive).toHaveBeenCalledTimes(expectedCount);
        stop();
        target.dispatchEvent(
          new MessageEvent("message", { data: { imported: 0, kind: "spikeCounts", live: 0 } }),
        );
        expect(receive).toHaveBeenCalledTimes(expectedCount);
      };
    vi.stubGlobal("chrome", { webview: bridge });
    verify();
  });
});

it.each([
  { selection: { bnpcId: 17327 }, selectionWire: "0||npc:43AF" },
  { selection: { actorIds: ["10FF0001"] }, selectionWire: "0||10FF0001" },
  { selection: { targetName: "Dummy: A|B" }, selectionWire: "0||name:4D0:Dummy: A|B" },
  {
    selection: {
      actorIds: ["10FF0001"],
      notBeforeMs: 300,
      required: ["heading", "health"] as const,
    },
    selectionWire: "300|heading,health|10FF0001",
  },
])("sends freshness with the $selectionWire selection", ({ selection, selectionWire }) => {
  const postMessage = vi.fn<(message: string) => void>();
  const events = new EventTarget();
  vi.stubGlobal("chrome", {
    webview: {
      postMessage,
      addEventListener: events.addEventListener.bind(events),
      removeEventListener: events.removeEventListener.bind(events),
    },
  });
  try {
    hostClient.requestPositions("source", "4D0", {
      requestId: "2:0",
      issuedSequence: 7,
      expiresAtMs: 1200,
      ...selection,
      maxAgeMs: 100,
      timeoutMs: 1000,
    });
    expect(postMessage).toHaveBeenCalledWith(
      `rangbot:query-positions:source|7|2:0|100|1200|${selectionWire}`,
    );
  } finally {
    vi.unstubAllGlobals();
  }
});
