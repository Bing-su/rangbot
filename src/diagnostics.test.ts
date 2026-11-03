// The test exercises the fixed history limit.
import { describe, expect, it, vi } from "vite-plus/test";

import { diagnostics } from "./diagnostics";

vi.setConfig({ testTimeout: 5000 });

describe("diagnostics", () => {
  it.each(["timelineUnresolved", "timelineSkipped"] as const)("reports %s as a warning", (kind) => {
    expect(diagnostics.append([], kind, 1)).toEqual([{ kind, level: "warning", time: 1 }]);
  });
  it("bounds alert history to the most recent keys", () => {
    let alerts = diagnostics.appendAlert([], {
      display: true,
      key: "first",
      severity: undefined,
      time: 0,
    });
    for (let time = 1; time <= 100; time += 1) {
      alerts = diagnostics.appendAlert(alerts, {
        display: true,
        key: "next",
        severity: "info",
        time,
      });
    }
    expect(alerts).toHaveLength(100);
    expect(alerts[0]?.time).toBe(1);
    expect(alerts.at(-1)?.time).toBe(100);
  });
  it("keeps only the latest entries with their time and level", () => {
    let entries = diagnostics.append([], "inputError", 0);
    for (let time = 1; time <= 100; time += 1) {
      entries = diagnostics.append(entries, "timeout", time);
    }
    expect(entries).toHaveLength(100);
    expect(entries[0]).toEqual({ kind: "timeout", level: "warning", time: 1 });
    expect(entries.at(-1)).toEqual({ kind: "timeout", level: "warning", time: 100 });
  });
});
