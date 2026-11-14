import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { compileEncounter } from "$src/content/compile-encounter";
import { expect, it } from "vite-plus/test";

it("selects queries from their originating frame and rejects ambiguous history", () => {
  const registration = compileEncounter(
    {
      id: "driver",
      zoneId: "123",
      triggers: [
        {
          id: "query",
          eventKind: "gameLog",
          match: { code: "0038", text: "query" },
          request: () => ({ actorIds: ["40000001"], maxAgeMs: 100, timeoutMs: 1000 }),
        },
      ],
    },
    undefined,
    { en: "", ko: "" },
  );
  const run = encounterDriver(registration, "driver");
  run.next({ kind: "zoneSnapshot", elapsedMs: 0, zoneId: "123" });
  const first = run.log(1, "ChatLog 00:0038::query");
  const second = run.log(2, "ChatLog 00:0038::query");
  expect(() => run.request()).toThrow("issued 2");
  expect(run.request(first).requestId).not.toBe(run.request(second).requestId);
  expect(run.request(second).issuedSequence).toBe(second.sequence);
}, 5000);

it.each([
  { input: { sequence: 12 }, error: "Unexpected input sequence gap: 10 -> 12" },
  { input: { sequence: 9 }, error: "Input sequence is out of order" },
  { input: { sourceId: "other" }, error: "Unexpected input source" },
  { input: { elapsedMs: -1 }, error: "" },
])(
  "does not consume rejected input $input",
  ({ input, error }) => {
    const run = encounterDriver({ encounter: { id: "driver", zoneId: "123" } }, "driver");
    run.next({ kind: "zoneSnapshot", elapsedMs: 0, zoneId: "123", sequence: 10 });
    const previous = run.session;
    expect(() => run.next({ kind: "tick", elapsedMs: 1, ...input })).toThrow(error);
    expect(run.session).toBe(previous);
    expect(run.frames).toHaveLength(1);
    expect(run.tick(2).sequence).toBe(11);
  },
  5000,
);

it("records logical deadlines separately from receipt time, including imported ticks and reset", () => {
  const registration = compileEncounter(
    {
      id: "driver",
      zoneId: "123",
      triggers: [
        {
          id: "delayed",
          eventKind: "gameLog",
          match: { code: "0038", text: "go" },
          delayMs: 10,
          alert: { messageKey: "warning" },
        },
      ],
    },
    undefined,
    { en: '[messages]\nwarning="Warning"', ko: "" },
  );
  const run = encounterDriver(registration, "driver");
  run.next({ kind: "zoneSnapshot", elapsedMs: 0, zoneId: "123" });
  run.log(1, "ChatLog 00:0038::go");
  run.next({
    kind: "log",
    elapsedMs: 20,
    imported: true,
    line: "[12:00:00.000] ChatLog 00:0038::go",
  });
  expect(run.frames.at(-1)?.elapsedMs).toBe(20);
  expect(run.alerts).toMatchObject([{ messageKey: "warning", dueMs: 11 }]);
  run.next({ kind: "reset", elapsedMs: 21 });
  run.tick(40);
  expect(run.alerts).toHaveLength(1);
  expect(run.session.alerts).toEqual([]);
  expect(run.failures).toEqual([]);
  expect(run.records[2]).toMatchObject({
    sequence: 3,
    receivedAtMs: 20,
    alerts: [{ messageKey: "warning", dueMs: 11 }],
  });
  expect(() => run.request()).toThrow("Expected one position request at 40ms");
}, 5000);
