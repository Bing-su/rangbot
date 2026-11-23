import { registry } from "$src/content/registry";
import { session } from "$src/engine/session/session";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const registered = registry.find(({ id }) => id === "summerford");
if (registered === undefined) {
  throw new Error("Summerford must be registered");
}
const encounter = registered.encounter;

it.each(["rangbot overlay", "여름여울 오버레이"])(
  "delivers concurrent severity, icon and diagram samples for %s",
  (command) => {
    const entered = session.step(session.create(encounter), {
        kind: "zoneSnapshot",
        zoneId: "86",
        sequence: 1,
        elapsedMs: 0,
      }),
      shown = session.step(entered, {
        kind: "log",
        sequence: 2,
        elapsedMs: 1,
        line: `[12:00:00.000] ChatLog 00:0038::${command}`,
      });
    expect(shown.alerts).toMatchObject([
      { severity: "info", icon: "status.info", durationMs: 8000 },
      { severity: "alarm", icon: "status.warning", durationMs: 6000 },
      {
        severity: "alert",
        icon: "mechanic.stack",
        durationMs: 10000,
        instruction: { reference: { kind: "arena", north: "top" } },
      },
    ]);
    expect(session.step(shown, { kind: "sourceLost", sequence: 3, elapsedMs: 2 }).alerts).toEqual(
      [],
    );
  },
);
