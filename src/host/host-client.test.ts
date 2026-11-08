import wire from "$project/tests/fixtures/overlay-input.json";
import { afterEach, describe, expect, it, vi } from "vite-plus/test";

import { hostClient } from "./host-client";

vi.setConfig({ testTimeout: 5000 });

describe("experimental host messages", () => {
  afterEach(() => vi.unstubAllGlobals());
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
      preview: null,
      overlayReady: true,
      packetCallbacks: 0,
      packetFamilies: [],
      packetProfile: "WaitingForBuild",
      packetSubscribed: true,
      pluginVersion: "1.0",
      processSubscribed: true,
      region: null,
      replayEvidence: null,
      replayStatus: "Idle",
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
      receive = vi.fn<(message: unknown) => void>();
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
      new MessageEvent("message", { data: { ...wire[0], payload: { type: "PartyChanged" } } }),
    );
    expect(receive).toHaveBeenLastCalledWith("invalid");
    stop();
  });
  it("accepts a native-table position reply larger than the former 8 KiB limit", () => {
    const target = new EventTarget(),
      receive = vi.fn<(message: unknown) => void>(),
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
    expect(receive).toHaveBeenLastCalledWith({ ...header, requestId: "2:0", result });
    target.dispatchEvent(
      new MessageEvent("message", { data: { ...header, payload: " ".repeat(256 * 1024 + 1) } }),
    );
    expect(receive).toHaveBeenLastCalledWith("invalid");
    stop();
  });

  it("removes the listener when the view is disposed", () => {
    const target = new EventTarget(),
      receive = vi.fn<(message: unknown) => void>(),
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
