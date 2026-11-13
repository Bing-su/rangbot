import { router } from "$src/engine/encounter-router";
import { afterEach, describe, expect, it, vi } from "vite-plus/test";

import { createLiveConnection } from "./live-connection.svelte";

type ConnectionOptions = Parameters<ReturnType<typeof createLiveConnection>["start"]>[0];

vi.setConfig({ testTimeout: 5000 });

const setup = (encounters: ConnectionOptions["encounters"] = []) => {
  vi.useFakeTimers({ toFake: ["setInterval", "clearInterval", "performance"] });
  const target = new EventTarget();
  const post = vi.fn<(message: string) => void>();
  vi.stubGlobal("chrome", {
    webview: {
      addEventListener: target.addEventListener.bind(target),
      removeEventListener: target.removeEventListener.bind(target),
      postMessage: post,
    },
  });
  const context = vi.fn<ConnectionOptions["context"]>(() => ({ logLanguage: "unknown" }));
  const diagnostic = vi.fn<ConnectionOptions["diagnostic"]>(),
    connected = vi.fn<ConnectionOptions["connected"]>(),
    cleared = vi.fn<ConnectionOptions["cleared"]>(),
    frame = vi.fn<ConnectionOptions["frame"]>();
  const connection = createLiveConnection();
  const stop = connection.start({ encounters, context, diagnostic, connected, cleared, frame });
  const send = (data: unknown) => target.dispatchEvent(new MessageEvent("message", { data }));
  const start = (sourceId = "live") => send({ kind: "inputStarted", sourceId });
  const tick = (sequence: number, sourceId = "live", elapsedMs = sequence) =>
    send({ kind: "tick", sequence, sourceId, elapsedMs });
  const heartbeat = () => send({ kind: "spikeCounts", live: 1, imported: 0 });
  return {
    connection,
    context,
    diagnostic,
    connected,
    cleared,
    frame,
    post,
    stop,
    send,
    start,
    tick,
    heartbeat,
  };
};

describe("live connection lifecycle", () => {
  it.each(["zone", "timeout", "stop"])(
    "cancels host acquisition from a secondary encounter on %s",
    (end) => {
      const { start, send, tick, post, stop } = setup([
        { id: "first", encounter: { zoneId: "123" } },
        {
          id: "second",
          encounter: {
            zoneId: "123",
            encounterLogRules: [
              {
                id: "query",
                scope: "territory",
                on: { eventKind: "gameLog", match: { code: "0038", text: "query" } },
                request: () => ({ actorIds: ["10FF0001"], maxAgeMs: 10, timeoutMs: 1000 }),
              },
            ],
          },
        },
      ]);
      start();
      send({ kind: "zoneSnapshot", sourceId: "live", sequence: 1, elapsedMs: 0, zoneId: "123" });
      send({
        kind: "log",
        sourceId: "live",
        sequence: 2,
        elapsedMs: 1,
        imported: false,
        line: "[12:00:00.000] ChatLog 00:0038::query",
      });
      expect(post).toHaveBeenCalledWith("rangbot:query-positions:live|2|2:0|10|1001|0||10FF0001");
      tick(3, "live", 5);
      expect(post).not.toHaveBeenCalledWith("rangbot:cancel-position-query:live|2:0");
      if (end === "stop") {
        stop();
      } else if (end === "timeout") {
        tick(4, "live", 1002);
      } else {
        send({
          kind: "log",
          sourceId: "live",
          sequence: 4,
          elapsedMs: 6,
          imported: false,
          line: "[12:00:00.000] Territory 01:456:Other",
        });
      }
      expect(post).toHaveBeenCalledWith("rangbot:cancel-position-query:live|2:0");
    },
  );

  it("keeps the host subscription and ordinary triggers after a timeline fault", () => {
    const timeline = `timeline 2 "Fault" {
      start GameLog code="0038" line=start
      phase fight {
        step one { enter GameLog code="0038" line=start; }
        step two { enter GameLog code="0038" line=collision from="fight/one"; }
        step three { enter GameLog code="0038" line=collision from="fight/one"; }
      }
    }`;
    const { connection, start, send, post, diagnostic, heartbeat } = setup([
      {
        id: "fault",
        encounter: {
          zoneId: "123",
          timeline,
          encounterLogRules: [
            {
              id: "ordinary",
              on: { eventKind: "gameLog", match: { code: "0038", text: "collision" } },
              alert: { messageKey: "ordinary" },
            },
          ],
        },
      },
    ]);
    start();
    send({ kind: "zoneSnapshot", sourceId: "live", sequence: 1, elapsedMs: 0, zoneId: "123" });
    send({
      kind: "log",
      sourceId: "live",
      sequence: 2,
      elapsedMs: 1,
      imported: false,
      line: "[12:00:00.000] ChatLog 00:0038::start",
    });
    const subscriptions = post.mock.calls.length;
    send({
      kind: "log",
      sourceId: "live",
      sequence: 3,
      elapsedMs: 2,
      imported: false,
      line: "[12:00:00.000] ChatLog 00:0038::collision",
    });
    heartbeat();
    expect(connection.failed).toBe(false);
    expect(connection.state?.session.structured?.frame.timelineError?.kind).toBe("ambiguous");
    expect(connection.state?.session.alerts).toMatchObject([{ messageKey: "ordinary" }]);
    expect(post).toHaveBeenCalledTimes(subscriptions);
    expect(diagnostic).not.toHaveBeenCalledWith("inputError");
  });
  it("prepares once across acknowledgement and recovery while reading the latest context", () => {
    const prepare = vi.spyOn(router, "prepare"),
      { connection, context, start, send, heartbeat } = setup();
    context.mockReturnValue({ logLanguage: "ko" });
    start();
    send({ kind: "sourceLost", sourceId: "live", sequence: 1, elapsedMs: 0 });
    heartbeat();
    start("new");
    expect(prepare).toHaveBeenCalledOnce();
    expect(connection.state?.session.context.logLanguage).toBe("ko");
    expect(connection.state?.sourceId).toBe("new");
    prepare.mockRestore();
  });

  afterEach(() => {
    vi.clearAllTimers();
    vi.useRealTimers();
    vi.unstubAllGlobals();
  });

  it("starts input and routes records while ignoring foreign sources", () => {
    const { connection, connected, frame, post, start, tick } = setup();
    expect(post).toHaveBeenCalledWith("rangbot:start:[]");
    start();
    tick(1);
    const revision = connection.revision;
    tick(2, "other");
    expect(connected).toHaveBeenCalledOnce();
    expect(frame).toHaveBeenCalledOnce();
    expect(connection.state?.session.sequence).toBe(1);
    expect(connection.revision).toBe(revision);
    expect(connection.observed.processedThrough).toBe(1);
  });

  it("keeps a lost source closed and reports recovery only after new game evidence", () => {
    const { connection, send, start, tick } = setup();
    start();
    send({ kind: "sourceLost", sourceId: "live", sequence: 1, elapsedMs: 0 });
    const revision = connection.revision;
    start();
    tick(2);
    expect(connection.revision).toBe(revision);
    expect(connection.observed).toMatchObject({
      disconnected: true,
      lostSource: "live",
      recovered: false,
    });
    start("new");
    tick(1, "new");
    expect(connection.observed.recovered).toBe(false);
    send({ kind: "zoneSnapshot", sourceId: "new", zoneId: "86", sequence: 2, elapsedMs: 2 });
    send({
      kind: "log",
      sourceId: "new",
      sequence: 3,
      elapsedMs: 3,
      imported: false,
      line: "[12:00:00.000] 261 105:Change:40000001:PosX:1",
    });
    expect(connection.observed).toMatchObject({ recovered: true, inputSequence: 3 });
  });

  it("clears on malformed input and retries on a heartbeat after cooldown", () => {
    const { connection, cleared, diagnostic, post, send, start, heartbeat } = setup();
    start();
    send({ kind: "tick", sourceId: "live", sequence: "invalid" });
    expect(connection.failed).toBe(true);
    expect(connection.state).toBeUndefined();
    expect(cleared).toHaveBeenCalledOnce();
    heartbeat();
    expect(post).toHaveBeenCalledTimes(1);
    vi.advanceTimersByTime(3000);
    heartbeat();
    heartbeat();
    expect(post).toHaveBeenCalledTimes(2);
    expect(diagnostic).toHaveBeenLastCalledWith("reconnecting");
  });

  it("rejects out-of-order records and retains the rejected sequence", () => {
    const { connection, diagnostic, start, tick } = setup();
    start();
    tick(1);
    tick(1);
    expect(connection.state).toBeUndefined();
    expect(connection.observed.rejectedSequence).toBe(1);
    expect(diagnostic).toHaveBeenLastCalledWith("inputError");
  });

  it("passes a sequence gap through the shared router as a discontinuity", () => {
    const { connection, frame, start, tick } = setup();
    start();
    tick(1);
    tick(3);
    expect(frame).toHaveBeenLastCalledWith(
      expect.objectContaining({ outcome: "discontinuity" }),
      expect.objectContaining({ sequence: 3 }),
    );
    expect(connection.observed.processedThrough).toBeUndefined();
    expect(connection.failed).toBe(false);
  });

  it("times out a pending start and an inactive connection, then recovers", () => {
    const { connection, diagnostic, cleared, start, heartbeat } = setup();
    vi.advanceTimersByTime(3250);
    expect(diagnostic).toHaveBeenLastCalledWith("timeout");
    heartbeat();
    start();
    expect(connection.failed).toBe(false);
    vi.advanceTimersByTime(3250);
    expect(connection.state).toBeUndefined();
    expect(cleared).toHaveBeenCalledTimes(2);
    heartbeat();
    expect(diagnostic).toHaveBeenLastCalledWith("reconnecting");
  });

  it("updates context without restarting the connection", () => {
    const { connection, post, start } = setup();
    connection.setContext({ logLanguage: "ko" });
    start();
    connection.setContext({ logLanguage: "ko", options: { strategy: "left" } });
    expect(connection.state?.session.context).toMatchObject({
      logLanguage: "ko",
      options: { strategy: "left" },
    });
    expect(post).toHaveBeenCalledTimes(1);
  });

  it("removes subscriptions and the watchdog on disposal", () => {
    const { connection, diagnostic, frame, post, stop, start, tick, heartbeat } = setup();
    start();
    stop();
    tick(1);
    heartbeat();
    vi.advanceTimersByTime(10_000);
    expect(frame).not.toHaveBeenCalled();
    expect(connection.counts).toBeUndefined();
    expect(diagnostic).toHaveBeenLastCalledWith("connected");
    expect(post).toHaveBeenCalledTimes(1);
    expect(vi.getTimerCount()).toBe(0);
  });
});
