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
