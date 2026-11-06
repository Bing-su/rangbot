import { action, run } from "$src/content/encounters/07-dt/hunts/test-support";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

it("runs Pkuucha's source-derived follow-up out of combat without a timeline", () => {
  const { current } = run("dt-hunt-pkuucha", [
    action(2, 100, "9B75"),
    { kind: "tick", sequence: 3, elapsedMs: 1300 },
  ]);
  expect(current.alerts).toMatchObject([{ dueMs: 1300, messageKey: "behind" }]);
  expect(current.structured).toBeUndefined();
});
