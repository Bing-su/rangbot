import configErrors from "$project/tests/fixtures/input-config-errors.json";
import started from "$project/tests/fixtures/input-started.json";
import undetected from "$project/tests/fixtures/spike-counts-undetected.json";
import detected from "$project/tests/fixtures/spike-counts.json";
import { combatInput } from "$project/tests/helpers/combat-input";
import type { InputFixture } from "$project/tests/helpers/input-fixture";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { router } from "$src/engine/encounter-router";
import { replay } from "$src/engine/replay";
import { buildRevision } from "virtual:rangbot-build";
import { afterEach, describe, expect, it, vi } from "vite-plus/test";

import { createLiveConnection } from "./live-connection.svelte";

type ConnectionOptions = Parameters<ReturnType<typeof createLiveConnection>["start"]>[0];

vi.setConfig({ testTimeout: 5000 });

const setup = (encounters: ReturnType<ConnectionOptions["encounters"]> = []) => {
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
  const contentLanguage = vi.fn<ConnectionOptions["contentLanguage"]>(() => "en");
  const stop = connection.start({
    encounters: () => encounters,
    context,
    contentLanguage,
    diagnostic,
    connected,
    cleared,
    frame,
  });
  const send = (data: InputFixture) => target.dispatchEvent(new MessageEvent("message", { data }));
  const start = (sourceId = "live") => send({ kind: "inputStarted", sourceId });
  const tick = (sequence: number, sourceId = "live", elapsedMs = sequence) =>
    send({ kind: "tick", sequence, sourceId, elapsedMs });
  const heartbeat = () => send({ kind: "spikeCounts", live: 1, imported: 0 });
  return {
    connection,
    context,
    contentLanguage,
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

it("leaves encounter definitions unloaded without a live input bridge", () => {
  vi.stubGlobal("chrome", undefined);
  const encounters = vi.fn<ConnectionOptions["encounters"]>(() => []);
  const connection = createLiveConnection();
  const stop = connection.start({
    encounters,
    context: () => ({ logLanguage: "unknown" }),
    contentLanguage: () => "en",
    diagnostic: () => undefined,
    connected: () => undefined,
    cleared: () => undefined,
    frame: () => undefined,
  });
  try {
    expect(encounters).not.toHaveBeenCalled();
  } finally {
    stop();
  }
});

describe("live replay recording", () => {
  it("stops before recording inputs under a different content language while live input continues", () => {
    const live = setup();
    live.connection.recordNextSession();
    live.start();
    live.tick(1);
    live.contentLanguage.mockReturnValue("ko");
    live.tick(2);
    expect(live.connection.recording.status).toBe("stopped");
    expect(live.connection.recordingSnapshot()).toMatchObject({
      contentLanguage: "en",
      inputs: [{ sequence: 1 }],
    });
    expect(live.frame).toHaveBeenCalledTimes(2);
    live.contentLanguage.mockReturnValue("en");
    live.tick(3);
    expect(live.connection.recordingSnapshot()?.inputs).toHaveLength(1);
    live.stop();
  });

  it("rejects invalid recording language without failing live input", () => {
    const live = setup();
    live.connection.recordNextSession();
    live.contentLanguage.mockReturnValue("");
    live.start();
    live.tick(1);
    expect(live.connection.recording.status).toBe("invalidInput");
    expect(live.connection.recordingSnapshot()).toBeUndefined();
    expect(live.connection.failed).toBe(false);
    expect(live.frame).toHaveBeenCalledTimes(1);
    live.stop();
  });

  it("discards retained inputs and cancels a pending recording without resetting live input", () => {
    const live = setup();
    live.connection.recordNextSession();
    live.start();
    live.tick(1);
    live.connection.recordNextSession();
    live.connection.discardRecording();
    expect(live.connection.recording).toEqual({ status: "idle", bytes: 0 });
    expect(live.connection.recordingSnapshot()).toBeUndefined();
    live.tick(2);
    expect(live.frame).toHaveBeenCalledTimes(2);
    live.start("next");
    live.tick(1, "next");
    expect(live.connection.recordingSnapshot()).toBeUndefined();
    live.stop();
  });

  it("defaults off and arms a mid-session request for the next source only", () => {
    const live = setup();
    live.start();
    live.tick(1);
    expect(live.connection.recordingSnapshot()).toBeUndefined();
    expect(live.contentLanguage).not.toHaveBeenCalled();
    live.connection.recordNextSession();
    live.tick(2);
    expect(live.connection.recording).toMatchObject({ status: "armed", bytes: 0 });
    live.contentLanguage.mockReturnValue("ko");
    live.start("next");
    live.tick(1, "next");
    expect(live.connection.recordingSnapshot()).toMatchObject({
      revision: buildRevision,
      contentLanguage: "ko",
      sourceId: "next",
      inputs: [{ sequence: 1, sourceId: "next", kind: "tick" }],
    });
    live.stop();
    expect(live.connection.recording.status).toBe("stopped");
  });

  it.each(["context", "source", "lost", "stop", "unsubscribe"] as const)(
    "closes recording on %s without collecting a later context or source",
    (reason) => {
      const live = setup();
      live.connection.recordNextSession();
      live.start();
      live.tick(1);
      if (reason === "context") {
        live.connection.setContext({ logLanguage: "ko" });
      }
      if (reason === "source") {
        live.start("next");
      }
      if (reason === "lost") {
        live.send({ kind: "sourceLost", sourceId: "live", sequence: 2, elapsedMs: 2 });
      }
      if (reason === "stop") {
        live.connection.stopRecording();
      }
      if (reason === "unsubscribe") {
        live.stop();
      }
      live.tick(3, reason === "source" ? "next" : "live");
      expect(live.connection.recording.status).toBe("stopped");
      expect(live.connection.recordingSnapshot()?.inputs.map(({ kind }) => kind)).toEqual(
        reason === "lost" ? ["tick", "sourceLost"] : ["tick"],
      );
      live.stop();
    },
  );

  it.each(["timeout", "invalid"])(
    "preserves the recorded prefix after connection failure: %s",
    (reason) => {
      const live = setup();
      live.connection.recordNextSession();
      live.start();
      live.tick(1);
      if (reason === "timeout") {
        vi.advanceTimersByTime(3500);
      } else {
        live.send({ kind: "tick", sourceId: "live", sequence: "invalid", elapsedMs: 2 });
      }
      live.tick(3);
      expect(live.connection.failed).toBe(true);
      expect(live.connection.recording.status).toBe("stopped");
      expect(live.connection.recordingSnapshot()?.inputs).toHaveLength(1);
      live.stop();
    },
  );

  it("keeps recording through an equivalent context update and ignores foreign sources", () => {
    const live = setup();
    live.connection.recordNextSession();
    live.start();
    live.tick(1);
    live.connection.setContext({ options: {}, logLanguage: "unknown" });
    live.tick(2, "other");
    live.tick(2);
    expect(live.connection.recording.status).toBe("recording");
    expect(live.connection.recordingSnapshot()?.inputs).toHaveLength(2);
    live.stop();
  });

  it("replays actual host records and query replies through the same router", () => {
    const encounters = [
      {
        id: "query",
        encounter: {
          zoneId: "123",
          encounterLogRules: [
            {
              id: "position",
              scope: "territory",
              on: { eventKind: "gameLog", match: { code: "0038", text: "query" } },
              request: () => ({ actorIds: ["10FF0001"], maxAgeMs: 10, timeoutMs: 1000 }),
              alert: { messageKey: "queried" },
            },
          ],
        },
      },
    ];
    const live = setup(encounters);
    live.connection.recordNextSession();
    live.start();
    live.send({ kind: "zoneSnapshot", sourceId: "live", sequence: 1, elapsedMs: 0, zoneId: "123" });
    live.send({
      kind: "log",
      sourceId: "live",
      sequence: 2,
      elapsedMs: 1,
      imported: false,
      line: "[12:00:00.000] ChatLog 00:0038::query",
    });
    live.send({
      kind: "positionQueryResult",
      sourceId: "live",
      sequence: 3,
      elapsedMs: 2,
      requestId: "2:0",
      result: {
        kind: "positions",
        positions: [{ actorId: "10FF0001", sampledAtMs: 2, x: 1, y: 2 }],
      },
    });
    live.connection.stopRecording();
    const recording = live.connection.recordingSnapshot();
    if (recording === undefined) {
      throw new Error("Missing live recording");
    }
    const replayed = replay.runRecording(encounters, recording);
    expect(replayed.frames).toStrictEqual(live.frame.mock.calls.map(([frame]) => frame));
    expect(replayed.current.session.alerts).toMatchObject([
      { contentId: "query", messageKey: "queried", dueMs: 2 },
    ]);
    live.stop();
  });
});

describe("live connection lifecycle", () => {
  it.each(["zone", "timeout", "stop", "accepted"])(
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
      send({
        kind: "positionQueryResult",
        sourceId: "live",
        sequence: 3,
        elapsedMs: 20,
        requestId: "2:0",
        result: {
          kind: "positions",
          positions: [{ actorId: "10FF0001", x: 1, y: 2, sampledAtMs: 1 }],
        },
      });
      expect(post).not.toHaveBeenCalledWith("rangbot:cancel-position-query:live|2:0");
      expect(
        post.mock.calls.filter(([message]) => message.startsWith("rangbot:query-positions:")),
      ).toHaveLength(1);
      if (end === "stop") {
        stop();
      } else if (end === "timeout") {
        tick(4, "live", 1002);
      } else if (end === "accepted") {
        send({
          kind: "positionQueryResult",
          sourceId: "live",
          sequence: 4,
          elapsedMs: 30,
          requestId: "2:0",
          result: {
            kind: "positions",
            positions: [{ actorId: "10FF0001", x: 1, y: 2, sampledAtMs: 30 }],
          },
        });
      } else {
        send({
          kind: "log",
          sourceId: "live",
          sequence: 4,
          elapsedMs: 30,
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
    expect(connection.status).toBe("lost");
    start("new");
    tick(1, "new");
    expect(connection.status).toBe("waiting");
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
    expect(connection.status).toBe("ready");
    expect(connection.observed).toMatchObject({ recovered: true, inputSequence: 3 });
  });

  it("reports the encounter and cause when preparing live input fails", () => {
    let available = false;
    const { connection, diagnostic, post, start, heartbeat, stop } = setup([
      {
        id: "lazy-content",
        get encounter() {
          if (!available) {
            throw new Error("Encounter trigger IDs must be nonempty and unique");
          }
          return { zoneId: "86" };
        },
      },
    ]);
    expect(connection.failed).toBe(true);
    expect(diagnostic).toHaveBeenLastCalledWith(
      "inputPreparationError",
      expect.stringMatching(/lazy-content.*Encounter trigger IDs must be nonempty and unique/),
    );
    expect(diagnostic).not.toHaveBeenCalledWith("inputError");
    expect(post).not.toHaveBeenCalled();

    vi.advanceTimersByTime(3000);
    heartbeat();
    expect(diagnostic).toHaveBeenLastCalledWith(
      "inputPreparationError",
      expect.stringContaining("lazy-content"),
    );
    expect(post).not.toHaveBeenCalled();

    available = true;
    vi.advanceTimersByTime(3000);
    heartbeat();
    expect(post).toHaveBeenCalledOnce();
    start();
    expect(connection.failed).toBe(false);
    stop();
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

  it("preserves host filter failures across startup retries", () => {
    const { diagnostic, send, heartbeat, start, connection } = setup();
    const rejection = configErrors.invalidRegex.expected;
    send(rejection);
    vi.advanceTimersByTime(3500);
    heartbeat();
    send(rejection);
    expect(diagnostic.mock.calls).toEqual([
      ["connecting"],
      ["inputPreparationError", rejection.detail],
      ["reconnecting"],
      ["inputPreparationError", rejection.detail],
    ]);
    expect(connection.failed).toBe(true);
    vi.advanceTimersByTime(3500);
    heartbeat();
    start();
    expect(connection.failed).toBe(false);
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

function recordingAction(id: string, boss: string, name: string) {
  const fields = combatInput.action(id, { id: "40FF0001", name: boss }).split("|");
  fields[5] = name;
  fields[6] = "E0000000";
  fields[7] = "";
  fields[47] = "0";
  fields[48] = "";
  return fields.join("|");
}

const recordingScenarios = [
  {
    id: "dt-raid-r8n",
    zoneId: "4EE",
    key: "inDirection",
    dueMs: 2900,
    texts: { en: "In N", ko: "북 안" },
    before: [
      [
        100,
        "StartsCasting 14:40FF0001:Howling Blade:A96D:Wolves' Reign:E0000000::1.50:100:100:0:0",
      ],
    ],
    query: { at: 2800, replyAt: 2900, actorId: "40FF0001", x: 100, y: 85, heading: 0 },
    after: [],
  },
  {
    id: "dt-alliance-windurst-third-walk",
    zoneId: "558",
    key: "global.counterclockwise",
    dueMs: 700,
    texts: { en: "Counter-Clockwise", ko: "반시계방향" },
    before: [
      [
        100,
        "StatusAdd 1A:A12:Transfiguration:10.00:40FF0001:Promathia:10FF0001:Private Player:00:50000:50000",
      ],
    ],
    query: { at: 600, replyAt: 650, actorId: "10FF0001", x: -808, y: -826, heading: 0 },
    after: [
      [
        700,
        "StartsCasting 14:40FF0002:Empty Thinker:C4B1:Winds of Promyvion:E0000000::1.50:-808:-826:0:0",
      ],
    ],
  },
  {
    id: "dt-raid-r11s",
    zoneId: "52D",
    key: "fourWayBehind",
    dueMs: 300,
    texts: { en: "Intercardinal Line Stack, Get behind", ko: "대각선 쉐어, 뒤로 가기" },
    before: [
      [100, recordingAction("B452", "The Tyrant", "Ecliptic Stampede")],
      // An unavailable portal name must remain absent, not be invented from the fixture.
      [200, "Tether 23:40FF0010::10FF0001:Private Player:0000:0000:0039:00000000:0000:0000"],
      [
        300,
        "StartsCasting 14:40FF0001:The Tyrant:B45A:Four-way Fireball:E0000000::1.50:100:100:0:0",
      ],
    ],
    query: undefined,
    after: [],
  },
  {
    id: "dt-raid-r12s",
    zoneId: "52F",
    key: "idyllicFireEarthTowerLater",
    dueMs: 200,
    texts: { en: "Soak Fire/Earth Meteor (later)", ko: "불/땅 메테오 밟기 (나중에)" },
    before: [
      [100, recordingAction("B4F2", "Lindwurm", "Meteor")],
      [
        200,
        "StatusAdd 1A:1044:Light Resistance Down II:10.00:40FF0001:Lindwurm:10FF0001:Private Player:00:50000:50000",
      ],
    ],
    query: undefined,
    after: [],
  },
] as const;

type RecordingFixture = Readonly<Record<string, InputFixture>>;

function replyToRecordingQuery(
  live: ReturnType<typeof setup>,
  send: (input: RecordingFixture) => void,
  query: (typeof recordingScenarios)[number]["query"],
) {
  if (query !== undefined) {
    send({ kind: "tick", elapsedMs: query.at });
    const request = live.frame.mock.calls.at(-1)?.[0].state.session.positionRequests[0];
    if (request === undefined) {
      throw new Error("Expected representative host query");
    }
    const { replyAt, actorId, x, y, heading } = query;
    send({
      kind: "positionQueryResult",
      elapsedMs: query.at + 25,
      requestId: request.requestId,
      result: {
        kind: "positions",
        positions: [{ actorId, x: 0, y: 0, heading: 1, sampledAtMs: 0 }],
      },
    });
    send({
      kind: "positionQueryResult",
      elapsedMs: replyAt,
      requestId: request.requestId,
      result: { kind: "positions", positions: [{ actorId, x, y, heading, sampledAtMs: replyAt }] },
    });
  }
}

function captureRecordingScenario(
  scenario: (typeof recordingScenarios)[number],
  language: "en" | "ko",
) {
  const live = setup(registry.map(({ id, encounter, zoneIds }) => ({ id, encounter, zoneIds })));
  live.contentLanguage.mockReturnValue(language);
  live.connection.recordNextSession();
  live.start("private-recording-source");
  if (live.connection.recording.status !== "recording") {
    throw new Error("Expected live recording to start");
  }
  let sequence = 0;
  const send = (input: RecordingFixture) => {
    sequence += 1;
    live.send({ ...input, sourceId: "private-recording-source", sequence });
  };
  const logs = (rows: readonly (readonly [number, string])[]) => {
    for (const [elapsedMs, body] of rows) {
      send({
        kind: "log",
        elapsedMs,
        imported: false,
        line: body.includes("|") ? body : `[12:00:00.000] ${body}`,
      });
    }
  };
  send({ kind: "zoneSnapshot", elapsedMs: 0, zoneId: scenario.zoneId });
  send({
    kind: "playerSnapshot",
    elapsedMs: 0,
    playerId: "10FF0001",
    playerName: "Private Player",
    job: 24,
  });
  logs(scenario.before);
  replyToRecordingQuery(live, send, scenario.query);
  logs(scenario.after);
  live.connection.stopRecording();
  live.stop();
  return live;
}

describe("representative live recordings", () => {
  afterEach(() => {
    vi.clearAllTimers();
    vi.useRealTimers();
    vi.unstubAllGlobals();
  });
  it.each(
    recordingScenarios.flatMap((scenario) =>
      (["en", "ko"] as const).map((language) => ({ scenario, language })),
    ),
  )("captures and replays $scenario.id in $language", async ({ scenario, language }) => {
    const live = captureRecordingScenario(scenario, language);
    const recording = live.connection.recordingSnapshot();
    const original = replay.runRecording(registry, recording);
    const replayed = replay.runRecording(registry, JSON.parse(JSON.stringify(recording)));
    const alerts = replayed.frames.flatMap(({ state }) => state.session.alerts);
    const entry = registry.find(({ id }) => id === scenario.id);
    if (entry === undefined) {
      throw new Error("Missing representative registration");
    }
    const i18n = await content.createI18n(language, entry.catalogs);
    const warning = alerts.find(({ messageKey }) => messageKey === scenario.key);
    expect(original.frames).toEqual(live.frame.mock.calls.map(([frame]) => frame));
    expect(alerts).toEqual(original.frames.flatMap(({ state }) => state.session.alerts));
    expect(alerts.filter(({ messageKey }) => messageKey === scenario.key)).toMatchObject([
      { messageKey: scenario.key, dueMs: scenario.dueMs },
    ]);
    expect(content.translate(i18n, scenario.key, { values: warning?.values })).toMatchObject({
      text: scenario.texts[language],
    });
    expect(router.timeline(replayed.current).upcoming).toEqual(
      router.timeline(original.current).upcoming,
    );
    expect(replayed.frames).toHaveLength(original.frames.length);
    expect(JSON.stringify(recording)).toContain("Private Player");
    expect(replayed.current.session.contentFailures).toEqual([]);
  });
});

const recordLanguageChanges = () => {
  const { connection, context, send, tick, frame, start, stop } = setup();
  const observe = (locale: string | null, sourceId = "live") =>
    send({ kind: "spikeCounts", live: 0, imported: 0, gameLogLanguage: { sourceId, locale } });
  context.mockImplementation(() => ({
    logLanguage: connection.detectedLogLanguage ?? "unknown",
  }));
  connection.recordNextSession();
  start();
  tick(1);
  observe("ko");
  observe("en", "previous");
  tick(2);
  observe(null);
  tick(3);
  observe("ko");
  observe("ja");
  tick(4);
  tick(5);
  return { connection, frame, send, observe, stop };
};

describe("automatic log language", () => {
  afterEach(() => {
    vi.clearAllTimers();
    vi.useRealTimers();
    vi.unstubAllGlobals();
  });

  it("applies and clears host observations for the current connection", () => {
    const { connection, context, send, start, stop } = setup();
    context.mockImplementation(() => ({
      logLanguage: connection.detectedLogLanguage ?? "unknown",
    }));
    start("act-1");
    send(detected);
    expect(connection.state?.session.context.logLanguage).toBe("ko");
    send(undetected);
    expect(connection.state?.session.context.logLanguage).toBe("unknown");
    stop();
  });

  it.each(started)(
    "applies the host start message for $sourceId before the first input",
    (message) => {
      const { connection, context, send, tick, stop } = setup();
      context.mockImplementation(() => ({
        logLanguage: connection.detectedLogLanguage ?? "unknown",
      }));
      connection.recordNextSession();
      send(message);
      tick(1, message.sourceId);
      expect(connection.recordingSnapshot()?.context.logLanguage).toBe(
        message.logLanguage ?? "unknown",
      );
      stop();
    },
  );

  it("replays late detection, loss and redetection at the exact live input boundaries", () => {
    const { connection, frame, send, observe, stop } = recordLanguageChanges();
    expect(connection.recording.status).toBe("recording");
    const saved = JSON.stringify(connection.recordingSnapshot());
    expect(new TextEncoder().encode(saved).length).toBe(connection.recording.bytes);
    const playback = replay.runRecording([], JSON.parse(saved));
    expect(playback.frames.map(({ state }) => state.session.context.logLanguage)).toEqual([
      "unknown",
      "ko",
      "unknown",
      "ja",
      "ja",
    ]);
    expect(playback.frames).toEqual(frame.mock.calls.map(([result]) => result));
    send({ kind: "sourceLost", sourceId: "live", elapsedMs: 6, sequence: 6 });
    observe("ko");
    expect(connection.detectedLogLanguage).toBeUndefined();
    expect(connection.recording.status).toBe("stopped");
    stop();
  });
});
