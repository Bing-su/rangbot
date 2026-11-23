import { executionRecord } from "$src/engine/session/execution-record";
import { session } from "$src/engine/session/session";
import {
  array,
  assert,
  boolean,
  constantFrom,
  integer,
  limitShrink,
  oneof,
  property,
  record,
  string,
} from "fast-check";
import { describe, expect, it, vi } from "vite-plus/test";

import { diagnostics } from "./diagnostics";

vi.setConfig({ testTimeout: 5000 });

describe("diagnostics", () => {
  it("records decisions only when enabled and retains errors while disabled", () => {
    const frame = session.create({ id: "diagnostic", zoneId: "123" });
    frame.cleared = true;
    const empty: ReturnType<typeof diagnostics.append> = [];
    expect(diagnostics.appendExecution(empty, frame, 0)).toBe(empty);
    const entries = diagnostics.appendExecution(empty, frame, 1, true);
    expect(entries).toHaveLength(1);
    expect(diagnostics.appendExecution(entries, frame, 2, false)).toBe(entries);
    frame.contentFailures = [{ hook: "logRule", messageKey: "warning", reason: "exception" }];
    expect(diagnostics.appendExecution(entries, frame, 3)).toEqual([
      ...entries,
      {
        kind: "contentError",
        level: "error",
        time: 3,
        failures: [{ hook: "logRule", messageKey: "warning", reason: "exception" }],
      },
    ]);
  });
  it("bounds execution and diagnostic histories independently while preserving arrival order", () => {
    const frame = session.create({ id: "diagnostic", zoneId: "123" });
    frame.cleared = true;
    let entries: ReturnType<typeof diagnostics.append> = [];
    for (let time = 0; time < 100; time += 1) {
      entries = diagnostics.append(entries, "inputError", time);
      entries = diagnostics.appendExecution(entries, frame, time, true);
    }
    const before = entries;
    entries = diagnostics.appendExecution(entries, frame, 100, true);
    expect(entries.filter(({ kind }) => kind === "inputError").map(({ time }) => time)).toEqual(
      Array.from({ length: 100 }, (_, index) => index),
    );
    expect(
      entries.filter(({ kind }) => kind === "engineExecution").map(({ time }) => time),
    ).toEqual(Array.from({ length: 100 }, (_, index) => index + 1));
    entries = diagnostics.append(entries, "connected", 101);
    expect(entries).toHaveLength(200);
    expect(entries.filter(({ kind }) => kind === "engineExecution")).toHaveLength(100);
    expect(entries[0]).toMatchObject({ kind: "inputError", time: 1 });
    expect(entries.at(-1)).toMatchObject({ kind: "connected", time: 101 });
    expect(before[0]).toMatchObject({ kind: "inputError", time: 0 });
  });
  it("shares bounded execution records with tests without retaining raw input or values", () => {
    const frame = session.create({ id: "diagnostic", zoneId: "123" });
    const empty: ReturnType<typeof diagnostics.append> = [];
    expect(diagnostics.appendExecution(empty, frame, 0, true)).toBe(empty);
    frame.sequence = 4;
    frame.elapsedMs = 20;
    frame.alerts = [
      {
        messageKey: "warning",
        dueMs: 10,
        instruction: undefined,
        values: { player: "Private name" },
      },
    ];
    frame.alertChanges = [
      {
        id: "owned",
        kind: "upsert",
        operation: "emitted",
        alert: {
          messageKey: "ownedWarning",
          dueMs: 15,
          instruction: undefined,
          values: { player: "Private name" },
        },
      },
      { id: "previous", kind: "retract" },
    ];
    frame.positionRequests = [
      {
        requestId: "query-A",
        issuedSequence: 4,
        expiresAtMs: 100,
        targetName: "Private target",
        maxAgeMs: 10,
        timeoutMs: 100,
      },
    ];
    frame.contentFailures = [{ hook: "logRule", messageKey: "warning", reason: "exception" }];
    let entries = empty;
    for (let time = 0; time < 101; time += 1) {
      entries = diagnostics.appendExecution(entries, frame, time, true);
    }
    expect(entries).toHaveLength(100);
    expect(entries[0]?.time).toBe(1);
    expect(entries.at(-1)).toMatchObject({
      level: "error",
      kind: "contentError",
      execution: executionRecord(frame),
    });
    expect(JSON.stringify(entries)).not.toContain("Private");
    expect(entries.at(-1)?.execution?.changes).toEqual([
      {
        id: "owned",
        kind: "upsert",
        alert: { contentId: undefined, messageKey: "ownedWarning", dueMs: 15 },
      },
      { id: "previous", kind: "retract" },
    ]);
    expect(empty).toEqual([]);
  });
  it("records query requirements without actor identifiers", () => {
    const frame = session.create({ id: "diagnostic", zoneId: "123" });
    frame.positionRequests = [
      {
        requestId: "query-B",
        issuedSequence: 4,
        expiresAtMs: 100,
        actorIds: ["10FF0001"],
        maxAgeMs: 10,
        timeoutMs: 100,
        notBeforeMs: 15,
        required: ["heading", "health"],
      },
    ];
    const entries = diagnostics.appendExecution([], frame, 20, true);
    expect(JSON.stringify(entries)).not.toContain("10FF0001");
    expect(entries[0]?.execution?.requests).toEqual([
      {
        requestId: "query-B",
        issuedSequence: 4,
        expiresAtMs: 100,
        maxAgeMs: 10,
        timeoutMs: 100,
        notBeforeMs: 15,
        required: ["heading", "health"],
        selection: "actors",
      },
    ]);
  });
  it.each(["timelineUnresolved", "timelineSkipped"] as const)("reports %s as a warning", (kind) => {
    expect(diagnostics.append([], kind, 1)).toEqual([{ kind, level: "warning", time: 1 }]);
  });
  it("retains the last 100 arrivals with metadata, without changing earlier histories", () => {
    const arrival = record({
      display: boolean(),
      key: string({ maxLength: 20 }),
      kind: constantFrom("connecting", "timeout", "inputError"),
      severity: constantFrom(undefined, "info", "alert", "alarm"),
      time: integer({ min: 0, max: 1000 }),
    });
    assert(
      property(
        // Bound minimization of long histories without imposing a machine-speed deadline.
        limitShrink(
          oneof(
            array(arrival, { maxLength: 20 }),
            array(arrival, { minLength: 90, maxLength: 140 }),
          ),
          100,
        ),
        (arrivals) => {
          let entries: Readonly<ReturnType<typeof diagnostics.append>> = Object.freeze([]),
            alerts: Readonly<ReturnType<typeof diagnostics.appendAlert>> = Object.freeze([]);
          for (const { kind, ...alert } of arrivals) {
            // Freeze retained versions so an in-place update fails at its source.
            entries = Object.freeze(diagnostics.append(entries, kind, alert.time));
            Object.freeze(entries.at(-1));
            alerts = Object.freeze(diagnostics.appendAlert(alerts, Object.freeze(alert)));
          }
          const levels = { connecting: "info", timeout: "warning", inputError: "error" };
          expect(entries).toEqual(
            arrivals.slice(-100).map(({ kind, time }) => ({ kind, level: levels[kind], time })),
          );
          expect(alerts).toEqual(
            arrivals
              .slice(-100)
              .map(({ display, key, severity, time }) => ({ display, key, severity, time })),
          );
        },
      ),
      {
        examples: [
          [[]],
          [
            Array.from({ length: 100 }, (_, time) => ({
              display: true,
              key: String(time),
              kind: "timeout" as const,
              severity: "info" as const,
              time,
            })),
          ],
          [
            Array.from({ length: 101 }, (_, time) => ({
              display: false,
              key: String(time),
              kind: "inputError" as const,
              severity: undefined,
              time,
            })),
          ],
        ],
      },
    );
  });
});
